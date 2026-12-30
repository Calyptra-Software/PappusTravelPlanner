import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelplanner/core/time_zone.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/features/itinerary/now_marker.dart';
import 'package:travelplanner/features/sharing/trip_bundle.dart';
import 'package:travelplanner/features/trips/trip_filter.dart';
import 'package:travelplanner/features/trips/trip_kind.dart';

import 'support/time_zone.dart';

/// The days of a trip after the device has changed its time zone.
void main() {
  late AppDatabase db;

  // Made anew where it is used: the same day is another instant in each zone.
  DateTime day() => DateTime(2027, 2, 20);

  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));

  tearDown(() async {
    await db.close();
    if (skipWithoutTimeZones == null) setTimeZone(null);
  });

  Future<int> addTrip() async {
    final trip = await db
        .into(db.trips)
        .insert(
          TripsCompanion.insert(
            title: 'Peru',
            startDate: Value(day()),
            endDate: Value(day()),
          ),
        );
    await db
        .into(db.itineraryItems)
        .insert(
          ItineraryItemsCompanion.insert(
            tripId: trip,
            date: day(),
            kind: ItemKind.place,
            title: const Value('Museum'),
            startMinutes: const Value(600),
            endMinutes: const Value(660),
            sortOrder: const Value(4),
          ),
        );
    await db.itineraryDao.setDayCollapsed(trip, day(), true);
    return trip;
  }

  test('a day is stored as its number, with no zone in it', () async {
    await addTrip();
    for (final (table, column) in [
      ('trips', 'start_date'),
      ('trips', 'end_date'),
      ('itinerary_items', 'date'),
      ('collapsed_days', 'day'),
    ]) {
      final row = await db
          .customSelect('SELECT $column AS v FROM $table')
          .getSingle();
      expect(row.read<int>('v'), 20270220, reason: '$table.$column');
    }
  });

  for (final zone in [
    'Europe/London',
    'America/Lima',
    'Asia/Tokyo',
    'Pacific/Auckland',
    'Pacific/Pago_Pago',
    'Pacific/Kiritimati',
  ]) {
    test('a trip planned in Berlin keeps its days in $zone', () async {
      setTimeZone('Europe/Berlin');
      final id = await addTrip();
      final routine = await db
          .into(db.trips)
          .insert(
            TripsCompanion.insert(
              title: 'Commute',
              kind: const Value(TripKind.routine),
            ),
          );
      await db
          .into(db.itineraryItems)
          .insert(
            ItineraryItemsCompanion.insert(
              tripId: routine,
              date: kRoutineAnchorDay,
              kind: ItemKind.place,
            ),
          );

      setTimeZone(zone);
      final trip = (await db.tripDao.findTrip(id))!;
      final items = await db.select(db.itineraryItems).get();
      expect(trip.startDate, day());
      expect(trip.endDate, day());
      expect(items.first.date, day());
      expect(tripStatus(trip, day()), TripStatus.ongoing);
      expect(
        happeningItemIdAt([items.first], DateTime(2027, 2, 20, 10, 30)),
        items.first.id,
      );
      expect(routineDayOffset(items.last.date), 0);
      expect(await db.itineraryDao.nextSortOrder(id, day()), 5);
      expect(await db.itineraryDao.watchCollapsedDays(id).first, {day()});
      await db.itineraryDao.setDayCollapsed(id, day(), false);
      expect(await db.select(db.collapsedDays).get(), isEmpty);
    }, skip: skipWithoutTimeZones);
  }

  test('a trip on screen gets its days anew', () async {
    setTimeZone('Europe/Berlin');
    final id = await addTrip();
    final watch = TimeZoneWatch();
    final starts = <DateTime>[];
    final sub = (db.select(db.trips)..where((t) => t.id.equals(id)))
        .watchSingle()
        .listen((trip) => starts.add(trip.startDate!));
    addTearDown(sub.cancel);
    await pumpEventQueue();
    expect(starts, [day()]);
    expect(watch.changed(), isFalse);

    setTimeZone('America/Lima');
    expect(watch.changed(), isTrue);
    expect(watch.changed(), isFalse);
    expect(starts.last, isNot(day()));
    db.rereadDays();
    await pumpEventQueue();
    expect(starts, hasLength(2));
    expect(starts.last, day());
  }, skip: skipWithoutTimeZones);

  test('a file an older app wrote abroad is read as the day it meant', () async {
    final id = await addTrip();
    final json = (await db.sharingDao.exportTrip(id))!.toJson();
    expect((json['trip'] as Map)['startDate'], '2027-02-20T00:00:00.000');

    // Berlin's midnight as Lima, Tokyo and, twelve hours on, Auckland read it.
    for (final written in [
      '2027-02-19T18:00:00.000',
      '2027-02-20T08:00:00.000',
      '2027-02-20T12:00:00.000',
    ]) {
      (json['trip'] as Map)['startDate'] = written;
      ((json['items'] as List).first as Map)['date'] = written;
      json['collapsedDays'] = [written];
      final bundle = TripBundle.fromJson(json);
      expect(bundle.trip.startDate, day(), reason: written);
      expect(bundle.items.first.date, day(), reason: written);
      expect(bundle.collapsedDays, [day()], reason: written);
    }

    // Collapsed at home and again abroad, which was two days there.
    json['collapsedDays'] = [
      '2027-02-20T00:00:00.000',
      '2027-02-19T18:00:00.000',
    ];
    final imported = await db.sharingDao.importTrip(TripBundle.fromJson(json));
    expect(await db.itineraryDao.watchCollapsedDays(imported).first, {day()});
  });
}
