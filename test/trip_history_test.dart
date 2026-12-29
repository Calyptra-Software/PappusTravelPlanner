import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/features/sharing/merge/trip_entries.dart';
import 'package:travelplanner/features/sharing/merge/trip_history.dart';
import 'package:travelplanner/features/sharing/merge/trip_merge.dart';
import 'package:travelplanner/features/sharing/trip_bundle.dart';

import 'currency_fixture.dart';

/// Sharing a trip gives it an identity and a history, and importing the file
/// takes both over (`docs/design/merging.md`).
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase a, b;
  setUp(() {
    a = AppDatabase.forTesting(NativeDatabase.memory());
    b = AppDatabase.forTesting(NativeDatabase.memory());
  });
  tearDown(() async {
    await a.close();
    await b.close();
  });

  Future<TripBundle> share(AppDatabase db, int tripId) async =>
      TripBundle.decode((await db.sharingDao.shareTrip(tripId))!.encode());

  MergeDoc docOf(TripBundle bundle) => TripHistory.of(bundle)!.doc;

  Iterable<MergeEntry> ofType(MergeDoc doc, String type) =>
      doc.liveEntries(tripMergeSchema).values.where((e) => e.type == type);

  test('an imported trip has the history of the one that was sent', () async {
    final file = await share(a, await _createTrip(a));
    final copy = await share(b, await b.sharingDao.importTrip(file));
    // Nothing changed, so the recipient has no edit to their name.
    expect(docOf(copy).seen, docOf(file).seen);
    expect(TripHistory.of(copy)!.uid, TripHistory.of(file)!.uid);
    expect(docOf(copy).records.keys.toSet(), docOf(file).records.keys.toSet());
    for (final type in tripMergeSchema.keys) {
      expect(ofType(docOf(copy), type), isNotEmpty, reason: type);
    }
  });

  test('two edited copies merge', () async {
    final tripA = await _createTrip(a);
    final tripB = await b.sharingDao.importTrip(await share(a, tripA));
    await (a.update(a.itineraryItems)
          ..where((i) => i.title.equals('Colosseum')))
        .write(const ItineraryItemsCompanion(notes: Value('Bring water')));
    await (b.update(b.itineraryItems)
          ..where((i) => i.title.equals('Colosseum')))
        .write(const ItineraryItemsCompanion(startMinutes: Value(660)));
    await (b.delete(
      b.checklistItems,
    )..where((i) => i.label.equals('Passport'))).go();
    await b.tripDao.addParticipant(tripB, 'Carol');

    final ours = docOf(await share(a, tripA));
    final result = mergeDocs(
      ours,
      docOf(await share(b, tripB)),
      schema: tripMergeSchema,
    );
    expect(result.conflicts, isEmpty);
    expect(result.restorations, isEmpty);
    final item = ofType(
      result.doc,
      'item',
    ).singleWhere((e) => e.fields['title'] == 'Colosseum');
    expect(item.fields['notes'], 'Bring water');
    expect((item.fields['planned']! as Map)['start'], 660);
    expect(ofType(result.doc, 'checklistItem'), isEmpty);
    expect(
      ofType(result.doc, 'participant').map((e) => e.fields['name']),
      unorderedEquals(['Alice', 'Bob', 'Carol']),
    );
  });

  test('sharing again changes nothing unless the trip did', () async {
    final tripId = await _createTrip(a);
    final first = await share(a, tripId);
    expect((await share(a, tripId)).history, first.history);
  });

  test('something new and something deleted are recognized', () async {
    final tripId = await _createTrip(a);
    final before = docOf(await share(a, tripId));
    await (a.delete(a.costs)..where((c) => c.reason.equals('Tickets'))).go();
    await a.tripDao.addParticipant(tripId, 'Carol');
    final after = docOf(await share(a, tripId));
    expect(ofType(before, 'cost').length - ofType(after, 'cost').length, 1);
    expect(after.records.keys, containsAll(before.records.keys));
  });

  test('nothing deleted can still be read in the file', () async {
    final tripId = await _createTrip(a);
    await share(a, tripId);
    await (a.delete(
      a.itineraryItems,
    )..where((i) => i.title.equals('Colosseum'))).go();
    await a.delete(a.tripParticipants).go();
    await a.delete(a.costs).go();
    final text = utf8.decode((await share(a, tripId)).encode());
    expect(text, isNot(contains('Colosseum')));
    expect(text, isNot(contains('Alice')));
    expect(text, isNot(contains('Tickets')));
  });

  test('an older app reads the file as it always did', () async {
    final tripId = await _createTrip(a);
    final plain = (await a.sharingDao.exportTrip(tripId))!;
    final shared = await share(a, tripId);
    expect(shared.formatVersion, plain.formatVersion);
    expect(
      _without(shared.toJson(), {'uid', 'history'}),
      jsonDecode(jsonEncode(plain.toJson())),
    );
  });

  test('exports other than sharing leave no trace', () async {
    final tripId = await _createTrip(a);
    final plain = utf8.decode(
      (await a.sharingDao.exportTrip(tripId))!.encode(),
    );
    expect(plain, isNot(contains('"uid"')));
    expect(await a.select(a.tripHistories).get(), isEmpty);
  });

  test('a trip that is already here is imported as its own copy', () async {
    final file = await share(a, await _createTrip(a));
    await b.sharingDao.importTrip(file);
    final second = await b.sharingDao.importTrip(file);
    expect(await b.select(b.tripHistories).get(), hasLength(1));
    expect(
      TripHistory.of(await share(b, second))!.uid,
      isNot(TripHistory.of(file)!.uid),
    );
  });

  test('a duplicate of a shared trip has an identity of its own', () async {
    final tripId = await _createTrip(a);
    final original = TripHistory.of(await share(a, tripId))!;
    final copy = await a.tripPlanDao.duplicateTrip(
      tripId,
      title: 'Rome again',
      startDate: DateTime(2026, 6, 1),
    );
    final duplicate = TripHistory.of(await share(a, copy))!;
    expect(duplicate.uid, isNot(original.uid));
    expect(
      duplicate.doc.records.keys.toSet().intersection(
        original.doc.records.keys.toSet(),
      ),
      {kTripEntryId},
    );
  });

  test('deleting the trip deletes its history', () async {
    final tripId = await _createTrip(a);
    await share(a, tripId);
    await a.tripDao.deleteTrip(tripId);
    expect(await a.select(a.tripHistories).get(), isEmpty);
  });

  test('a photo that could not be read is not taken for deleted', () async {
    final file = await share(a, await _createTrip(a));
    final json = file.toJson();
    (json['attachments'] as List).cast<Map<String, dynamic>>().single['bytes'] =
        '%';
    final tripId = await b.sharingDao.importTrip(TripBundle.fromJson(json));
    expect(await b.select(b.attachments).get(), isEmpty);
    final merged = mergeDocs(
      docOf(file),
      docOf(await share(b, tripId)),
      schema: tripMergeSchema,
    );
    expect(ofType(merged.doc, 'attachment'), hasLength(1));
  });

  group('a history that makes no sense costs only itself:', () {
    final damages = <String, void Function(Map<String, dynamic>)>{
      'not a history at all': (h) => h.clear(),
      'an entry it does not know': (h) => (h['records'] as Map).remove(
        (h['records'] as Map).keys.firstWhere((k) => k != kTripEntryId),
      ),
      'a device out of range': (h) => (h['seen'] as List).add([99, 1]),
      'edits it has not seen': (h) => h['seen'] = <dynamic>[],
      'the wrong types': (h) => h['records'] = 'nope',
      'a deletion of what is there': (h) {
        final record = (h['records'] as Map)[kTripEntryId] as Map;
        record['removed'] = record['touched'];
      },
      'a newer version': (h) => h['version'] = TripHistory.formatVersion + 1,
    };
    for (final MapEntry(key: name, value: damage) in damages.entries) {
      test(name, () async {
        final file = await share(a, await _createTrip(a));
        final json = jsonDecode(utf8.decode(file.encode()));
        damage((json as Map<String, dynamic>)['history']);
        await b.sharingDao.importTrip(TripBundle.fromJson(json));
        expect(await b.select(b.itineraryItems).get(), hasLength(4));
        expect(await b.select(b.tripHistories).get(), isEmpty);
      });
    }
  });

  test('a day is the same day after a change of time zone', () {
    expect(civilDay(DateTime(2027, 2, 20)), '2027-02-20');
    // Berlin's midnight as a phone in Lima and one in Tokyo read it.
    expect(civilDay(DateTime(2027, 2, 19, 18)), '2027-02-20');
    expect(civilDay(DateTime(2027, 2, 20, 8)), '2027-02-20');
  });

  // A column nobody decided about would be lost in a merge without a word.
  test('every column of a trip is merged or left out on purpose', () {
    const structure = {'id', 'trip_id', 'created_at'};
    final merged = <TableInfo, Set<String>>{
      a.trips: {
        'title', 'destination', 'start_date', 'end_date', 'notes', //
        'color_value', 'cover_attachment_id', 'cover_hidden',
      },
      a.itemGroups: {'label'},
      a.alternativeSets: {'date', 'sort_order', 'label', 'group_id'},
      a.alternatives: {'set_id', 'label', 'sort_order', 'chosen'},
      a.itineraryItems: {
        'group_id', 'alternative_id', 'date', 'sort_order', 'kind', 'title', //
        'start_minutes', 'end_minutes', 'actual_start_minutes',
        'actual_end_minutes', 'end_day_offset', 'notes', 'color_value',
        'chord_display', 'location', 'lat', 'lon', 'mode', 'from_location',
        'to_location', 'from_lat', 'from_lon', 'to_lat', 'to_lon',
        'from_place_id', 'to_place_id', 'stopovers', 'run_stops', 'route_plan',
      },
      a.costs: {
        'item_id', 'group_id', 'amount_minor', 'currency', 'reason', //
        'paid_by', 'paid', 'is_transfer', 'is_reimbursement',
      },
      a.costBeneficiaries: {'cost_id', 'person_id', 'invited'},
      a.tripParticipants: {'person_id'},
      a.checklists: {'title', 'sort_order'},
      a.checklistItems: {'checklist_id', 'label', 'done', 'sort_order'},
      a.tracks: {
        'item_id', 'source', 'name', 'points', 'elevations', 'display', //
        'sort_order',
      },
      a.attachments: {
        'item_id', 'group_id', 'kind', 'mime_type', 'name', 'width', //
        'height', 'lat', 'lon', 'position_source', 'sort_order',
      },
    };
    final leftOut = <TableInfo, Set<String>>{
      // The kind never changes, the routine is one of the owner's.
      a.trips: {'kind', 'from_routine_id', 'photos_collapsed'},
      a.itemGroups: {'collapsed'},
      a.checklists: {'collapsed'},
      // Never exported.
      a.itineraryItems: {'source_trip_id'},
      // Follow from the file.
      a.attachments: {'byte_size', 'thumbnail'},
    };
    for (final MapEntry(key: table, value: columns) in merged.entries) {
      expect(
        {...columns, ...?leftOut[table]},
        {for (final c in table.$columns) c.name}.difference(structure),
        reason: table.actualTableName,
      );
    }
  });

  group('on disk', () {
    late Directory dir;
    late File file;
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('tp_history');
      file = File(p.join(dir.path, 'db.sqlite'));
    });
    tearDown(() => dir.deleteSync(recursive: true));

    test('a restored backup does not edit under a used name', () async {
      var db = AppDatabase.forTesting(NativeDatabase(file));
      final tripId = await _createTrip(db);
      await share(db, tripId);
      await db.close();
      final backup = file.readAsBytesSync();

      Future<TripBundle> retitle(String title) async {
        db = AppDatabase.forTesting(NativeDatabase(file));
        await db.update(db.trips).write(TripsCompanion(title: Value(title)));
        final shared = await share(db, tripId);
        await db.close();
        return shared;
      }

      final sent = await retitle('Sent, then lost');
      file.writeAsBytesSync(backup);
      final result = mergeDocs(
        docOf(await retitle('After the restore')),
        docOf(sent),
        schema: tripMergeSchema,
      );
      expect(result.conflicts.single.remote, 'Sent, then lost');
    });

    test('v47 -> v48 keeps the trips and can share them', () async {
      var db = AppDatabase.forTesting(NativeDatabase(file));
      final tripId = await _createTrip(db);
      final before = (await db.sharingDao.exportTrip(tripId))!.encode();
      await db.close();
      sqlite3.open(file.path)
        ..execute('DROP TABLE trip_histories')
        ..execute('PRAGMA user_version = 47')
        ..close();

      db = AppDatabase.forTesting(NativeDatabase(file));
      addTearDown(db.close);
      expect((await db.sharingDao.exportTrip(tripId))!.encode(), before);
      expect(TripHistory.of(await share(db, tripId)), isNotNull);
    });
  });
}

