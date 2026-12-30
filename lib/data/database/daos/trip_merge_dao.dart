import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../features/sharing/merge/trip_entries.dart';
import '../../../features/sharing/merge/trip_history.dart';
import '../../../features/sharing/merge/trip_merge.dart';
import '../../../features/sharing/merge/trip_tidy.dart';
import '../../../features/sharing/trip_bundle.dart';
import '../app_database.dart';
import '../tables.dart';
import 'sharing_dao.dart';

part 'trip_merge_dao.g.dart';

/// What merging a shared file into the trip it is a copy of would mean:
/// [conflicts] is how many details both sides changed without knowing of each
/// other's change.
typedef TripMergeOffer = ({int tripId, String title, int conflicts});

/// Merges a shared trip into the copy of it in this database
/// (`docs/design/merging.md`).
@DriftAccessor(
  tables: [
    Trips,
    Tracks,
    ItemGroups,
    AlternativeSets,
    Alternatives,
    ItineraryItems,
    Costs,
    CostBeneficiaries,
    TripParticipants,
    Checklists,
    ChecklistItems,
    Attachments,
    AttachmentBlobs,
  ],
)
class TripMergeDao extends DatabaseAccessor<AppDatabase>
    with _$TripMergeDaoMixin {
  TripMergeDao(super.db);

  SharingDao get _sharing => attachedDatabase.sharingDao;

  /// The trip here that [bundle] is a copy of, or null when there is none to
  /// merge it with. Changes nothing.
  Future<TripMergeOffer?> offerFor(TripBundle bundle) {
    _sharing.checkVersion(bundle);
    return transaction(() async {
      final read = await _sharing.readHistory(bundle);
      final tripId = read?.tripId;
      if (read == null || tripId == null) return null;
      final local = (await _sharing.currentCopy(tripId, files: false))!;
      final result = mergeDocs(
        local.history.doc,
        read.history.doc,
        schema: tripMergeSchema,
      );
      return (
        tripId: tripId,
        title: local.bundle.trip.title,
        conflicts: result.conflicts.length,
      );
    });
  }

  /// Merges [bundle] into the trip here that it is a copy of, with [prefer]'s
  /// value wherever both changed the same detail. Returns whether that changed
  /// anything here.
  ///
  /// Rows are changed in place, so that what is not part of a shared trip (its
  /// tags, what is folded away) stays as it is.
  Future<({int tripId, bool changed})> mergeTrip(
    TripBundle bundle, {
    required MergeSide prefer,
  }) {
    _sharing.checkVersion(bundle);
    return transaction(() async {
      final read = await _sharing.readHistory(bundle);
      final tripId = read?.tripId;
      if (read == null || tripId == null) {
        throw StateError('This trip is not here to be merged with.');
      }
      final local = (await _sharing.currentCopy(tripId, files: false))!;
      final result = mergeDocs(
        local.history.doc,
        read.history.doc,
        schema: tripMergeSchema,
      );
      var doc = result.resolve({
        for (final conflict in result.conflicts) conflict: prefer,
      }, replica: attachedDatabase.replicaId);

      // As on import, a file that cannot be read is unknown here rather than
      // deleted.
      final files = _newFiles(doc, local, bundle);
      doc = doc.forget({
        for (final MapEntry(key: id, value: file) in files.entries)
          if (file == null) id,
      });

      final merged = tidyTrip(doc.liveEntries(tripMergeSchema));
      final rowIds = await _TripWriter(
        this,
        tripId: tripId,
        before: local.entries,
        after: merged,
        rowIds: {
          for (final MapEntry(key: row, value: uid) in local.rowUids.entries)
            uid: int.parse(row.substring(row.indexOf(':') + 1)),
        },
        incoming: bundle,
        files: files,
      ).write();
      await _sharing.writeHistory(
        tripId,
        TripHistory(
          uid: read.history.uid,
          doc: doc.stamp(
            merged,
            replica: attachedDatabase.replicaId,
            schema: tripMergeSchema,
          ),
        ),
        {
          for (final MapEntry(key: uid, value: rowId) in rowIds.entries)
            TripRowKind.values.byName(merged[uid]!.type).key(rowId): uid,
        },
      );
      return (tripId: tripId, changed: !_sameEntries(local.entries, merged));
    });
  }

  /// The attachments [doc] has and [local] has not, by id. Null for one whose
  /// file cannot be read.
  Map<String, _File?> _newFiles(
    MergeDoc doc,
    TripCopy local,
    TripBundle bundle,
  ) {
    final incoming = {
      for (final a in [
        ...bundle.attachments,
        for (final g in bundle.groups) ...g.attachments,
        for (final i in bundle.items) ...i.attachments,
      ])
        a.uid: a,
    };
    return {
      for (final MapEntry(key: id, value: record) in doc.records.entries)
        if (record.live &&
            record.type == TripRowKind.attachment.type &&
            !local.entries.containsKey(id))
          id: _read(incoming[id]),
    };
  }

  static _File? _read(BundleAttachment? attachment) {
    if (attachment == null) return null;
    try {
      final bytes = base64Decode(attachment.bytes);
      if (bytes.isEmpty) return null;
      final thumbnail = attachment.thumbnail;
      return (
        bytes: bytes,
        thumbnail: thumbnail == null ? null : base64Decode(thumbnail),
      );
    } on FormatException {
      return null;
    }
  }

  static bool _sameEntries(
    Map<String, MergeEntry> a,
    Map<String, MergeEntry> b,
  ) =>
      a.length == b.length &&
      a.entries.every((e) => jsonEquals(e.value.fields, b[e.key]?.fields));
}

