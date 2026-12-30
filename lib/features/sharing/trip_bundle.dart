import 'dart:convert';
import 'dart:typed_data';

import '../../core/format/civil_date.dart';
import '../../core/format/money_format.dart';
import '../../data/database/tables.dart'
    show
        AttachmentKind,
        AttachmentPositionSource,
        ItemKind,
        TrackDisplay,
        TrackSource,
        TripKind;

/// MIME type used when sharing a trip bundle. Custom (vendor) type so the app's
/// share-sheet intent filter matches only Pappus trips, not every binary file.
/// Tapped `.tpt` files arrive as `application/octet-stream` instead (the OS
/// can't infer a type from the unknown extension), which the `ACTION_VIEW`
/// filter handles separately.
const String tripBundleMimeType = 'application/x-pappus-trip';

/// File extension for a shared trip bundle.
const String tripBundleExtension = 'tpt';

/// A self-contained, portable snapshot of a single trip and everything hanging
/// off it, used to share a trip with another user of the app.
///
/// The bundle is a cross-device interchange format, deliberately decoupled from
/// the local SQLite schema's autoincrement IDs:
///
/// - Trip-internal relationships (an item's group, a cost's item/group, a
///   checklist's items) are preserved using the **source database's row IDs as
///   opaque local keys** ([BundleGroup.localId] etc.). The importer remaps these
///   to fresh IDs; their absolute values are meaningless to the recipient.
/// - References to the app's **global** tables — [People] (participants,
///   `paidBy`, beneficiaries), [CostReasons] and [Currencies] — are denormalized
///   to their natural string keys (name / label / code) so the recipient doesn't
///   need matching IDs. Reason icons ride along in [reasonIcons] keyed by label,
///   and the currencies themselves in [currencies].
/// - Enums are serialized by their `name`, not their persisted integer index, so
///   an unknown or newly-appended value from a sender on a different app version
///   can be detected rather than silently misread.
///
/// This file is pure (no database or I/O), mirroring `trip_stats.dart`, so the
/// serialization round-trip is unit-testable without a database.
class TripBundle {
  const TripBundle({
    this.formatVersion = currentFormatVersion,
    required this.schemaVersion,
    required this.trip,
    this.groups = const [],
    this.alternativeSets = const [],
    this.items = const [],
    this.costs = const [],
    this.checklists = const [],
    this.attachments = const [],
    this.collapsedDays = const [],
    this.participants = const [],
    this.tags = const [],
    this.reasonIcons = const {},
    this.modeIcons = const {},
    this.currencies = kBuiltinBundleCurrencies,
    this.history,
  });

  /// Version of the bundle format itself. Bump when the JSON shape changes in a
  /// way importers must branch on. Independent of the database [schemaVersion].
  ///
  /// v2 added [alternativeSets]. An exporter only *stamps* v2 on a trip that
  /// actually has alternatives (see `SharingDao.exportTrip`): an older app would
  /// drop the decisions it can't read and silently flatten every option's items
  /// into the day, so it must refuse such a bundle — but there is no reason to
  /// stop it reading an ordinary trip, which still goes out as v1.
  ///
  /// v3 turned the currencies into a managed list ([currencies]) and made
  /// [BundleCost.currency] a currency *code*. The same rule applies: a cost in
  /// one of the four currencies the old enum knew is still written under that
  /// enum's name, so an ordinary trip stays readable by an older app and only a
  /// trip using a currency the user added goes out as v3.
  ///
  /// v4 added [BundleTrip.kind], [tags], and a leg's place ids — a trip may now
  /// be a *routine*, a plan with no dates, and may be filed under tags. Same
  /// rule again: an ordinary trip goes out unchanged, because the kind an older
  /// app reads it as is exactly what it is, and tags it cannot see are only a
  /// filing it will not have. A **routine**, though, forces v4 and must be
  /// refused by an older app rather than silently imported as a dated trip
  /// whose entries all sit on a 1970 anchor day.
  /// Coordinates — a place's, and a leg's ends — were added **without** a bump.
  /// The rule is that a version marks a shape an importer must *branch* on, and
  /// there is nothing to branch on here: an older app ignores the extra keys and
  /// imports exactly the trip it would have imported anyway, merely without
  /// positions it has no map to draw. Nothing is misread, which is what forced
  /// v2 and v4 — unlike a decision flattened into its day or a routine read as a
  /// dated trip.
  ///
  /// v5 added [BundleCost.isReimbursement]. Stamped only on a trip holding a
  /// reimbursement, and there it has to be: an older app would read one as a
  /// settlement between travelers, and so show its receiver owing the source
  /// the money the source handed over — a misread, not a missing detail.
  ///
  /// v6 added [BundleCost.invited], stamped only on a trip where somebody was
  /// invited, by the same argument: an older app would split the expense as
  /// one to be repaid and show the guest owing the payer their share.
  ///
  /// v7 added [BundleItem.endDayOffset], stamped only on a trip with an entry
  /// ending two or more days after it starts. A one-night entry still goes out
  /// with the `spansNextDay` an older app reads correctly, so it forces nothing;
  /// a longer one would be read as arriving the next morning, days early.
  ///
  /// v8 added [BundleItem.fromTimeZone] and [BundleItem.toTimeZone], stamped
  /// only on a trip with a leg that arrives before it left by the local clocks:
  /// an older app would date that arrival to the next day.
  static const int currentFormatVersion = 8;

  /// Magic string identifying the payload as a Pappus trip bundle.
  ///
  /// Renamed with the app, which nothing had shipped under yet — a bundle
  /// written before that is refused by [TripBundle.fromJson] rather than
  /// misread. From here on the token is frozen: it is the one field an importer
  /// reads before it knows anything else about the file, so it must not follow
  /// a later rename the way a label may.
  static const String kind = 'pappus.trip';

  final int formatVersion;

