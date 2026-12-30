import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/tables.dart';

/// Verifies the v49 -> v50 migration that added the time zones of a leg's two
/// ends: every leg comes through without any, and can be given some.
void main() {
  test('v49 -> v50 leaves every leg without zones', () async {
    final dir = await Directory.systemTemp.createTemp('tp_zones');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = p.join(dir.path, 'v49.sqlite');
    AppDatabase open() => AppDatabase.forTesting(NativeDatabase(File(path)));

    var db = open();
    final trip = await db
        .into(db.trips)
        .insert(TripsCompanion.insert(title: 'Stockholm'));
    await db
        .into(db.itineraryItems)
        .insert(
          ItineraryItemsCompanion.insert(
            tripId: trip,
            date: DateTime(2027, 2, 20),
            kind: ItemKind.transport,
            startMinutes: const Value(480),
          ),
        );
    await db.close();
    final raw = sqlite3.open(path);
    raw.execute('ALTER TABLE itinerary_items DROP COLUMN from_time_zone');
    raw.execute('ALTER TABLE itinerary_items DROP COLUMN to_time_zone');
    raw.execute('PRAGMA user_version = 49');
    raw.close();

    db = open();
    addTearDown(db.close);
    Future<ItineraryItem> leg() => db.select(db.itineraryItems).getSingle();
    expect((await leg()).fromTimeZone, isNull);
    expect((await leg()).toTimeZone, isNull);
    expect((await leg()).startMinutes, 480);
    expect((await leg()).date, DateTime(2027, 2, 20));

    await db.itineraryDao.setTimeZones(
      (await leg()).id,
      from: 'Europe/Helsinki',
      to: 'Europe/Stockholm',
    );
    expect((await leg()).toTimeZone, 'Europe/Stockholm');
  });
}
