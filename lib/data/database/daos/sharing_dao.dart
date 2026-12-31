import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../features/itinerary/entry_times.dart';
import '../../../features/sharing/merge/trip_entries.dart';
import '../../../features/sharing/merge/trip_history.dart';
import '../../../features/sharing/merge/trip_merge.dart';
import '../../../features/sharing/trip_bundle.dart';
import '../app_database.dart';
import '../tables.dart';

part 'sharing_dao.g.dart';

/// A trip as this device has it: what a file of it holds, the same by id
/// across devices, which row has which id, and its history.
typedef TripCopy = ({
  TripBundle bundle,
  Map<String, MergeEntry> entries,
  Map<String, String> rowUids,
  TripHistory history,
});

/// Reads a single trip and everything hanging off it into a portable
/// [TripBundle] (and, later, writes one back). Spans every trip-scoped table
/// plus the global rosters ([People], [CostReasons], [Currencies]) it must
/// denormalize, so it lives in its own accessor rather than any one feature's
/// DAO.
@DriftAccessor(
  tables: [
    Trips,
    Tracks,
    ItemGroups,
    AlternativeSets,
    Alternatives,
    ItineraryItems,
    Costs,
    CostReasons,
    Currencies,
    TransportModes,
    Tags,
    TripTags,
    People,
    TripParticipants,
    CostBeneficiaries,
    Checklists,
    ChecklistItems,
    CollapsedDays,
    Attachments,
    AttachmentBlobs,
    TripHistories,
  ],
)
class SharingDao extends DatabaseAccessor<AppDatabase> with _$SharingDaoMixin {
  SharingDao(super.db);