  /// `AppDatabase.schemaVersion` of the database this bundle was exported from.
  /// The importer uses it to refuse bundles from a newer app it can't read.
  final int schemaVersion;

  final BundleTrip trip;

  /// The names of the tags this trip is filed under. Denormalized to strings
  /// like the participants and the cost reasons, because a tag's identity is
  /// its name and the recipient's row ids are their own. A tag the recipient
  /// has never used is created on import; one they already have is reused,
  /// keeping their own colour and ordering.
  final List<String> tags;
  final List<BundleGroup> groups;

  /// The trip's decisions, each carrying its options. Items point back at an
  /// option through [BundleItem.alternativeLocalId].
  final List<BundleAlternativeSet> alternativeSets;
  final List<BundleItem> items;
  final List<BundleCost> costs;
  final List<BundleChecklist> checklists;

  /// The files hanging on the **trip itself** — the insurance, the passport
  /// scan, a routine's season ticket. The third level of ownership, beside
  /// [BundleItem.attachments] and [BundleGroup.attachments], and the only one
  /// with nowhere else to live in this file.
  final List<BundleAttachment> attachments;

  /// Itinerary days (normalized to midnight) the user had collapsed.
  final List<DateTime> collapsedDays;

  /// Participant names, resolved to/from the global [People] table on the ends.
  final List<String> participants;

  /// Icon id for each reason label used by this trip's costs, so shared reasons
  /// keep their icon on import. Only labels with a non-null icon appear.
  final Map<String, int> reasonIcons;

  /// Icon id for each **custom** transport mode used by this trip's legs, keyed
  /// by the mode's name (its portable key in [BundleItem.mode]), so a shared
  /// custom mode keeps its icon on import. Built-in modes aren't listed — they
  /// take their icon from their key. Only custom modes with a non-null icon
  /// appear.
  final Map<String, int> modeIcons;

  /// The currencies this trip's costs are recorded in, plus the sender's base
  /// one — enough for the recipient (and the PDF and `.ics` builders, which see
  /// only the bundle) to label every amount and, where the rates allow it,
  /// convert. Defaults to [kBuiltinBundleCurrencies] so a bundle written before
  /// currencies were managed still prints its amounts with a symbol.
  final List<BundleCurrency> currencies;

  /// What a merge needs to know about the past of a trip that was shared, as
  /// `merge/trip_history.dart` writes it; null otherwise. Kept undecoded here,
  /// since a file whose history is unreadable still holds a readable trip. No
  /// version bump: an older app imports the copy it would have imported anyway.
  final Map<String, dynamic>? history;

  /// This bundle with [history] added.
  TripBundle withHistory(Map<String, dynamic> history) => TripBundle(
    formatVersion: formatVersion,
    schemaVersion: schemaVersion,
    trip: trip,
    groups: groups,
    alternativeSets: alternativeSets,
    items: items,
    costs: costs,
    checklists: checklists,
    attachments: attachments,
    collapsedDays: collapsedDays,
    participants: participants,
    tags: tags,
    reasonIcons: reasonIcons,
    modeIcons: modeIcons,
    currencies: currencies,
    history: history,
  );

  /// [currencies] as the pure [CurrencyBook] the exports format with. Costs name
  /// their currency by code, so the book is looked up the same way there.
  CurrencyBook get currencyBook => CurrencyBook([
    for (final c in currencies)
      CurrencyInfo(
        code: c.code,
        symbol: c.symbol,
        rate: c.rate,
        isBase: c.isBase,
      ),
  ]);

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'formatVersion': formatVersion,
    'tags': tags,
    'schemaVersion': schemaVersion,
    'trip': trip.toJson(),
    'groups': [for (final g in groups) g.toJson()],
    'alternativeSets': [for (final s in alternativeSets) s.toJson()],
    'items': [for (final i in items) i.toJson()],
    'costs': [for (final c in costs) c.toJson()],
    'checklists': [for (final c in checklists) c.toJson()],
    if (attachments.isNotEmpty)
      'attachments': [for (final a in attachments) a.toJson()],
    'collapsedDays': [for (final d in collapsedDays) _encodeDate(d)],
    'participants': participants,
    'reasonIcons': reasonIcons,
    'modeIcons': modeIcons,
    'currencies': [for (final c in currencies) c.toJson()],
    'history': ?history,
  };

  factory TripBundle.fromJson(Map<String, dynamic> json) {
    final k = json['kind'];
    if (k != kind) {
      throw const FormatException('Not a Pappus trip bundle.');
    }
    return TripBundle(
      formatVersion: json['formatVersion'] as int,
      tags: [for (final t in (json['tags'] as List? ?? const [])) t as String],
      schemaVersion: json['schemaVersion'] as int,
      trip: BundleTrip.fromJson(json['trip'] as Map<String, dynamic>),
      groups: [
        for (final g in (json['groups'] as List? ?? const []))
          BundleGroup.fromJson(g as Map<String, dynamic>),
      ],
      alternativeSets: [
        for (final s in (json['alternativeSets'] as List? ?? const []))
          BundleAlternativeSet.fromJson(s as Map<String, dynamic>),
      ],
      items: [
        for (final i in (json['items'] as List? ?? const []))
          BundleItem.fromJson(i as Map<String, dynamic>),
      ],
      costs: [
        for (final c in (json['costs'] as List? ?? const []))
          BundleCost.fromJson(c as Map<String, dynamic>),
      ],
      checklists: [
        for (final c in (json['checklists'] as List? ?? const []))
          BundleChecklist.fromJson(c as Map<String, dynamic>),
      ],
      attachments: _decodeAttachments(json['attachments']),
      collapsedDays: [
        for (final d in (json['collapsedDays'] as List? ?? const []))
          _decodeDay(d as String)!,
      ],
      participants: [
        for (final p in (json['participants'] as List? ?? const []))
          p as String,
      ],
      reasonIcons: {
        for (final e in (json['reasonIcons'] as Map? ?? const {}).entries)
          e.key as String: e.value as int,
      },
      modeIcons: {
        for (final e in (json['modeIcons'] as Map? ?? const {}).entries)
          e.key as String: e.value as int,
      },
      // Absent in bundles written before currencies were managed; those only
      // ever held the four built-ins, which is exactly the fallback.
      currencies: json['currencies'] == null
          ? kBuiltinBundleCurrencies
          : [
              for (final c in (json['currencies'] as List))
                BundleCurrency.fromJson(c as Map<String, dynamic>),
            ],
      history: switch (json['history']) {
        final Map<String, dynamic> history => history,
        _ => null,
      },
    );
  }

  /// Encodes the bundle to UTF-8 JSON bytes, ready to write to a file or hand to
  /// a share sheet.
  Uint8List encode() => Uint8List.fromList(utf8.encode(jsonEncode(toJson())));

  /// Decodes a bundle from UTF-8 JSON [bytes]. Throws [FormatException] if the
  /// bytes aren't a valid trip bundle.
  factory TripBundle.decode(Uint8List bytes) {
    final decoded = jsonDecode(utf8.decode(bytes));
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Malformed trip bundle.');
    }
    return TripBundle.fromJson(decoded);
  }
}