typedef _File = ({Uint8List bytes, Uint8List? thumbnail});
typedef _Fields = Map<String, dynamic>;

/// Brings the rows of one trip from the plan [before] to the plan [after].
class _TripWriter {
  _TripWriter(
    this.dao, {
    required this.tripId,
    required this.before,
    required this.after,
    required this.rowIds,
    required this.incoming,
    required this.files,
  });

  final TripMergeDao dao;
  final int tripId;
  final Map<String, MergeEntry> before;
  final Map<String, MergeEntry> after;

  /// The row each record is stored in, by its id across devices.
  final Map<String, int> rowIds;

  /// Where new rows take from what the plans do not hold: when they were
  /// created, and the points of a line.
  final TripBundle incoming;
  final Map<String, _File?> files;

  final Map<String, int> _modes = {};
  final Map<String, int> _currencies = {};

  /// Returns the row of every record in [after].
  ///
  /// Owners come before what hangs on them, and deletions last: they cascade,
  /// and by then everything that stays has been moved off what goes.
  Future<Map<String, int>> write() async {
    await _each(TripRowKind.group, dao.itemGroups, _group);
    await _each(TripRowKind.decision, dao.alternativeSets, _decision);
    await _options();
    await _each(TripRowKind.item, dao.itineraryItems, _item);
    await _tracks();
    await _attachments();
    await _costs();
    await _checklists();
    await _participants();
    await _trip();
    await _delete();
    return rowIds;
  }

  Iterable<MapEntry<String, MergeEntry>> _all(TripRowKind kind) =>
      after.entries.where((e) => e.value.type == kind.type);

  bool _changed(String uid) =>
      !jsonEquals(before[uid]?.fields, after[uid]?.fields);

  bool _changedIn(String uid, String field) =>
      !jsonEquals(before[uid]?.fields[field], after[uid]!.fields[field]);

  int? _row(Object? uid) => uid == null ? null : rowIds[uid]!;

  /// Writes the rows of one kind that differ, as [rowFor] describes them.
  Future<void> _each<T extends Table, D>(
    TripRowKind kind,
    TableInfo<T, D> table,
    Future<Insertable<D>> Function(String uid, _Fields fields) rowFor,
  ) async {
    for (final MapEntry(key: uid, value: entry) in _all(kind)) {
      if (_changed(uid)) {
        await _put(table, uid, await rowFor(uid, entry.fields));
      }
    }
  }