  /// Assembles the trip [tripId] and all of its data into a [TripBundle].
  /// Returns null if no such trip exists. Row IDs are carried through as the
  /// bundle's opaque local keys; references to the shared [People] and
  /// [CostReasons] rosters are denormalized to names / labels.
  ///
  /// With [uidOf], every row also carries its id across devices. Without
  /// [files], attachments come without their bytes, for a caller that only
  /// looks at the plan.
  Future<TripBundle?> exportTrip(
    int tripId, {
    bool files = true,
    String Function(TripRowKind kind, int rowId)? uidOf,
  }) async {
    final trip = await (select(
      trips,
    )..where((t) => t.id.equals(tripId))).getSingleOrNull();
    if (trip == null) return null;

    final groupRows = await (select(
      itemGroups,
    )..where((g) => g.tripId.equals(tripId))).get();
    final setRows = await (select(
      alternativeSets,
    )..where((s) => s.tripId.equals(tripId))).get();
    final branchRows = setRows.isEmpty
        ? <Alternative>[]
        : await (select(alternatives)
                ..where((a) => a.setId.isIn([for (final s in setRows) s.id]))
                ..orderBy([(a) => OrderingTerm(expression: a.sortOrder)]))
              .get();
    final itemRows = await (select(
      itineraryItems,
    )..where((i) => i.tripId.equals(tripId))).get();
    // One query for every line in the trip, joined to its entry — an itinerary
    // is mostly entries with no track, so a query per item would be mostly
    // empty answers.
    final trackRows =
        await (select(tracks).join([
              innerJoin(
                itineraryItems,
                itineraryItems.id.equalsExp(tracks.itemId),
              ),
            ])..where(itineraryItems.tripId.equals(tripId)))
            .map((row) => row.readTable(tracks))
            .get();
    // Attachments in one query for the whole trip, joined to whichever of the
    // two owners they hang on — an itinerary is mostly entries with no file, so
    // a query per entry would be mostly empty answers. The payloads come
    // separately: they are the one thing here that can be megabytes, and
    // reading them means reading the metadata twice over otherwise.
    final attachmentRows =
        await (select(attachments).join([
              leftOuterJoin(
                itineraryItems,
                itineraryItems.id.equalsExp(attachments.itemId),
              ),
              leftOuterJoin(
                itemGroups,
                itemGroups.id.equalsExp(attachments.groupId),
              ),
            ])..where(
              itineraryItems.tripId.equals(tripId) |
                  itemGroups.tripId.equals(tripId) |
                  attachments.tripId.equals(tripId),
            ))
            .map((row) => row.readTable(attachments))
            .get();
    final attachmentBytes = attachmentRows.isEmpty || !files
        ? <int, Uint8List>{}
        : {
            for (final row
                in await (select(attachmentBlobs)..where(
                      (b) => b.attachmentId.isIn([
                        for (final a in attachmentRows) a.id,
                      ]),
                    ))
                    .get())
              row.attachmentId: row.bytes,
          };
    List<BundleAttachment> attachmentsOf({
      int? itemId,
      int? groupId,
      bool onTrip = false,
    }) => [
      for (final a in attachmentRows)
        if (a.itemId == itemId &&
            a.groupId == groupId &&
            (a.tripId != null) == onTrip)
          BundleAttachment(
            uid: uidOf?.call(TripRowKind.attachment, a.id),
            kind: a.kind,
            mimeType: a.mimeType,
            name: a.name,
            bytes: base64Encode(attachmentBytes[a.id] ?? Uint8List(0)),
            thumbnail: a.thumbnail == null ? null : base64Encode(a.thumbnail!),
            width: a.width,
            height: a.height,
            lat: a.lat,
            lon: a.lon,
            positionSource: a.positionSource,
            sortOrder: a.sortOrder,
            isCover: a.id == trip.coverAttachmentId,
          ),
    ];

    final costRows = await _costsForTrip(tripId);
    final beneficiariesByCost = await _beneficiaryNamesByCost(tripId);
    final invitedByCost = await _beneficiaryNamesByCost(
      tripId,
      invitedOnly: true,
    );
    final checklistRows = await (select(
      checklists,
    )..where((c) => c.tripId.equals(tripId))).get();
    final checklistItemRows = checklistRows.isEmpty
        ? <ChecklistItem>[]
        : await (select(checklistItems)..where(
                (ci) =>
                    ci.checklistId.isIn([for (final c in checklistRows) c.id]),
              ))
              .get();
    final collapsedRows = await (select(
      collapsedDays,
    )..where((d) => d.tripId.equals(tripId))).get();
    final participantNames = await _participantNames(tripId);
    // Denormalized to names like the participants and the cost reasons: a tag's
    // identity is its name, and the sender's row ids mean nothing here.
    final tagNames = await _tagNames(tripId);
    final reasonIcons = await _reasonIconsFor({
      for (final c in costRows) c.reason,
    });

    // Currencies are denormalized to their codes: a cost names one, and the
    // definitions ride along so the recipient (and the PDF/.ics builders, which
    // see only the bundle) can label and convert amounts. The base is always
    // included even if nothing was spent in it — it is what the rates mean.
    final currencyRows = await db.currencyDao.allCurrencies();
    final currencyById = {for (final c in currencyRows) c.id: c};
    final usedCurrencyCodes = <String>{
      for (final c in costRows)
        if (currencyById[c.currency] != null) currencyById[c.currency]!.code,
    };
    final bundleCurrencies = [
      for (final c in currencyRows)
        if (c.isBase || usedCurrencyCodes.contains(c.code))
          BundleCurrency(
            code: c.code,
            symbol: c.symbol,
            rate: c.isBase ? 1 : c.rate,
            isBase: c.isBase,
          ),
    ];

    // Modes are denormalized to a portable key per leg (a built-in's key or a
    // custom mode's name); a custom mode's icon is carried alongside so it
    // survives import.
    final modeRows = await select(transportModes).get();
    final modeById = {for (final m in modeRows) m.id: m};
    final modeIcons = <String, int>{};
    for (final i in itemRows) {
      final row = i.mode == null ? null : modeById[i.mode];
      if (row != null &&
          row.builtinKey == null &&
          row.name != null &&
          row.iconId != null) {
        modeIcons[row.name!] = row.iconId!;
      }
    }

    return TripBundle(
      // Each version is stamped only when the trip actually needs it, so an
      // older app keeps reading what it can read. Decisions force v2 — an older
      // app would flatten every option into the day — and a currency the old
      // enum never had forces v3, since there is no name to write it under that
      // such an app would recognise.
      // A routine forces v4, and so do tags: an older app reads the kind it
      // cannot see as an ordinary trip, which is right for a trip but would
      // land a routine as a dated one whose entries all sit on the 1970 anchor
      // day. Tags it cannot see are only a filing it will not have, but a trip
      // that arrives unfiled is not the trip that was sent.
      // A reimbursement forces v5: an older app would read it as a settlement
      // between travelers and show its receiver owing the source.
      // An invitation forces v6 for the same reason: an older app would show
      // the guest owing the payer the share they were invited to.
      // An entry running through two or more nights forces v7: an older app
      // knows only "ends the next day" and would land it days early.
      // A leg that arrives before it left by the local clocks forces v8: an app
      // that knows no zones reads that arrival as the next morning. So does one
      // that arrives the day before, over the date line.
      formatVersion:
          itemRows.any(
            (i) =>
                i.endDayOffset < 0 ||
                i.fromTimeZone != null &&
                    i.endDayOffset !=
                        settledEndDayOffset(
                          startMinutes: i.startMinutes,
                          endMinutes: i.endMinutes,
                          endDayOffset: i.endDayOffset,
                          actualStartMinutes: i.actualStartMinutes,
                          actualEndMinutes: i.actualEndMinutes,
                        ),
          )
          ? 8
          : itemRows.any((i) => i.endDayOffset > 1)
          ? 7
          : invitedByCost.isNotEmpty
          ? 6
          : costRows.any((c) => c.isTransfer && c.isReimbursement)
          ? 5
          : (trip.kind != TripKind.trip || tagNames.isNotEmpty)
          ? 4
          : bundleNeedsCurrencyFormat(usedCurrencyCodes)
          ? 3
          : (setRows.isEmpty ? 1 : 2),
      schemaVersion: db.schemaVersion,
      trip: BundleTrip(
        title: trip.title,
        destination: trip.destination,
        startDate: trip.startDate,
        endDate: trip.endDate,
        notes: trip.notes,
        kind: trip.kind,
        colorValue: trip.colorValue,
        photosCollapsed: trip.photosCollapsed,
        coverHidden: trip.coverHidden,
        createdAt: trip.createdAt,
      ),
      groups: [
        for (final g in groupRows)
          BundleGroup(
            uid: uidOf?.call(TripRowKind.group, g.id),
            localId: g.id,
            label: g.label,
            collapsed: g.collapsed,
            attachments: attachmentsOf(groupId: g.id),
          ),
      ],
      alternativeSets: [
        for (final s in setRows)
          BundleAlternativeSet(
            uid: uidOf?.call(TripRowKind.decision, s.id),
            localId: s.id,
            date: s.date,
            sortOrder: s.sortOrder,
            label: s.label,
            groupLocalId: s.groupId,
            alternatives: [
              for (final a in branchRows.where((a) => a.setId == s.id))
                BundleAlternative(
                  uid: uidOf?.call(TripRowKind.option, a.id),
                  localId: a.id,
                  label: a.label,
                  sortOrder: a.sortOrder,
                  chosen: a.chosen,
                ),
            ],
          ),
      ],
      items: [
        for (final i in itemRows)
          BundleItem(
            uid: uidOf?.call(TripRowKind.item, i.id),
            localId: i.id,
            groupLocalId: i.groupId,
            alternativeLocalId: i.alternativeId,
            date: i.date,
            sortOrder: i.sortOrder,
            kind: i.kind,
            title: i.title,
            startMinutes: i.startMinutes,
            endMinutes: i.endMinutes,
            actualStartMinutes: i.actualStartMinutes,
            actualEndMinutes: i.actualEndMinutes,
            endDayOffset: i.endDayOffset,
            notes: i.notes,
            colorValue: i.colorValue,
            chordDisplay: i.chordDisplay,
            location: i.location,
            lat: i.lat,
            lon: i.lon,
            mode: _modeKey(i.mode, modeById),
            fromLocation: i.fromLocation,
            toLocation: i.toLocation,
            fromLat: i.fromLat,
            fromLon: i.fromLon,
            toLat: i.toLat,
            toLon: i.toLon,
            stopovers: i.stopovers,
            runStops: i.runStops,
            routePlan: i.routePlan,
            fromPlaceId: i.fromPlaceId,
            toPlaceId: i.toPlaceId,
            fromTimeZone: i.fromTimeZone,
            toTimeZone: i.toTimeZone,
            // The line the entry followed. Read in one query above rather than
            // one per item, since an itinerary is mostly entries with none.
            tracks: [
              for (final t in trackRows.where((t) => t.itemId == i.id))
                BundleTrack(
                  uid: uidOf?.call(TripRowKind.track, t.id),
                  points: t.points,
                  source: t.source,
                  name: t.name,
                  sortOrder: t.sortOrder,
                  display: t.display,
                  elevations: t.elevations,
                ),
            ],
            attachments: attachmentsOf(itemId: i.id),
          ),
      ],
      costs: [
        for (final c in costRows)
          BundleCost(
            uid: uidOf?.call(TripRowKind.cost, c.id),
            itemLocalId: c.itemId,
            groupLocalId: c.groupId,
            amountMinor: c.amountMinor,
            currency: currencyById[c.currency]?.code ?? '',
            reason: c.reason,
            paidBy: c.paidBy,
            paid: c.paid,
            isTransfer: c.isTransfer,
            isReimbursement: c.isReimbursement,
            createdAt: c.createdAt,
            beneficiaries: beneficiariesByCost[c.id] ?? const [],
            invited: invitedByCost[c.id] ?? const [],
          ),
      ],
      attachments: attachmentsOf(onTrip: true),
      checklists: [
        for (final c in checklistRows)
          BundleChecklist(
            uid: uidOf?.call(TripRowKind.checklist, c.id),
            localId: c.id,
            title: c.title,
            sortOrder: c.sortOrder,
            collapsed: c.collapsed,
            createdAt: c.createdAt,
            items: [
              for (final ci in checklistItemRows.where(
                (ci) => ci.checklistId == c.id,
              ))
                BundleChecklistItem(
                  uid: uidOf?.call(TripRowKind.checklistItem, ci.id),
                  label: ci.label,
                  done: ci.done,
                  sortOrder: ci.sortOrder,
                  createdAt: ci.createdAt,
                ),
            ],
          ),
      ],
      collapsedDays: [for (final d in collapsedRows) d.day],
      participants: participantNames,
      tags: tagNames,
      reasonIcons: reasonIcons,
      modeIcons: modeIcons,
      currencies: bundleCurrencies,
    );
  }