/// Thrown when a bundle can't be imported because it was produced by a newer
/// version of the app than the one importing it — the importer can't be sure it
/// understands the format, so it refuses rather than silently dropping data.
class IncompatibleBundleException implements Exception {
  const IncompatibleBundleException(this.message);
  final String message;
  @override
  String toString() => 'IncompatibleBundleException: $message';
}

/// The trip row itself. `id` is intentionally omitted — the importer always
/// inserts a fresh trip.
class BundleTrip {
  const BundleTrip({
    required this.title,
    required this.destination,
    this.startDate,
    this.endDate,
    this.notes,
    this.kind = TripKind.trip,
    required this.colorValue,
    this.photosCollapsed = false,
    this.coverHidden = false,
    required this.createdAt,
  });

  final String title;
  final String destination;
  final DateTime? startDate;
  final DateTime? endDate;
  final String? notes;

  /// Whether this is a trip or a routine. Written by `name` like every other
  /// enum here, and defaulted to [TripKind.trip] when absent — which is exactly
  /// what a bundle written before v4 holds.
  final TripKind kind;

  final int colorValue;

  /// Whether the recipient sees the strip of photographs folded away. Travels
  /// for the reason a checklist's collapsed state and the collapsed days do:
  /// how the sender had the trip laid out is part of the trip they are handing
  /// over. False in bundles written before it existed, which is what they meant.
  final bool photosCollapsed;

  /// Whether the sender's overview card deliberately shows no photograph. Which
  /// picture *is* the cover rides on the attachment itself
  /// ([BundleAttachment.isCover]) rather than as an id here: attachments travel
  /// nested under their owner with no ids of their own, so an id would name
  /// nothing on the far side.
  final bool coverHidden;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'title': title,
    'destination': destination,
    'startDate': _encodeDate(startDate),
    'endDate': _encodeDate(endDate),
    'notes': notes,
    'kind': kind.name,
    'colorValue': colorValue,
    'photosCollapsed': photosCollapsed,
    'coverHidden': coverHidden,
    'createdAt': _encodeDate(createdAt),
  };

  factory BundleTrip.fromJson(Map<String, dynamic> json) => BundleTrip(
    title: json['title'] as String,
    destination: json['destination'] as String? ?? '',
    startDate: _decodeDay(json['startDate'] as String?),
    endDate: _decodeDay(json['endDate'] as String?),
    notes: json['notes'] as String?,
    // An unknown kind from a newer sender reads as an ordinary trip rather
    // than throwing: the plan is all there, and a trip is the shape that shows
    // every entry of it.
    kind: TripKind.values.firstWhere(
      (k) => k.name == json['kind'],
      orElse: () => TripKind.trip,
    ),
    colorValue: json['colorValue'] as int,
    photosCollapsed: json['photosCollapsed'] as bool? ?? false,
    coverHidden: json['coverHidden'] as bool? ?? false,
    createdAt: _decodeDate(json['createdAt'] as String)!,
  );
}

/// An [ItemGroups] row. [localId] is the source row id, used only to link items
/// and costs within the bundle.
class BundleGroup {
  const BundleGroup({
    this.uid,
    required this.localId,
    this.label,
    this.collapsed = false,
    this.attachments = const [],
  });

  /// The row's id across devices, as `merge/trip_entries.dart` uses it. Null
  /// except in a trip that was shared.
  final String? uid;

  final int localId;
  final String? label;
  final bool collapsed;

  /// The files hanging on the run itself — the shared ticket, the booking for
  /// the whole journey. On the group and not on one of its legs, exactly as its
  /// fare is.
  final List<BundleAttachment> attachments;

  Map<String, dynamic> toJson() => {
    'uid': ?uid,
    'localId': localId,
    'label': label,
    'collapsed': collapsed,
    if (attachments.isNotEmpty)
      'attachments': [for (final a in attachments) a.toJson()],
  };

  factory BundleGroup.fromJson(Map<String, dynamic> json) => BundleGroup(
    uid: json['uid'] as String?,
    localId: json['localId'] as int,
    label: json['label'] as String?,
    collapsed: json['collapsed'] as bool? ?? false,
    attachments: _decodeAttachments(json['attachments']),
  );
}

/// An [AlternativeSets] row together with its [Alternatives]: one decision on one
/// day and the competing options it holds. [localId] links the options' items
/// back to it within the bundle.
class BundleAlternativeSet {
  const BundleAlternativeSet({
    this.uid,
    required this.localId,
    required this.date,
    this.sortOrder = 0,
    this.label,
    this.groupLocalId,
    this.alternatives = const [],
  });

  /// See [BundleGroup.uid].
  final String? uid;

  final int localId;
  final DateTime date;
  final int sortOrder;
  final String? label;