  Future<void> _put<T extends Table, D>(
    TableInfo<T, D> table,
    String uid,
    Insertable<D> row,
  ) async {
    final rowId = rowIds[uid];
    if (rowId == null) {
      rowIds[uid] = await dao.into(table).insert(row);
    } else {
      await (dao.update(
        table,
      )..where((_) => CustomExpression<bool>('id = $rowId'))).write(row);
    }
  }

  Future<ItemGroupsCompanion> _group(String uid, _Fields f) async =>
      ItemGroupsCompanion(tripId: Value(tripId), label: Value(f['label']));

  Future<AlternativeSetsCompanion> _decision(String uid, _Fields f) async =>
      AlternativeSetsCompanion(
        tripId: Value(tripId),
        date: Value(DateTime.parse(f['place']['day'])),
        groupId: Value(_row(f['place']['group'])),
        sortOrder: Value(f['order']),
        label: Value(f['label']),
      );

  /// Which option is chosen is said by the decision, so a change there is one
  /// to its options.
  Future<void> _options() async {
    for (final MapEntry(key: uid, value: entry) in _all(TripRowKind.option)) {
      final f = entry.fields;
      final decision = f['decision']! as String;
      if (!_changed(uid) && !_changedIn(decision, 'chosen')) continue;
      await _put(
        dao.alternatives,
        uid,
        AlternativesCompanion(
          setId: Value(_row(decision)!),
          label: Value(f['label'] as String?),
          sortOrder: Value(f['order']! as int),
          chosen: Value(after[decision]!.fields['chosen'] == uid),
        ),
      );
    }
  }

  Future<ItineraryItemsCompanion> _item(String uid, _Fields f) async {
    final {
      'place': _Fields place,
      'planned': _Fields planned,
      'actual': _Fields actual,
      'location': _Fields location,
      'route': _Fields route,
    } = f;
    final {'from': _Fields from, 'to': _Fields to} = route;
    final zones = planned['zones'] as List?;
    return ItineraryItemsCompanion(
      tripId: Value(tripId),
      date: Value(DateTime.parse(place['day'])),
      groupId: Value(_row(place['group'])),
      alternativeId: Value(_row(place['option'])),
      sortOrder: Value(f['order']),
      kind: Value(ItemKind.values.byName(f['kind'])),
      title: Value(f['title']),
      startMinutes: Value(planned['start']),
      endMinutes: Value(planned['end']),
      endDayOffset: Value(planned['endDay']),
      fromTimeZone: Value(zones?[0]),
      toTimeZone: Value(zones?[1]),
      actualStartMinutes: Value(actual['start']),
      actualEndMinutes: Value(actual['end']),
      notes: Value(f['notes']),
      colorValue: Value(f['color']),
      chordDisplay: Value(TrackDisplay.values.byName(f['chord'])),
      location: Value(location['name']),
      lat: Value(_double(location['lat'])),
      lon: Value(_double(location['lon'])),
      mode: Value(await dao._sharing.ensureMode(f['mode'], incoming, _modes)),
      fromLocation: Value(from['name']),
      fromLat: Value(_double(from['lat'])),
      fromLon: Value(_double(from['lon'])),
      fromPlaceId: Value(from['id']),
      toLocation: Value(to['name']),
      toLat: Value(_double(to['lat'])),
      toLon: Value(_double(to['lon'])),
      toPlaceId: Value(to['id']),
      stopovers: Value(route['stopovers']),
      runStops: Value(route['runStops']),
      routePlan: Value(route['plan']),
      sourceTripId: _isSameRun(uid) ? const Value.absent() : const Value(null),
    );
  }

  /// Whether an entry is still the ride its `sourceTripId` names. That is not
  /// part of a shared trip, and a refresh would read the old ride's times onto
  /// a leg that the other side moved or replaced.
  bool _isSameRun(String uid) {
    Object? run(MergeEntry? entry) {
      final f = entry?.fields as _Fields?;
      if (f == null) return null;
      return [
        f['place']['day'],
        f['planned'],
        f['mode'],
        f['route']['from'],
        f['route']['to'],
      ];
    }

    return jsonEquals(run(before[uid]), run(after[uid]));
  }