  /// [exportTrip] for handing the trip to somebody who may send it back: with
  /// ids that stay the same from one time to the next, and the history a merge
  /// needs, which is brought up to date on the way.
  Future<TripBundle?> shareTrip(int tripId) => transaction(() async {
    final copy = await currentCopy(tripId);
    if (copy == null) return null;
    await writeHistory(tripId, copy.history, copy.rowUids);
    return copy.bundle.withHistory(copy.history.encode(entries: copy.entries));
  });

  /// [shareTrip] for a shared folder, where attachments are files of their own:
  /// the bundle comes without their bytes, and with the row of each by its id
  /// across devices, and the ids of those that were deleted.
  Future<
    ({TripBundle bundle, Map<String, int> attachments, Set<String> deleted})?
  >
  shareForFolder(String tripUid) => transaction(() async {
    final tripId = await tripIdOf(tripUid);
    if (tripId == null) return null;
    final copy = (await currentCopy(tripId, files: false))!;
    await writeHistory(tripId, copy.history, copy.rowUids);
    const attachment = TripRowKind.attachment;
    return (
      bundle: copy.bundle.withHistory(
        copy.history.encode(entries: copy.entries),
      ),
      attachments: {
        for (final MapEntry(key: row, value: uid) in copy.rowUids.entries)
          if (row.startsWith('${attachment.name}:'))
            uid: int.parse(row.substring(attachment.name.length + 1)),
      },
      deleted: {
        for (final MapEntry(key: uid, value: record)
            in copy.history.doc.records.entries)
          if (record.type == attachment.type && !record.live) uid,
      },
    );
  });