  /// The run this decision is a stretch of ([BundleGroup.localId]), or null for
  /// one on its day. Added without a format bump: an older app ignores it and
  /// shows the decision on the day beside the run, and counts the same money,
  /// since a run holding a decision always keeps a member entry of its own.
  final int? groupLocalId;

  /// The options, in swipe order. Exactly one is [BundleAlternative.chosen].
  final List<BundleAlternative> alternatives;

  Map<String, dynamic> toJson() => {
    'uid': ?uid,
    'localId': localId,
    'date': _encodeDate(date),
    'sortOrder': sortOrder,
    'label': label,
    if (groupLocalId != null) 'groupLocalId': groupLocalId,
    'alternatives': [for (final a in alternatives) a.toJson()],
  };

  factory BundleAlternativeSet.fromJson(Map<String, dynamic> json) =>
      BundleAlternativeSet(
        uid: json['uid'] as String?,
        localId: json['localId'] as int,
        date: _decodeDay(json['date'] as String)!,
        sortOrder: json['sortOrder'] as int? ?? 0,
        label: json['label'] as String?,
        groupLocalId: json['groupLocalId'] as int?,
        alternatives: [
          for (final a in (json['alternatives'] as List? ?? const []))
            BundleAlternative.fromJson(a as Map<String, dynamic>),
        ],
      );
}

/// One option of a [BundleAlternativeSet]. [localId] is the source row id, which
/// the bundle's items refer to via [BundleItem.alternativeLocalId].
class BundleAlternative {
  const BundleAlternative({
    this.uid,
    required this.localId,
    this.label,
    this.sortOrder = 0,
    this.chosen = false,
  });

  /// See [BundleGroup.uid].
  final String? uid;

  final int localId;
  final String? label;
  final int sortOrder;

  /// Whether this is the option the plan follows. Only its items' costs count
  /// toward the trip, so this flag carries real money with it.
  final bool chosen;

  Map<String, dynamic> toJson() => {
    'uid': ?uid,
    'localId': localId,
    'label': label,
    'sortOrder': sortOrder,
    'chosen': chosen,
  };

  factory BundleAlternative.fromJson(Map<String, dynamic> json) =>
      BundleAlternative(
        uid: json['uid'] as String?,
        localId: json['localId'] as int,
        label: json['label'] as String?,
        sortOrder: json['sortOrder'] as int? ?? 0,
        chosen: json['chosen'] as bool? ?? false,
      );
}

/// An [ItineraryItems] row (place or transport leg). [localId] is the source row
/// id; [groupLocalId] refers to a [BundleGroup.localId] within the same bundle,
/// and [alternativeLocalId] to a [BundleAlternative.localId] when the item is
/// planned inside one of a decision's options rather than loose on its day.
class BundleItem {
  const BundleItem({
    this.uid,
    required this.localId,
    this.groupLocalId,
    this.alternativeLocalId,
    required this.date,
    this.sortOrder = 0,
    required this.kind,
    this.title,
    this.startMinutes,
    this.endMinutes,
    this.actualStartMinutes,
    this.actualEndMinutes,
    this.endDayOffset = 0,
    this.notes,
    this.location,
    this.colorValue,
    this.chordDisplay = TrackDisplay.auto,
    this.lat,
    this.lon,
    this.mode,
    this.fromLocation,
    this.toLocation,
    this.fromLat,
    this.fromLon,
    this.toLat,
    this.toLon,
    this.stopovers,
    this.runStops,
    this.routePlan,
    this.fromPlaceId,
    this.toPlaceId,
    this.fromTimeZone,
    this.toTimeZone,
    this.tracks = const [],
    this.attachments = const [],
  });

  /// See [BundleGroup.uid].
  final String? uid;

  final int localId;
  final int? groupLocalId;
  final int? alternativeLocalId;
  final DateTime date;
  final int sortOrder;
  final ItemKind kind;
  final String? title;
  final int? startMinutes;
  final int? endMinutes;

  /// When the entry really started/ended. Absent from bundles written before
  /// they were recorded at all, and simply unset on import then.
  final int? actualStartMinutes;
  final int? actualEndMinutes;

  /// How many days after [date] the entry's end falls — 1 for a night train,
  /// more for a journey through several nights.
  ///
  /// Written as `endDayOffset` only when it is not 0, and always beside it the
  /// boolean `spansNextDay` older apps read, so a one-night leg reads the same
  /// in either. A bundle holding an entry of two or more nights is stamped v7,
  /// because an older app would read that as arriving the next morning. Read
  /// back from `spansNextDay` when absent, which is what every bundle written
  /// before v7 carries.
  final int endDayOffset;
  final String? notes;

  /// The color the entry is drawn in on the map, or null for the trip's own
  /// accent. Plan rather than provenance — it is a choice about the entry, and
  /// the recipient's map draws the same trip — so it travels, and `.tpt` stays
  /// lossless. Absent from bundles written before entries could carry one,
  /// which read as null: exactly the trip they described.
  final int? colorValue;

  /// Whether the map draws the straight segment between a leg's ends. A choice
  /// about the entry like [colorValue], so it travels; by **name**, like
  /// [BundleTrack.display], and only when it says something, so no format
  /// version moves — an older app draws the segment, which is the trip as it
  /// always drew it.
  final TrackDisplay chordDisplay;

  // place-only
  final String? location;

  /// Where the place is. Part of the plan — a shared trip points at the same
  /// spot on the recipient's map as on the sender's — so it travels beside the
  /// name. Absent from bundles written before places could carry a position, and
  /// simply unset on import then.
  final double? lat;
  final double? lon;

  // transport-only
  /// The leg's transport mode as a portable key: a built-in's `builtinKey`
  /// (e.g. "train") or a custom mode's name. Resolved to a local mode row on
  /// import; null when the leg has no mode. A custom mode's icon rides along in
  /// [TripBundle.modeIcons].
  final String? mode;
  final String? fromLocation;
  final String? toLocation;