  Future<void> _tracks() async {
    final sent = {
      for (final i in incoming.items)
        for (final t in i.tracks) t.uid: t,
    };
    await _each(TripRowKind.track, dao.tracks, (uid, f) async {
      final line = f['line'] as _Fields;
      final track = sent[uid];
      final isNew = _changedIn(uid, 'line');
      if (isNew && (track == null || lineHash(track) != line['hash'])) {
        throw const FormatException('A line is missing from the file.');
      }
      return TracksCompanion(
        itemId: Value(_row(f['item'])!),
        source: Value(TrackSource.values.byName(line['source'])),
        name: Value(f['name']),
        display: Value(TrackDisplay.values.byName(f['display'])),
        sortOrder: Value(f['order']),
        points: isNew ? Value(track!.points) : const Value.absent(),
        elevations: isNew ? Value(track!.elevations) : const Value.absent(),
      );
    });
  }

  Future<void> _attachments() async {
    await _each(TripRowKind.attachment, dao.attachments, (uid, f) async {
      final file = f['file'] as _Fields;
      final position = f['position'] as _Fields?;
      final added = files[uid];
      final (itemId, groupId) = _target(f);
      return AttachmentsCompanion(
        itemId: Value(itemId),
        groupId: Value(groupId),
        tripId: Value(itemId == null && groupId == null ? tripId : null),
        kind: Value(AttachmentKind.values.byName(file['kind'])),
        mimeType: Value(file['mimeType']),
        width: Value(file['width']),
        height: Value(file['height']),
        name: Value(f['name']),
        lat: Value(_double(position?['lat'])),
        lon: Value(_double(position?['lon'])),
        positionSource: Value(switch (position?['source']) {
          final String source => AttachmentPositionSource.values.byName(source),
          _ => null,
        }),
        sortOrder: Value(f['order']),
        byteSize: added == null
            ? const Value.absent()
            : Value(added.bytes.length),
        thumbnail: added == null
            ? const Value.absent()
            : Value(added.thumbnail),
      );
    });
    for (final MapEntry(key: uid, value: file) in files.entries) {
      if (file == null) continue;
      await dao
          .into(dao.attachmentBlobs)
          .insert(
            AttachmentBlobsCompanion.insert(
              attachmentId: Value(_row(uid)!),
              bytes: file.bytes,
            ),
          );
    }
  }

  Future<void> _costs() async {
    final created = {for (final c in incoming.costs) c.uid: c.createdAt};
    final changed = [
      for (final MapEntry(key: uid) in _all(TripRowKind.cost))
        if (_changed(uid)) uid,
    ];
    await dao._sharing.ensureReasons({
      for (final uid in changed)
        if (_changedIn(uid, 'reason')) after[uid]!.fields['reason']! as String,
    }, incoming);
    await _each(TripRowKind.cost, dao.costs, (uid, f) async {
      final {'amount': _Fields amount, 'split': _Fields split} = f;
      final (itemId, groupId) = _target(f);
      return CostsCompanion(
        itemId: Value(itemId),
        groupId: Value(groupId),
        tripId: Value(itemId == null && groupId == null ? tripId : null),
        amountMinor: Value(amount['minor']),
        currency: Value(
          await dao._sharing.ensureCurrency(
            amount['currency'],
            incoming,
            _currencies,
          ),
        ),
        reason: Value(f['reason']),
        paid: Value(f['paid']),
        paidBy: Value(split['payer']),
        isTransfer: Value(split['transfer']),
        isReimbursement: Value(split['transfer'] && split['reimbursement']),
        createdAt: _created(uid, created),
      );
    });
    for (final uid in changed) {
      if (!_changedIn(uid, 'split')) continue;
      final split = after[uid]!.fields['split']! as _Fields;
      final costId = _row(uid)!;
      final payer = split['payer'] as String?;
      if (payer != null) await dao._sharing.ensurePerson(payer);
      await (dao.delete(
        dao.costBeneficiaries,
      )..where((b) => b.costId.equals(costId))).go();
      await dao._sharing.writeBeneficiaries(
        costId,
        among: (split['among'] as List).cast(),
        invited: (split['invited'] as List).cast(),
        payer: payer,
        isTransfer: split['transfer'],
      );
    }
  }