Object? _without(Object? json, Set<String> keys) => switch (json) {
  final Map<String, dynamic> map => {
    for (final e in map.entries)
      if (!keys.contains(e.key)) e.key: _without(e.value, keys),
  },
  final List<dynamic> list => [for (final e in list) _without(e, keys)],
  _ => json,
};

/// A trip holding at least one of everything that is merged.
Future<int> _createTrip(AppDatabase db) async {
  final day = DateTime(2026, 5, 1);
  final tripId = await db.tripDao.createTrip(
    TripsCompanion.insert(
      title: 'Rome',
      destination: const Value('Italy'),
      startDate: Value(day),
      endDate: Value(DateTime(2026, 5, 7)),
    ),
  );
  Future<int> item(
    String title, {
    ItemKind kind = ItemKind.place,
    int? option,
  }) => db
      .into(db.itineraryItems)
      .insert(
        ItineraryItemsCompanion.insert(
          tripId: tripId,
          date: day,
          kind: kind,
          title: Value(title),
          alternativeId: Value(option),
          lat: const Value(41.89),
          lon: const Value(12.0),
          startMinutes: const Value(600),
        ),
      );
  final place = await item('Colosseum');
  final leg = await item('Train', kind: ItemKind.transport);
  final groupId = await db.groupDao.groupItems(place, leg);

  final set = await db
      .into(db.alternativeSets)
      .insert(AlternativeSetsCompanion.insert(tripId: tripId, date: day));
  for (final (i, label) in ['Museum', 'Beach'].indexed) {
    final option = await db
        .into(db.alternatives)
        .insert(
          AlternativesCompanion.insert(
            setId: set,
            label: Value(label),
            sortOrder: Value(i),
            chosen: Value(i == 1),
          ),
        );
    await item(label, option: option);
  }

  await db
      .into(db.tracks)
      .insert(
        TracksCompanion.insert(
          itemId: leg,
          points: '_p~iF~ps|U_ulLnnqC',
          source: const Value(TrackSource.recorded),
        ),
      );
  final photo = await db
      .into(db.attachments)
      .insert(
        AttachmentsCompanion.insert(
          tripId: Value(tripId),
          kind: AttachmentKind.photo,
          mimeType: 'image/jpeg',
          byteSize: 3,
        ),
      );
  await db
      .into(db.attachmentBlobs)
      .insert(
        AttachmentBlobsCompanion.insert(
          attachmentId: Value(photo),
          bytes: Uint8List.fromList([1, 2, 3]),
        ),
      );
  await (db.update(db.trips)..where((t) => t.id.equals(tripId))).write(
    TripsCompanion(coverAttachmentId: Value(photo)),
  );

  await db.tripDao.addParticipant(tripId, 'Bob');
  await db.tripDao.addParticipant(tripId, 'Alice');
  final cost = await db.costDao.addCost(
    CostsCompanion.insert(
      itemId: Value(place),
      amountMinor: 1600,
      currency: eurId,
      reason: 'Tickets',
      paidBy: const Value('Alice'),
    ),
  );
  await db.costDao.setBeneficiaries(cost, ['Bob', 'Alice']);
  await db.costDao.addCost(
    CostsCompanion.insert(
      groupId: Value(groupId),
      amountMinor: 8000,
      currency: usdId,
      reason: 'Train',
    ),
  );
  final checklist = await db.checklistDao.addChecklist(
    ChecklistsCompanion.insert(tripId: tripId, title: const Value('Packing')),
  );
  await db.checklistDao.addItem(
    ChecklistItemsCompanion.insert(checklistId: checklist, label: 'Passport'),
  );
  return tripId;
}