  /// Where the leg's ends are. Like [fromPlaceId]/[toPlaceId] these say *where*
  /// and never *when*, so they are plan and travel — the same reason they are
  /// copied. They were dropped by bundles written before this, which is why a
  /// shared trip used to arrive with its journeys unplottable.
  final double? fromLat;
  final double? fromLon;
  final double? toLat;
  final double? toLon;

  /// The leg's intermediate stops, in the encoding `stopovers.dart` reads — the
  /// one part of a routed leg that is content rather than provenance, so it
  /// travels while the routing trip id does not. Null for a leg with none.
  final String? stopovers;

  /// The rest of the vehicle's run around the leg, in the encoding
  /// `encodeRunStops` writes. Content like [stopovers], so it travels with
  /// them; null for a leg whose run was never loaded. An app that predates it
  /// ignores the key, which is why it needs no format version of its own.
  final String? runStops;

  /// What the route planner made this entry from, as `encodeRoutePlan` writes
  /// it. Plan, so it travels and lets the recipient open the tour in their own
  /// planner; an app that predates it ignores the key.
  final String? routePlan;

  /// How the routing service addresses this leg's ends, when it came from a
  /// search. Part of the plan — they say *where*, never *when* — so they travel
  /// with it and let the recipient look the journey up for their own dates.
  /// `sourceTripId` deliberately does not travel: it names one dated run.
  final String? fromPlaceId;
  final String? toPlaceId;

  /// The IANA zones the leg departs and arrives in, both or neither. An older
  /// app ignores them and reads the leg as one without; where that would move
  /// its arrival to another day, the bundle is stamped v8.
  final String? fromTimeZone;
  final String? toTimeZone;

  /// The lines this entry actually followed. Plan, not provenance — the ground
  /// covered is the same wherever the trip is read — so they travel, and `.tpt`
  /// stays the one lossless way out of the app. Empty in bundles written before
  /// tracks existed, which is what such a trip had.
  final List<BundleTrack> tracks;

  /// The files hanging on this entry. Content, like the note beside them, so
  /// they travel and `.tpt` stays the one lossless way out of the app — the
  /// bytes and all, because there is nowhere else they exist. Empty in bundles
  /// written before attachments did.
  final List<BundleAttachment> attachments;

  Map<String, dynamic> toJson() => {
    'uid': ?uid,
    'localId': localId,
    'groupLocalId': groupLocalId,
    'alternativeLocalId': alternativeLocalId,
    'date': _encodeDate(date),
    'sortOrder': sortOrder,
    'kind': kind.name,
    'title': title,
    'startMinutes': startMinutes,
    'endMinutes': endMinutes,
    'actualStartMinutes': actualStartMinutes,
    'actualEndMinutes': actualEndMinutes,
    'spansNextDay': endDayOffset > 0,
    if (endDayOffset != 0) 'endDayOffset': endDayOffset,
    'notes': notes,
    'colorValue': colorValue,
    if (chordDisplay != TrackDisplay.auto) 'chordDisplay': chordDisplay.name,
    'location': location,
    'lat': lat,
    'lon': lon,
    'mode': mode,
    'fromLocation': fromLocation,
    'toLocation': toLocation,
    'fromLat': fromLat,
    'fromLon': fromLon,
    'toLat': toLat,
    'toLon': toLon,
    'stopovers': stopovers,
    if (runStops != null) 'runStops': runStops,
    if (routePlan != null) 'routePlan': routePlan,
    'fromPlaceId': fromPlaceId,
    'toPlaceId': toPlaceId,
    if (fromTimeZone != null) 'fromTimeZone': fromTimeZone,
    if (toTimeZone != null) 'toTimeZone': toTimeZone,
    // Omitted entirely when there are none, so an ordinary trip's bundle is
    // byte-for-byte what it was before tracks existed.
    if (tracks.isNotEmpty)
      'tracks': [for (final track in tracks) track.toJson()],
    if (attachments.isNotEmpty)
      'attachments': [for (final a in attachments) a.toJson()],
  };

  factory BundleItem.fromJson(Map<String, dynamic> json) => BundleItem(
    uid: json['uid'] as String?,
    localId: json['localId'] as int,
    groupLocalId: json['groupLocalId'] as int?,
    alternativeLocalId: json['alternativeLocalId'] as int?,
    date: _decodeDay(json['date'] as String)!,
    sortOrder: json['sortOrder'] as int? ?? 0,
    kind: _enumByName(ItemKind.values, json['kind'] as String),
    title: json['title'] as String?,
    startMinutes: json['startMinutes'] as int?,
    endMinutes: json['endMinutes'] as int?,
    actualStartMinutes: json['actualStartMinutes'] as int?,
    actualEndMinutes: json['actualEndMinutes'] as int?,
    endDayOffset:
        json['endDayOffset'] as int? ??
        ((json['spansNextDay'] as bool? ?? false) ? 1 : 0),
    notes: json['notes'] as String?,
    colorValue: json['colorValue'] as int?,
    chordDisplay: TrackDisplay.values.firstWhere(
      (d) => d.name == json['chordDisplay'],
      orElse: () => TrackDisplay.auto,
    ),
    location: json['location'] as String?,
    // Read as `num`, not `double`: a coordinate that happens to be whole may
    // come back from another writer's JSON as an int, and a cast would throw on
    // a file the app is otherwise able to read.
    lat: (json['lat'] as num?)?.toDouble(),
    lon: (json['lon'] as num?)?.toDouble(),
    mode: json['mode'] as String?,
    fromLocation: json['fromLocation'] as String?,
    toLocation: json['toLocation'] as String?,
    fromLat: (json['fromLat'] as num?)?.toDouble(),
    fromLon: (json['fromLon'] as num?)?.toDouble(),
    toLat: (json['toLat'] as num?)?.toDouble(),
    toLon: (json['toLon'] as num?)?.toDouble(),
    stopovers: json['stopovers'] as String?,
    runStops: json['runStops'] as String?,
    routePlan: json['routePlan'] as String?,
    fromPlaceId: json['fromPlaceId'] as String?,
    toPlaceId: json['toPlaceId'] as String?,
    fromTimeZone: json['fromTimeZone'] as String?,
    toTimeZone: json['toTimeZone'] as String?,
    tracks: [
      for (final track in (json['tracks'] as List<dynamic>? ?? const []))
        BundleTrack.fromJson(track as Map<String, dynamic>),
    ],
    attachments: _decodeAttachments(json['attachments']),
  );
}