  Future<void> _checklists() async {
    final created = {
      for (final c in incoming.checklists) ...{
        c.uid: c.createdAt,
        for (final i in c.items) i.uid: i.createdAt,
      },
    };
    await _each(
      TripRowKind.checklist,
      dao.checklists,
      (uid, f) async => ChecklistsCompanion(
        tripId: Value(tripId),
        title: Value(f['title']),
        sortOrder: Value(f['order']),
        createdAt: _created(uid, created),
      ),
    );
    await _each(
      TripRowKind.checklistItem,
      dao.checklistItems,
      (uid, f) async => ChecklistItemsCompanion(
        checklistId: Value(_row(f['checklist'])!),
        label: Value(f['label']),
        done: Value(f['done']),
        sortOrder: Value(f['order']),
        createdAt: _created(uid, created),
      ),
    );
  }

  Future<void> _participants() async {
    Map<String, String> names(Map<String, MergeEntry> entries) => {
      for (final MapEntry(key: id, value: entry) in entries.entries)
        if (entry.type == 'participant') id: entry.fields['name']! as String,
    };
    final (old, now) = (names(before), names(after));
    for (final MapEntry(key: id, value: name) in now.entries) {
      if (old.containsKey(id)) continue;
      await dao
          .into(dao.tripParticipants)
          .insert(
            TripParticipantsCompanion.insert(
              tripId: tripId,
              personId: await dao._sharing.ensurePerson(name),
            ),
            mode: InsertMode.insertOrIgnore,
          );
    }
    for (final MapEntry(key: id, value: name) in old.entries) {
      if (now.containsKey(id)) continue;
      await dao.attachedDatabase.tripDao.removeParticipant(
        tripId,
        await dao._sharing.ensurePerson(name),
      );
    }
  }

  Future<void> _trip() async {
    if (!_changed(kTripEntryId)) return;
    final _Fields f = after[kTripEntryId]!.fields;
    final {'dates': _Fields dates, 'cover': _Fields cover} = f;
    DateTime? day(Object? value) =>
        value == null ? null : DateTime.parse(value as String);
    await (dao.update(dao.trips)..where((t) => t.id.equals(tripId))).write(
      TripsCompanion(
        title: Value(f['title']),
        destination: Value(f['destination']),
        startDate: Value(day(dates['start'])),
        endDate: Value(day(dates['end'])),
        notes: Value(f['notes']),
        colorValue: Value(f['color']),
        coverAttachmentId: Value(_row(cover['photo'])),
        coverHidden: Value(cover['hidden']),
      ),
    );
  }

  Future<void> _delete() async {
    final gone = {
      for (final MapEntry(key: uid, value: entry) in before.entries)
        if (!after.containsKey(uid) && rowIds.containsKey(uid)) uid: entry.type,
    };
    for (final kind in TripRowKind.values) {
      final table = switch (kind) {
        TripRowKind.group => dao.itemGroups,
        TripRowKind.decision => dao.alternativeSets,
        TripRowKind.option => dao.alternatives,
        TripRowKind.item => dao.itineraryItems,
        TripRowKind.track => dao.tracks,
        TripRowKind.attachment => dao.attachments,
        TripRowKind.cost => dao.costs,
        TripRowKind.checklist => dao.checklists,
        TripRowKind.checklistItem => dao.checklistItems,
      };
      for (final MapEntry(key: uid, value: type) in gone.entries) {
        if (type != kind.type) continue;
        final rowId = rowIds.remove(uid);
        await (dao.delete(
          table as TableInfo,
        )..where((_) => CustomExpression<bool>('id = $rowId'))).go();
      }
    }
  }

  (int?, int?) _target(_Fields f) =>
      (_row(f['on']['item']), _row(f['on']['group']));

  /// When a new row was created, which an existing one knows better.
  Value<DateTime> _created(String uid, Map<String?, DateTime> created) =>
      rowIds.containsKey(uid) ? const Value.absent() : Value(created[uid]!);

  static double? _double(Object? value) => (value as num?)?.toDouble();
}