  /// The trip here that is [uid] across devices.
  Future<int?> tripIdOf(String uid) async => (await (select(
    tripHistories,
  )..where((h) => h.uid.equals(uid))).getSingleOrNull())?.tripId;

  /// The id across devices of [tripId], which it gets here if it has none.
  Future<String?> uidOfTrip(int tripId) => transaction(() async {
    final copy = await currentCopy(tripId, files: false);
    if (copy == null) return null;
    await writeHistory(tripId, copy.history, copy.rowUids);
    return copy.history.uid;
  });

  /// The trip [tripId] as it is now, with its history brought up to date. Only
  /// reads; [writeHistory] keeps the result. See [exportTrip] for [files].
  Future<TripCopy?> currentCopy(int tripId, {bool files = true}) async {
    final stored = await (select(
      tripHistories,
    )..where((h) => h.tripId.equals(tripId))).getSingleOrNull();
    final known = stored == null
        ? const <String, dynamic>{}
        : jsonDecode(stored.rowUids) as Map<String, dynamic>;
    // Only what is asked for is kept, so rows deleted since drop out.
    final rowUids = <String, String>{};
    final bundle = await exportTrip(
      tripId,
      files: files,
      uidOf: (kind, rowId) => rowUids.putIfAbsent(
        kind.key(rowId),
        () => known[kind.key(rowId)] as String? ?? newUid(),
      ),
    );
    if (bundle == null) return null;

    final history = stored == null
        ? TripHistory(uid: newUid())
        : TripHistory.decode(
            jsonDecode(stored.document) as Map<String, dynamic>,
          );
    final entries = tripEntries(bundle, tripUid: history.uid);
    return (
      bundle: bundle,
      entries: entries,
      rowUids: rowUids,
      history: TripHistory(
        uid: history.uid,
        doc: history.doc.stamp(
          entries,
          replica: db.replicaId,
          schema: tripMergeSchema,
        ),
      ),
    );
  }

  /// Keeps [history] for the trip [tripId], with [rowUids] saying which row is
  /// which record in it, by [TripRowKind.key].
  Future<void> writeHistory(
    int tripId,
    TripHistory history,
    Map<String, String> rowUids,
  ) => into(tripHistories).insertOnConflictUpdate(
    TripHistoriesCompanion.insert(
      tripId: Value(tripId),
      uid: history.uid,
      rowUids: jsonEncode(rowUids),
      document: jsonEncode(history.encode()),
    ),
  );

  /// The history [bundle] brings along, and the trip in this database that is
  /// the same one, if there is one. Null when the bundle was shared without a
  /// history or the history makes no sense.
  Future<({TripHistory history, int? tripId})?> readHistory(
    TripBundle bundle,
  ) async {
    final TripHistory history;
    try {
      final read = TripHistory.of(bundle);
      if (read == null) return null;
      history = read;
    } on FormatException {
      return null;
    }
    final existing = await (select(
      tripHistories,
    )..where((h) => h.uid.equals(history.uid))).getSingleOrNull();
    return (history: history, tripId: existing?.tripId);
  }

  /// Refuses a bundle from an app too new to be read.
  void checkVersion(TripBundle bundle) {
    if (bundle.formatVersion > TripBundle.currentFormatVersion) {
      throw IncompatibleBundleException(
        'Bundle format v${bundle.formatVersion} is newer than supported '
        'v${TripBundle.currentFormatVersion}.',
      );
    }
  }

  /// The portable key for a leg's mode row id: a built-in's `builtinKey`, or a
  /// custom mode's name. Null when the leg has no mode (or its row is gone).
  String? _modeKey(int? modeId, Map<int, TransportModeRow> byId) {
    if (modeId == null) return null;
    final row = byId[modeId];
    return row?.builtinKey ?? row?.name;
  }