List<BundleAttachment> _decodeAttachments(Object? json) => [
  for (final a in (json as List<dynamic>? ?? const []))
    BundleAttachment.fromJson(a as Map<String, dynamic>),
];

/// An [Attachments] row and its payload: a photo or a file hung on an entry or
/// on a run.
///
/// **The bytes ride along, Base64-encoded.** They have to: an attachment exists
/// only inside the database, so a bundle that named one without carrying it
/// would hand the recipient a reference to a file on somebody else's phone —
/// and `.tpt` is the one lossless way out of this app, the only export with an
/// importer. The cost is stated rather than hidden: Base64 is a third larger
/// than the bytes, and a trip with fifty photos makes a file to match. What is
/// *not* paid twice is the picture itself — a photo was already re-encoded to a
/// bounded size on the way in (`attachment_import.dart`), so what travels is
/// that copy and not a camera original.
///
/// No format-version bump, by the rule already stated for coordinates and
/// tracks: a version marks a shape an importer must *branch* on, and an older
/// app that ignores `attachments` imports exactly the trip it would have
/// imported anyway — every entry, every cost, every line, just without the
/// pictures it has no table for.
///
/// [kind] and [positionSource] travel by **name** for the reason [BundleTrack]'s
/// source does: an index is a promise about the order of a Dart declaration.
class BundleAttachment {
  const BundleAttachment({
    this.uid,
    required this.kind,
    required this.mimeType,
    required this.bytes,
    this.name,
    this.thumbnail,
    this.width,
    this.height,
    this.lat,
    this.lon,
    this.positionSource,
    this.sortOrder = 0,
    this.isCover = false,
  });

  /// See [BundleGroup.uid].
  final String? uid;

  final AttachmentKind kind;
  final String mimeType;

  /// The payload, Base64-encoded.
  final String bytes;
  final String? name;

  /// The stored thumbnail, Base64-encoded, or null for a document.
  ///
  /// Carried rather than recomputed on import: the importer would have to
  /// decode and rescale every photo of the trip to rebuild them, on a device
  /// that has just been handed a file, and a thumbnail is a fraction of the
  /// picture it sits beside.
  final String? thumbnail;
  final int? width;
  final int? height;

  /// Where the photo was taken, and which kind of claim that is. Both travel:
  /// a position read from a camera's own EXIF does not become a position
  /// somebody pointed at by being shared, and the recipient should see the
  /// difference the sender saw.
  final double? lat;
  final double? lon;
  final AttachmentPositionSource? positionSource;
  final int sortOrder;

  /// Whether this is the photograph the sender's overview card shows. A flag
  /// rather than an id on the trip, because an attachment has no id in this
  /// file: the importer points the trip it has just written at the row it has
  /// just written, and nothing has to be matched up afterwards.
  final bool isCover;

  Map<String, dynamic> toJson() => {
    'uid': ?uid,
    'kind': kind.name,
    'mimeType': mimeType,
    'name': name,
    'bytes': bytes,
    'thumbnail': thumbnail,
    'width': width,
    'height': height,
    'lat': lat,
    'lon': lon,
    'positionSource': positionSource?.name,
    'sortOrder': sortOrder,
    if (isCover) 'isCover': true,
  };

  factory BundleAttachment.fromJson(Map<String, dynamic> json) =>
      BundleAttachment(
        uid: json['uid'] as String?,
        // A kind this app does not know is read as a document: the bytes are
        // still bytes, and refusing the whole trip over a label would be the
        // wrong trade — the same reading `BundleTrack` gives an unknown source.
        kind: AttachmentKind.values.firstWhere(
          (k) => k.name == json['kind'],
          orElse: () => AttachmentKind.document,
        ),
        mimeType: json['mimeType'] as String? ?? 'application/octet-stream',
        bytes: json['bytes'] as String? ?? '',
        name: json['name'] as String?,
        thumbnail: json['thumbnail'] as String?,
        width: json['width'] as int?,
        height: json['height'] as int?,
        // Read as `num` for the reason a coordinate is everywhere here: another
        // writer may hand a whole number back as an int.
        lat: (json['lat'] as num?)?.toDouble(),
        lon: (json['lon'] as num?)?.toDouble(),
        positionSource: AttachmentPositionSource.values
            .where((s) => s.name == json['positionSource'])
            .firstOrNull,
        sortOrder: json['sortOrder'] as int? ?? 0,
        isCover: json['isCover'] as bool? ?? false,
      );
}

/// A [Tracks] row: the line an entry followed, with where the line came from.
///
/// The points ride as the packed string the column holds — it is already
/// compact, printable and the format every mapping tool reads, so unpacking it
/// into a JSON array would quadruple the bundle to say the same thing. The
/// source travels by **name**, not index, for the reason every portable enum
/// here does: an index is a promise about the order of a Dart declaration, and
/// a name survives one being inserted. So does [display], which is a statement
/// about this line and travels with it for the same reason an entry's color
/// does; an older app that ignores the field imports the trip it would have
/// imported anyway, which is why this bumps no format version either.
class BundleTrack {
  const BundleTrack({
    this.uid,
    required this.points,
    required this.source,
    this.name,
    this.sortOrder = 0,
    this.display = TrackDisplay.auto,
    this.elevations,
  });

  /// See [BundleGroup.uid].
  final String? uid;

