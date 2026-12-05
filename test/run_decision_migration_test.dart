import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/tables.dart';

/// Verifies the v45 -> v46 migration that added `alternative_sets.group_id`.
/// Every decision before it sat on its day, so each must come through outside
/// any run, its slot and options untouched.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;
  late String path;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('tp_run_decision');
    path = p.join(tempDir.path, 'v45.sqlite');
  });

  tearDown(() {
    if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
  });

  final day = DateTime(2026, 2, 10);

  /// Builds a v45 database at [path] holding a run of three legs and a
  /// decision on the day: the current schema less the column, written through
  /// the app. The table is rebuilt without it, since SQLite drops no column
  /// that is part of a foreign key.
  Future<({int trip, int set, List<int> legs})> seedV45Database() async {
    final db = AppDatabase.forTesting(NativeDatabase(File(path)));
    final trip = await db.tripDao.createTrip(
      TripsCompanion.insert(title: 'Ski'),
    );
    final legs = [
      for (final (i, title) in ['Lift', 'Run', 'Lift 2', 'Museum'].indexed)
        await db.itineraryDao.addItem(
          ItineraryItemsCompanion.insert(
            tripId: trip,
            date: day,
            kind: ItemKind.transport,
            title: Value(title),
            sortOrder: Value(i),
          ),
        ),
    ];
    await db.groupDao.groupItems(legs[0], legs[1]);
    await db.groupDao.groupItems(legs[0], legs[2]);
    final set = await db.alternativeDao.createSetFromItem(legs[3]);
    await db.close();

    final raw = sqlite3.open(path);
    raw.execute('''
      CREATE TABLE alternative_sets_v45 (
        id INTEGER NOT NULL PRIMARY KEY AUTOINCREMENT,
        trip_id INTEGER NOT NULL REFERENCES trips (id) ON DELETE CASCADE,
        date INTEGER NOT NULL,
        sort_order INTEGER NOT NULL DEFAULT 0,
        label TEXT NULL
      )''');
    raw.execute(
      'INSERT INTO alternative_sets_v45 '
      'SELECT id, trip_id, date, sort_order, label FROM alternative_sets',
    );
    raw.execute('DROP TABLE alternative_sets');
    raw.execute('ALTER TABLE alternative_sets_v45 RENAME TO alternative_sets');
    raw.execute('PRAGMA user_version = 45');
    raw.close();
    return (trip: trip, set: set, legs: legs);
  }

  test('v45 -> v46 leaves every decision on its day', () async {
    final seeded = await seedV45Database();

    final db = AppDatabase.forTesting(NativeDatabase(File(path)));
    addTearDown(db.close);

    final set = (await db.alternativeDao.setsForTrip(seeded.trip))[seeded.set]!;
    expect(set.groupId, isNull);
    expect(set.sortOrder, 3);
    expect(
      (await db.alternativeDao.branchesForTrip(seeded.trip))[seeded.set],
      hasLength(2),
    );

    // And the migrated schema really takes one in a run.
    final inRun = await db.alternativeDao.createSetInRun([seeded.legs[1]]);
    final groupId = (await db.alternativeDao.setsForTrip(
      seeded.trip,
    ))[inRun]!.groupId;
    expect(groupId, isNotNull);
    expect(await db.groupDao.runSlots(groupId!), hasLength(3));
  });
}