  /// Imports [bundle] as a brand-new trip, returning its id. Runs in a single
  /// transaction so a failure leaves nothing behind.
  ///
  /// Global rosters are merged, not duplicated: [People] and [CostReasons] are
  /// matched by their unique name / label, created only when missing. An
  /// imported person never carries the sender's `isMe` flag, and an existing
  /// reason keeps the importer's own icon. Every trip-internal reference is
  /// remapped from the bundle's local keys to the freshly-inserted row ids.
  ///
  /// The history of a shared trip is taken over with it, so that the two copies
  /// can be merged later.
  Future<int> importTrip(TripBundle bundle) {
    checkVersion(bundle);
    return transaction(() async {
      // With the trip here already, this becomes a copy independent of it.
      final read = await readHistory(bundle);
      final history = read?.tripId == null ? read?.history : null;
      final rowUids = <String, String>{};
      void remember(TripRowKind kind, String? uid, int rowId) {
        if (uid != null) rowUids[kind.key(rowId)] = uid;
      }

      // People for every referenced name: participants, beneficiaries, and
      // payers. `paidBy` is stored as text on the cost, but seeding the roster
      // keeps the payer selectable afterwards, as elsewhere in the app.
      final personNames = <String>{
        ...bundle.participants,
        for (final c in bundle.costs) ...[
          if (c.paidBy != null) c.paidBy!,
          ...c.beneficiaries,
        ],
      };
      final personIds = <String, int>{};
      for (final name in personNames) {
        personIds[name] = await ensurePerson(name);
      }

      await ensureReasons({for (final c in bundle.costs) c.reason}, bundle);

      final tripId = await into(trips).insert(
        TripsCompanion.insert(
          title: bundle.trip.title,
          destination: Value(bundle.trip.destination),
          startDate: Value(bundle.trip.startDate),
          endDate: Value(bundle.trip.endDate),
          notes: Value(bundle.trip.notes),
          kind: Value(bundle.trip.kind),
          colorValue: Value(bundle.trip.colorValue),
          photosCollapsed: Value(bundle.trip.photosCollapsed),
          coverHidden: Value(bundle.trip.coverHidden),
          createdAt: Value(bundle.trip.createdAt),
        ),
      );

      // Groups first, so items and costs can point at their new ids.
      final groupIds = <int, int>{};
      for (final g in bundle.groups) {
        groupIds[g.localId] = await into(itemGroups).insert(
          ItemGroupsCompanion.insert(
            tripId: tripId,
            label: Value(g.label),
            collapsed: Value(g.collapsed),
          ),
        );
        remember(TripRowKind.group, g.uid, groupIds[g.localId]!);
        await _writeAttachments(
          g.attachments,
          importedTripId: tripId,
          remember: remember,
          groupId: groupIds[g.localId],
        );
      }

      // Decisions and their options next, for the same reason: an item planned
      // inside an option needs the option's fresh id.
      final branchIds = <int, int>{};
      for (final s in bundle.alternativeSets) {
        final setId = await into(alternativeSets).insert(
          AlternativeSetsCompanion.insert(
            tripId: tripId,
            date: s.date,
            sortOrder: Value(s.sortOrder),
            label: Value(s.label),
            groupId: Value(_mapId(groupIds, s.groupLocalId)),
          ),
        );
        remember(TripRowKind.decision, s.uid, setId);
        for (final a in s.alternatives) {
          branchIds[a.localId] = await into(alternatives).insert(
            AlternativesCompanion.insert(
              setId: setId,
              label: Value(a.label),
              sortOrder: Value(a.sortOrder),
              chosen: Value(a.chosen),
            ),
          );
          remember(TripRowKind.option, a.uid, branchIds[a.localId]!);
        }
      }

      // Resolve each leg's mode key to a local mode row, seeding a missing
      // built-in or creating a missing custom mode as we go. Cached by key so a
      // mode shared by many legs is resolved once.
      final modeIds = <String, int>{};

      // Same for each cost's currency code; see [ensureCurrency].
      final currencyIds = <String, int>{};

      final itemIds = <int, int>{};
      for (final i in bundle.items) {
        itemIds[i.localId] = await into(itineraryItems).insert(
          ItineraryItemsCompanion.insert(
            tripId: tripId,
            groupId: Value(_mapId(groupIds, i.groupLocalId)),
            alternativeId: Value(_mapId(branchIds, i.alternativeLocalId)),
            date: i.date,
            sortOrder: Value(i.sortOrder),
            kind: i.kind,
            title: Value(i.title),
            startMinutes: Value(i.startMinutes),
            endMinutes: Value(i.endMinutes),
            actualStartMinutes: Value(i.actualStartMinutes),
            actualEndMinutes: Value(i.actualEndMinutes),
            // A bundle written before an end day could be given may hold a
            // hand-entered night train that ends before it starts; it is read
            // the way the v40 migration read the same record in a database.
            // With time zones an earlier arrival needs no such reading.
            endDayOffset: Value(
              i.fromTimeZone != null
                  ? i.endDayOffset
                  : settledEndDayOffset(
                      startMinutes: i.startMinutes,
                      endMinutes: i.endMinutes,
                      endDayOffset: i.endDayOffset,
                      actualStartMinutes: i.actualStartMinutes,
                      actualEndMinutes: i.actualEndMinutes,
                    ),
            ),
            notes: Value(i.notes),
            colorValue: Value(i.colorValue),
            chordDisplay: Value(i.chordDisplay),
            location: Value(i.location),
            lat: Value(i.lat),
            lon: Value(i.lon),
            mode: Value(await ensureMode(i.mode, bundle, modeIds)),
            fromLocation: Value(i.fromLocation),
            toLocation: Value(i.toLocation),
            fromLat: Value(i.fromLat),
            fromLon: Value(i.fromLon),
            toLat: Value(i.toLat),
            toLon: Value(i.toLon),
            stopovers: Value(i.stopovers),
            runStops: Value(i.runStops),
            routePlan: Value(i.routePlan),
            fromPlaceId: Value(i.fromPlaceId),
            toPlaceId: Value(i.toPlaceId),
            fromTimeZone: Value(i.fromTimeZone),
            toTimeZone: Value(i.toTimeZone),
          ),
        );
        remember(TripRowKind.item, i.uid, itemIds[i.localId]!);
        for (final t in i.tracks) {
          final trackId = await into(tracks).insert(
            TracksCompanion.insert(
              itemId: itemIds[i.localId]!,
              source: Value(t.source),
              name: Value(t.name),
              // Not decoded and re-encoded: the string is the storage format on
              // both sides, and a round trip through coordinates would round
              // every point a second time. A string that is *not* one of ours
              // fails when the map first reads it, which is where the error
              // belongs — an unreadable line must not cost the whole import.
              points: t.points,
              elevations: Value(t.elevations),
              sortOrder: Value(t.sortOrder),
              display: Value(t.display),
            ),
          );
          remember(TripRowKind.track, t.uid, trackId);
        }
        await _writeAttachments(
          i.attachments,
          importedTripId: tripId,
          remember: remember,
          itemId: itemIds[i.localId],
        );
      }

      // The trip's own paperwork, which hangs on nothing inside it.
      await _writeAttachments(
        bundle.attachments,
        importedTripId: tripId,
        remember: remember,
        tripId: tripId,
      );

      for (final c in bundle.costs) {
        final itemId = _mapId(itemIds, c.itemLocalId);
        final groupId = _mapId(groupIds, c.groupLocalId);
        // A cost attaches to exactly one target. Fall back to the trip if it was
        // a trip-level cost (or, defensively, if its item/group didn't resolve).
        final tripLevel = itemId == null && groupId == null;
        final costId = await into(costs).insert(
          CostsCompanion.insert(
            itemId: Value(itemId),
            groupId: Value(groupId),
            tripId: Value(tripLevel ? tripId : null),
            amountMinor: c.amountMinor,
            currency: await ensureCurrency(c.currency, bundle, currencyIds),
            reason: c.reason,
            paidBy: Value(c.paidBy),
            paid: Value(c.paid),
            isTransfer: Value(c.isTransfer),
            // Only a transfer can be one, whatever the file says.
            isReimbursement: Value(c.isTransfer && c.isReimbursement),
            createdAt: Value(c.createdAt),
          ),
        );
        remember(TripRowKind.cost, c.uid, costId);
        await writeBeneficiaries(
          costId,
          among: c.beneficiaries,
          invited: c.invited,
          payer: c.paidBy,
          isTransfer: c.isTransfer,
        );
      }

      for (final cl in bundle.checklists) {
        final checklistId = await into(checklists).insert(
          ChecklistsCompanion.insert(
            tripId: tripId,
            title: Value(cl.title),
            sortOrder: Value(cl.sortOrder),
            collapsed: Value(cl.collapsed),
            createdAt: Value(cl.createdAt),
          ),
        );
        remember(TripRowKind.checklist, cl.uid, checklistId);
        for (final ci in cl.items) {
          final checklistItemId = await into(checklistItems).insert(
            ChecklistItemsCompanion.insert(
              checklistId: checklistId,
              label: ci.label,
              done: Value(ci.done),
              sortOrder: Value(ci.sortOrder),
              createdAt: Value(ci.createdAt),
            ),
          );
          remember(TripRowKind.checklistItem, ci.uid, checklistItemId);
        }
      }

      for (final day in bundle.collapsedDays) {
        await into(collapsedDays).insert(
          CollapsedDaysCompanion.insert(tripId: tripId, day: day),
          mode: InsertMode.insertOrIgnore,
        );
      }

      for (final name in bundle.participants) {
        await into(tripParticipants).insert(
          TripParticipantsCompanion.insert(
            tripId: tripId,
            personId: personIds[name]!,
          ),
          mode: InsertMode.insertOrIgnore,
        );
      }

      // A tag is matched by name and created only when missing. One the
      // recipient already uses keeps *their* colour and ordering: the sender's
      // filing scheme travels, their styling of it does not.
      for (final name in bundle.tags) {
        final tagId = await attachedDatabase.tagDao.ensureTag(name);
        await into(tripTags).insert(
          TripTagsCompanion.insert(tripId: tripId, tagId: tagId),
          mode: InsertMode.insertOrIgnore,
        );
      }

      if (history != null) {
        // A file that could not be read was skipped above. It is unknown here,
        // which must not reach the others as a deletion.
        final written = rowUids.values.toSet();
        final skipped = {
          for (final e in history.doc.records.entries)
            if (e.value.live &&
                TripRowKind.values.any((k) => k.type == e.value.type) &&
                !written.contains(e.key))
              e.key,
        };
        await writeHistory(
          tripId,
          TripHistory(uid: history.uid, doc: history.doc.forget(skipped)),
          rowUids,
        );
      }

      return tripId;
    });
  }