  /// The line's heights as `encodeTrackElevations` packs them, one per point,
  /// or null. The packed string for the reason [points] is one.
  final String? elevations;

  final String points;
  final TrackSource source;
  final String? name;
  final int sortOrder;
  final TrackDisplay display;

  Map<String, dynamic> toJson() => {
    'uid': ?uid,
    'points': points,
    'source': source.name,
    'name': name,
    'sortOrder': sortOrder,
    // Only when it says something: a bundle from before this field, and the
    // great majority of lines after it, mean `auto`, and writing it out would
    // grow every bundle to state the default.
    if (display != TrackDisplay.auto) 'display': display.name,
    // Only when the line has heights; an older app ignores the key and imports
    // the line it would have imported anyway.
    if (elevations != null) 'elevations': elevations,
  };

  factory BundleTrack.fromJson(Map<String, dynamic> json) => BundleTrack(
    uid: json['uid'] as String?,
    points: json['points'] as String,
    // A source this app does not know is read as an import: the line is still a
    // line, and refusing the whole trip over a label would be the wrong trade.
    source: TrackSource.values.firstWhere(
      (s) => s.name == json['source'],
      orElse: () => TrackSource.imported,
    ),
    name: json['name'] as String?,
    sortOrder: json['sortOrder'] as int? ?? 0,
    // Absent, or a word this app does not know, both mean "no override" — which
    // is what every line meant before the field existed.
    display: TrackDisplay.values.firstWhere(
      (d) => d.name == json['display'],
      orElse: () => TrackDisplay.auto,
    ),
    elevations: json['elevations'] as String?,
  );
}

/// A [Currencies] row, carried by code rather than id. [rate] is what one unit
/// was worth in the *sender's* base currency; the importer only adopts it when
/// its own base has the same code, since a rate against someone else's base
/// says nothing here.
///
/// The rate is written twice: as `rate`, a float, and as `rateMicros`, the
/// integer in millionths that an app before schema v47 stored and reads. An
/// older app ignores the first and still gets a rate from the second, so the
/// precise one needs no new format version. A reader prefers `rate`.
class BundleCurrency {
  const BundleCurrency({
    required this.code,
    required this.symbol,
    this.rate,
    this.isBase = false,
  });

  final String code;
  final String symbol;
  final double? rate;

  /// Whether this was the sender's base currency.
  final bool isBase;

  Map<String, dynamic> toJson() => {
    'code': code,
    'symbol': symbol,
    'rate': rate,
    'rateMicros': _legacyMicros(rate),
    'isBase': isBase,
  };

  factory BundleCurrency.fromJson(Map<String, dynamic> json) {
    final rate = (json['rate'] as num?)?.toDouble();
    final micros = json['rateMicros'] as int?;
    final read = rate ?? (micros == null ? null : micros / 1000000);
    return BundleCurrency(
      code: json['code'] as String,
      symbol: json['symbol'] as String,
      // A file from outside: a rate that converts nothing is no rate.
      rate: read != null && isValidRate(read) ? read : null,
      isBase: json['isBase'] as bool? ?? false,
    );
  }

  /// [rate] in the millionths an older app reads, or null where that rounds
  /// to nothing: a rate of 0 would convert every amount to 0 there.
  static int? _legacyMicros(double? rate) {
    if (rate == null) return null;
    final micros = (rate * 1000000).round();
    return micros > 0 ? micros : null;
  }
}

/// The currencies the bundle format knew before v3: the four the [Currency]
/// enum used to be, under the names it wrote them as. **Frozen** — it describes
/// what older bundles hold and what an older app can read, so appending to the
/// enum must not change it.
const Map<String, String> _legacyCurrencyTokens = {
  'EUR': 'eur',
  'USD': 'usd',
  'GBP': 'gbp',
  'CHF': 'chf',
};

/// The currencies a bundle is assumed to hold when it names none — the four
/// above, with EUR as the base. Only ever the stand-in for a bundle written
/// before currencies were managed.
const List<BundleCurrency> kBuiltinBundleCurrencies = [
  BundleCurrency(code: 'EUR', symbol: '\u20AC', isBase: true),
  BundleCurrency(code: 'USD', symbol: r'US$'),
  BundleCurrency(code: 'GBP', symbol: '\u00A3'),
  BundleCurrency(code: 'CHF', symbol: 'CHF'),
];

/// The token a currency [code] is written under in a bundle: the name the old
/// enum used when the code is one of [_legacyCurrencyTokens], and the code
/// itself otherwise.
///
/// The indirection keeps an ordinary trip readable by an app from before
/// currencies were managed, which expects that name here — see
/// [TripBundle.currentFormatVersion]. [bundleCurrencyCode] reads it back.
String bundleCurrencyToken(String code) => _legacyCurrencyTokens[code] ?? code;

/// The currency code a bundle's [token] names — the inverse of
/// [bundleCurrencyToken], accepting both spellings so v3 and older bundles read
/// the same way.
String bundleCurrencyCode(String token) {
  for (final entry in _legacyCurrencyTokens.entries) {
    if (entry.value == token) return entry.key;
  }
  return token;
}

/// Whether a trip whose costs use [codes] has to go out as a v3 bundle: it does
/// exactly when some currency is one the old enum never had, and so cannot be
/// written under a name an older app would recognise.
bool bundleNeedsCurrencyFormat(Iterable<String> codes) =>
    codes.any((code) => !_legacyCurrencyTokens.containsKey(code));

/// A [Costs] row. A cost attaches to exactly one of an item, a group, or the
/// trip: [itemLocalId] and [groupLocalId] refer to bundle-local ids and are both
/// null for a trip-level cost. [paidBy] and [beneficiaries] are person names.
class BundleCost {
  const BundleCost({
    this.uid,
    this.itemLocalId,
    this.groupLocalId,
    required this.amountMinor,
    required this.currency,
    required this.reason,
    this.paidBy,
    this.paid = false,
    this.isTransfer = false,
    this.isReimbursement = false,
    required this.createdAt,
    this.beneficiaries = const [],
    this.invited = const [],
  });

