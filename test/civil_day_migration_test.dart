import 'dart:io';

import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/civil_day.dart';
import 'package:travelplanner/data/database/tables.dart';

import 'support/time_zone.dart';

/// Verifies the v48 -> v49 migration, which turned a day from the unix instant
/// of its local midnight into the number `yyyymmdd`. The zone of the midnight
/// was never stored, so it must come out right whatever zone the device is in.
void main() {
  /// Midnight of the day [d] at [hours] from UTC, as v48 stored it.
  int midnight(DateTime d, num hours) =>
      DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 1000 -
      (hours * 3600).round();

  final day = DateTime(2027, 2, 20);

  group('a stored midnight gives its day back', () {
    tearDown(() => setTimeZone(null));

    for (final device in ['Europe/Berlin', 'America/Lima', 'Asia/Tokyo']) {
      test('on a device in $device', () {
        setTimeZone(device);
        for (var quarters = -10 * 4; quarters < 14 * 4; quarters++) {
          final stored = midnight(day, quarters / 4);
          expect(isStoredDay(stored), isFalse);
          expect(
            const CivilDayConverter().toSql(dayOfStoredMidnight(stored)),
            20270220,
            reason: 'offset ${quarters / 4}',
          );
        }
      }, skip: skipWithoutTimeZones);
    }

    test('at the two offsets only the device can tell', () {
      for (final (zone, hours) in [
        ('Pacific/Pago_Pago', -11),
        ('Pacific/Kiritimati', 14),
      ]) {
        setTimeZone(zone);
        expect(
          const CivilDayConverter().toSql(
            dayOfStoredMidnight(midnight(day, hours)),
          ),
          20270220,
          reason: zone,
        );
      }
    }, skip: skipWithoutTimeZones);

    test('where the clocks change at midnight', () {
      // 5 September 2027 begins at 01:00 in Santiago.
      setTimeZone('America/Santiago');
      final first = DateTime(2027, 9, 5);
      expect(first.hour, 1);
      final stored = first.millisecondsSinceEpoch ~/ 1000;
      for (final device in ['America/Santiago', 'Asia/Tokyo']) {
        setTimeZone(device);
        expect(
          const CivilDayConverter().toSql(dayOfStoredMidnight(stored)),
          20270905,
          reason: device,
        );
      }
    }, skip: skipWithoutTimeZones);
  });

  test('v48 -> v49 rewrites every day, and only once', () async {
    final dir = await Directory.systemTemp.createTemp('tp_day');
    addTearDown(() => dir.deleteSync(recursive: true));
    final path = p.join(dir.path, 'v48.sqlite');
    AppDatabase open() => AppDatabase.forTesting(NativeDatabase(File(path)));

    var db = open();
    final trip = await db
        .into(db.trips)
        .insert(
          TripsCompanion.insert(
            title: 'Peru',
            startDate: Value(day),
            endDate: Value(day),
            createdAt: Value(DateTime.utc(2026, 12, 30, 12, 34, 56)),
          ),
        );
    await db.into(db.trips).insert(TripsCompanion.insert(title: 'Someday'));
    await db
        .into(db.itineraryItems)
        .insert(
          ItineraryItemsCompanion.insert(
            tripId: trip,
            date: day,
            kind: ItemKind.place,
          ),
        );
    await db
        .into(db.alternativeSets)
        .insert(AlternativeSetsCompanion.insert(tripId: trip, date: day));
    await db.itineraryDao.setDayCollapsed(trip, day, true);
    await db.close();

    // The same columns as v48 filled them: planned in Berlin, continued in
    // Lima, where the same day was collapsed a second time.
    final berlin = midnight(day, 1);
    final lima = midnight(day, -5);
    void backToV48(void Function(Database raw) more) {
      final raw = sqlite3.open(path);
      more(raw);
      raw.execute('PRAGMA user_version = 48');
      raw.close();
    }

    backToV48((raw) {
      raw.execute(
        'UPDATE trips SET start_date = $berlin, end_date = $berlin '
        'WHERE id = $trip',
      );
      raw.execute('UPDATE itinerary_items SET date = $lima');
      raw.execute('UPDATE alternative_sets SET date = $berlin');
      raw.execute('UPDATE collapsed_days SET day = $berlin');
      raw.execute('INSERT INTO collapsed_days VALUES ($trip, $lima)');
      raw.execute("UPDATE currencies SET rate_date = $berlin WHERE code='USD'");
    });

    // The second round finds the days already written, as after a migration
    // that was interrupted before the version was.
    for (var round = 0; round < 2; round++) {
      if (round == 1) backToV48((_) {});
      db = open();
      final trips = await db.select(db.trips).get();
      expect(trips.first.startDate, day);
      expect(trips.first.endDate, day);
      expect(trips.last.startDate, isNull);
      expect(
        trips.first.createdAt.toUtc(),
        DateTime.utc(2026, 12, 30, 12, 34, 56),
      );
      expect((await db.select(db.itineraryItems).getSingle()).date, day);
      expect((await db.select(db.alternativeSets).getSingle()).date, day);
      expect((await db.select(db.collapsedDays).getSingle()).day, day);
      final rates = {
        for (final c in await db.currencyDao.allCurrencies())
          c.code: c.rateDate,
      };
      expect(rates['USD'], day);
      expect(rates['EUR'], isNull);
      await db.close();
    }
  });
}