  /// Records who the cost [costId], which has nobody yet, is split among.
  ///
  /// An invitation is kept only where it means something (on an expense with a
  /// payer, for somebody else), whatever the file says, as `CostController` is
  /// the rule on the way in from the form.
  Future<void> writeBeneficiaries(
    int costId, {
    required Iterable<String> among,
    required Iterable<String> invited,
    required String? payer,
    required bool isTransfer,
  }) async {
    final canInvite = !isTransfer && payer != null && payer.isNotEmpty;
    for (final name in among) {
      await into(costBeneficiaries).insert(
        CostBeneficiariesCompanion.insert(
          costId: costId,
          personId: await ensurePerson(name),
          invited: Value(canInvite && name != payer && invited.contains(name)),
        ),
        mode: InsertMode.insertOrIgnore,
      );
    }
  }

  /// Resolves a person by their unique [name], creating the roster row if it
  /// doesn't exist yet. The `isMe` flag is never imported.
  Future<int> ensurePerson(String name) async {
    await into(people).insert(
      PeopleCompanion.insert(name: name),
      mode: InsertMode.insertOrIgnore,
    );
    final person = await (select(
      people,
    )..where((p) => p.name.equals(name))).getSingle();
    return person.id;
  }

  /// Ensures a [CostReasons] row exists for every one of [labels], reasons of
  /// the bundle's costs. A new reason adopts the bundle's icon; an existing one keeps the
  /// icon the importer already chose.
  Future<void> ensureReasons(Set<String> labels, TripBundle bundle) async {
    if (labels.isEmpty) return;
    final existing = await (select(
      costReasons,
    )..where((r) => r.label.isIn(labels.toList()))).get();
    final existingLabels = {for (final r in existing) r.label};
    for (final label in labels) {
      if (existingLabels.contains(label)) continue;
      await into(costReasons).insert(
        CostReasonsCompanion.insert(
          label: label,
          iconId: Value(bundle.reasonIcons[label]),
        ),
      );
    }
  }