  /// See [BundleGroup.uid].
  final String? uid;

  final int? itemLocalId;
  final int? groupLocalId;
  final int amountMinor;

  /// The currency's [Currencies.code] — its identity across databases. Listed
  /// with its symbol and rate in [TripBundle.currencies].
  final String currency;
  final String reason;
  final String? paidBy;
  final bool paid;

  /// Whether this row is a transfer between two people rather than an expense
  /// ([Costs.isTransfer]): [paidBy] handed the money to its one beneficiary.
  /// Absent in bundles written before transfers existed, and read back as
  /// false there — an older bundle only ever held expenses.
  final bool isTransfer;

  /// Whether this transfer came from outside the group
  /// ([Costs.isReimbursement]), and so moves no balance. Only meaningful on a
  /// [isTransfer] row; absent before v5 and read back as false.
  final bool isReimbursement;

  final DateTime createdAt;

  /// Person names this cost was split among; empty means "all participants".
  final List<String> beneficiaries;

  /// Those of [beneficiaries] the payer invited ([CostBeneficiaries.invited]).
  /// Written only when there are any, and absent before v6.
  final List<String> invited;

  Map<String, dynamic> toJson() => {
    'uid': ?uid,
    'itemLocalId': itemLocalId,
    'groupLocalId': groupLocalId,
    'amountMinor': amountMinor,
    'currency': bundleCurrencyToken(currency),
    'reason': reason,
    'paidBy': paidBy,
    'paid': paid,
    'isTransfer': isTransfer,
    'isReimbursement': isReimbursement,
    'createdAt': _encodeDate(createdAt),
    'beneficiaries': beneficiaries,
    if (invited.isNotEmpty) 'invited': invited,
  };

  factory BundleCost.fromJson(Map<String, dynamic> json) => BundleCost(
    uid: json['uid'] as String?,
    itemLocalId: json['itemLocalId'] as int?,
    groupLocalId: json['groupLocalId'] as int?,
    amountMinor: json['amountMinor'] as int,
    currency: bundleCurrencyCode(json['currency'] as String),
    reason: json['reason'] as String,
    paidBy: json['paidBy'] as String?,
    paid: json['paid'] as bool? ?? false,
    isTransfer: json['isTransfer'] as bool? ?? false,
    isReimbursement: json['isReimbursement'] as bool? ?? false,
    createdAt: _decodeDate(json['createdAt'] as String)!,
    beneficiaries: [
      for (final b in (json['beneficiaries'] as List? ?? const [])) b as String,
    ],
    invited: [
      for (final b in (json['invited'] as List? ?? const [])) b as String,
    ],
  );
}

/// A [Checklists] row together with its [ChecklistItems]. [localId] is unused on
/// import (checklists don't reference each other) but kept for symmetry.
class BundleChecklist {
  const BundleChecklist({
    this.uid,
    required this.localId,
    this.title = '',
    this.sortOrder = 0,
    this.collapsed = false,
    required this.createdAt,
    this.items = const [],
  });

  /// See [BundleGroup.uid].
  final String? uid;

  final int localId;
  final String title;
  final int sortOrder;
  final bool collapsed;
  final DateTime createdAt;
  final List<BundleChecklistItem> items;

  Map<String, dynamic> toJson() => {
    'uid': ?uid,
    'localId': localId,
    'title': title,
    'sortOrder': sortOrder,
    'collapsed': collapsed,
    'createdAt': _encodeDate(createdAt),
    'items': [for (final i in items) i.toJson()],
  };

  factory BundleChecklist.fromJson(Map<String, dynamic> json) =>
      BundleChecklist(
        uid: json['uid'] as String?,
        localId: json['localId'] as int,
        title: json['title'] as String? ?? '',
        sortOrder: json['sortOrder'] as int? ?? 0,
        collapsed: json['collapsed'] as bool? ?? false,
        createdAt: _decodeDate(json['createdAt'] as String)!,
        items: [
          for (final i in (json['items'] as List? ?? const []))
            BundleChecklistItem.fromJson(i as Map<String, dynamic>),
        ],
      );
}

/// A single [ChecklistItems] row.
class BundleChecklistItem {
  const BundleChecklistItem({
    this.uid,
    required this.label,
    this.done = false,
    this.sortOrder = 0,
    required this.createdAt,
  });

  /// See [BundleGroup.uid].
  final String? uid;

  final String label;
  final bool done;
  final int sortOrder;
  final DateTime createdAt;

  Map<String, dynamic> toJson() => {
    'uid': ?uid,
    'label': label,
    'done': done,
    'sortOrder': sortOrder,
    'createdAt': _encodeDate(createdAt),
  };

  factory BundleChecklistItem.fromJson(Map<String, dynamic> json) =>
      BundleChecklistItem(
        uid: json['uid'] as String?,
        label: json['label'] as String,
        done: json['done'] as bool? ?? false,
        sortOrder: json['sortOrder'] as int? ?? 0,
        createdAt: _decodeDate(json['createdAt'] as String)!,
      );
}

// --- serialization helpers ---

/// Dates are encoded as ISO-8601 strings, preserving the wall-clock value so a
/// calendar day (itinerary date, normalized to midnight) survives crossing
/// timezones unchanged.
String? _encodeDate(DateTime? d) => d?.toIso8601String();

DateTime? _decodeDate(String? s) => s == null ? null : DateTime.parse(s);

/// A calendar day. Older apps wrote another hour than midnight when the
/// device had changed its time zone, westwards on the day before.
DateTime? _decodeDay(String? s) =>
    s == null ? null : nearestDay(_decodeDate(s)!);

T _enumByName<T extends Enum>(List<T> values, String name) {
  for (final v in values) {
    if (v.name == name) return v;
  }
  throw FormatException('Unknown ${values.first.runtimeType} value: $name');
}