  /// Resolves a bundle mode [key] to a local `TransportModes` row id, creating
  /// the row if needed: a built-in whose key isn't present is seeded (the user
  /// may have deleted it), and an unknown key is taken as a custom mode and
  /// created with its shared icon. Results are cached in [cache] for the import.
  Future<int?> ensureMode(
    String? key,
    TripBundle bundle,
    Map<String, int> cache,
  ) async {
    if (key == null) return null;
    final cached = cache[key];
    if (cached != null) return cached;

    final isBuiltin = TransportMode.values.any((m) => m.name == key);
    final match =
        await (select(transportModes)..where(
              (m) => isBuiltin ? m.builtinKey.equals(key) : m.name.equals(key),
            ))
            .getSingleOrNull();
    final id =
        match?.id ??
        await into(transportModes).insert(
          TransportModesCompanion.insert(
            builtinKey: Value(isBuiltin ? key : null),
            name: Value(isBuiltin ? null : key),
            iconId: Value(isBuiltin ? null : bundle.modeIcons[key]),
            sortOrder: Value(await _nextModeSortOrder()),
          ),
        );
    cache[key] = id;
    return id;
  }

  /// Resolves a bundle currency [code] to a local `Currencies` row id, creating
  /// the row if needed — the user may have deleted a built-in, or the sender may
  /// use a currency this database has never seen.
  ///
  /// A newly created currency takes the bundle's symbol, but its **rate only
  /// when the two databases share a base**: a rate is a number against one
  /// particular currency, so adopting one measured against the sender's base
  /// would quietly misprice everything. An existing currency is left exactly as
  /// it is — its code, symbol and rate are the importer's own settings, not the
  /// sender's to overwrite. Results are cached in [cache] for the import.
  Future<int> ensureCurrency(
    String code,
    TripBundle bundle,
    Map<String, int> cache,
  ) async {
    final cached = cache[code];
    if (cached != null) return cached;

    final match = await (select(
      currencies,
    )..where((c) => c.code.equals(code))).getSingleOrNull();
    if (match != null) {
      cache[code] = match.id;
      return match.id;
    }

    final incoming = bundle.currencies.where((c) => c.code == code).firstOrNull;
    final localBase = await (select(
      currencies,
    )..where((c) => c.isBase.equals(true))).getSingleOrNull();
    final sameBase =
        localBase != null &&
        bundle.currencies.any((c) => c.isBase && c.code == localBase.code);
    final id = await into(currencies).insert(
      CurrenciesCompanion.insert(
        code: code,
        symbol: incoming?.symbol ?? code,
        rate: Value(sameBase ? incoming?.rate : null),
        sortOrder: Value(await _nextCurrencySortOrder()),
      ),
    );
    cache[code] = id;
    return id;
  }

  /// The next free `sortOrder` for a currency created during import (appended).
  Future<int> _nextCurrencySortOrder() async {
    final maxOrder = currencies.sortOrder.max();
    final row = await (selectOnly(
      currencies,
    )..addColumns([maxOrder])).getSingle();
    return (row.read(maxOrder) ?? -1) + 1;
  }

  /// The next free `sortOrder` for a mode created during import (appended).
  Future<int> _nextModeSortOrder() async {
    final maxOrder = transportModes.sortOrder.max();
    final row = await (selectOnly(
      transportModes,
    )..addColumns([maxOrder])).getSingle();
    return (row.read(maxOrder) ?? -1) + 1;
  }

  /// Maps a bundle-local key to its freshly-inserted id, or null when the key is
  /// null. Assumes the referenced row was inserted earlier in the same import.
  /// Writes a bundle's attachments onto the entry, the run, or the trip they
  /// arrived with. [importedTripId] is the trip being written — the same one in
  /// every call, and what a cover flag points back at.
  ///
  /// The row and its payload, since the payload is why they were in the file at
  /// all. `byteSize` is measured here rather than read from the bundle: it is a
  /// fact about what was stored, and a number a sender could contradict is a
  /// number the app should not trust. A row whose Base64 will not decode is
  /// **skipped** rather than failing the import — the same trade the unreadable
  /// track makes, since one bad picture must not cost the recipient the trip.
  Future<void> _writeAttachments(
    List<BundleAttachment> incoming, {
    required int importedTripId,
    required void Function(TripRowKind kind, String? uid, int rowId) remember,
    int? itemId,
    int? groupId,
    int? tripId,
  }) async {
    if (incoming.isEmpty) return;
    if ([itemId, groupId, tripId].nonNulls.length != 1) return;
    for (final a in incoming) {
      final Uint8List bytes;
      final Uint8List? thumbnail;
      try {
        bytes = base64Decode(a.bytes);
        thumbnail = a.thumbnail == null ? null : base64Decode(a.thumbnail!);
      } on FormatException {
        continue;
      }
      if (bytes.isEmpty) continue;
      final id = await into(attachments).insert(
        AttachmentsCompanion.insert(
          itemId: Value(itemId),
          groupId: Value(groupId),
          tripId: Value(tripId),
          kind: a.kind,
          mimeType: a.mimeType,
          name: Value(a.name),
          byteSize: bytes.length,
          width: Value(a.width),
          height: Value(a.height),
          // A position and the kind of claim it is travel together, and one
          // without the other is not written: half a position is not a place.
          lat: Value(a.lon == null ? null : a.lat),
          lon: Value(a.lat == null ? null : a.lon),
          positionSource: Value(
            a.lat == null || a.lon == null ? null : a.positionSource,
          ),
          thumbnail: Value(thumbnail),
          sortOrder: Value(a.sortOrder),
        ),
      );
      await into(attachmentBlobs).insert(
        AttachmentBlobsCompanion.insert(attachmentId: Value(id), bytes: bytes),
      );
      remember(TripRowKind.attachment, a.uid, id);
      // The trip points at the row that has just been written, which is the
      // whole reason the cover travels as a flag rather than as an id.
      if (a.isCover) {
        await (update(trips)..where((t) => t.id.equals(importedTripId))).write(
          TripsCompanion(coverAttachmentId: Value(id)),
        );
      }
    }
  }

  int? _mapId(Map<int, int> ids, int? localId) =>
      localId == null ? null : ids[localId];

  /// All costs belonging to the trip, whichever way they are attached (to an
  /// item, a group, or the trip directly). Mirrors `CostDao.watchCostsForTrip`.
  Future<List<Cost>> _costsForTrip(int tripId) {
    final query =
        select(costs).join([
            leftOuterJoin(
              itineraryItems,
              itineraryItems.id.equalsExp(costs.itemId),
            ),
            leftOuterJoin(itemGroups, itemGroups.id.equalsExp(costs.groupId)),
          ])
          ..where(
            itineraryItems.tripId.equals(tripId) |
                itemGroups.tripId.equals(tripId) |
                costs.tripId.equals(tripId),
          )
          ..orderBy([OrderingTerm(expression: costs.createdAt)]);
    return query.map((row) => row.readTable(costs)).get();
  }

  /// Beneficiary person names for every cost in the trip, keyed by cost id —
  /// with [invitedOnly], only those the payer invited.
  Future<Map<int, List<String>>> _beneficiaryNamesByCost(
    int tripId, {
    bool invitedOnly = false,
  }) async {
    final query =
        select(costBeneficiaries).join([
            innerJoin(costs, costs.id.equalsExp(costBeneficiaries.costId)),
            innerJoin(people, people.id.equalsExp(costBeneficiaries.personId)),
            leftOuterJoin(
              itineraryItems,
              itineraryItems.id.equalsExp(costs.itemId),
            ),
            leftOuterJoin(itemGroups, itemGroups.id.equalsExp(costs.groupId)),
          ])
          ..where(
            (itineraryItems.tripId.equals(tripId) |
                    itemGroups.tripId.equals(tripId) |
                    costs.tripId.equals(tripId)) &
                (invitedOnly
                    ? costBeneficiaries.invited
                    : const Constant(true)),
          )
          ..orderBy([OrderingTerm(expression: people.name)]);
    final rows = await query.get();
    final byCost = <int, List<String>>{};
    for (final row in rows) {
      final costId = row.readTable(costBeneficiaries).costId;
      byCost.putIfAbsent(costId, () => []).add(row.readTable(people).name);
    }
    return byCost;
  }

  /// Names of the trip's participants, alphabetical.
  Future<List<String>> _tagNames(int tripId) async {
    final query =
        select(
            tags,
          ).join([innerJoin(tripTags, tripTags.tagId.equalsExp(tags.id))])
          ..where(tripTags.tripId.equals(tripId))
          ..orderBy([OrderingTerm(expression: tags.name)]);
    final rows = await query.get();
    return [for (final row in rows) row.readTable(tags).name];
  }

  Future<List<String>> _participantNames(int tripId) {
    final query =
        select(people).join([
            innerJoin(
              tripParticipants,
              tripParticipants.personId.equalsExp(people.id),
            ),
          ])
          ..where(tripParticipants.tripId.equals(tripId))
          ..orderBy([OrderingTerm(expression: people.name)]);
    return query.map((row) => row.readTable(people).name).get();
  }

  /// Icon id for each of [labels] that names a reason with a non-null icon, so
  /// shared reasons keep their icon on import.
  Future<Map<String, int>> _reasonIconsFor(Set<String> labels) async {
    if (labels.isEmpty) return const {};
    final rows =
        await (select(costReasons)..where(
              (r) => r.label.isIn(labels.toList()) & r.iconId.isNotNull(),
            ))
            .get();
    return {for (final r in rows) r.label: r.iconId!};
  }
}
