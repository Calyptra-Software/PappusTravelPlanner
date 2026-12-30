import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelplanner/core/format/date_format.dart';
import 'package:travelplanner/core/time_zone.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/features/itinerary/entry_times.dart';
import 'package:travelplanner/features/itinerary/leg_clocks.dart';
import 'package:travelplanner/features/itinerary/now_marker.dart';
import 'package:travelplanner/features/itinerary/run_span.dart';
import 'package:travelplanner/features/itinerary/transport_stats.dart';
import 'package:travelplanner/features/sharing/trip_bundle.dart';
import 'package:travelplanner/features/sharing/trip_ics.dart';
import 'package:travelplanner/features/transport_search/data/journey_view_items.dart';
import 'package:travelplanner/features/transport_search/vehicle_progress.dart';
import 'package:travelplanner/l10n/app_localizations.dart';

import 'support/time_zone.dart';

/// Covers a leg between two time zones, by everything that measures one.
void main() {
  setUpAll(loadTimeZones);

  const helsinki = 'Europe/Helsinki';
  const stockholm = 'Europe/Stockholm';
  final day = DateTime(2027, 2, 20);

  ItineraryItem leg({
    int id = 1,
    DateTime? date,
    int? start,
    int? end,
    int? actualStart,
    int? actualEnd,
    int endDayOffset = 0,
    String? from,
    String? to,
  }) => ItineraryItem(
    id: id,
    tripId: 1,
    date: date ?? day,
    sortOrder: id,
    kind: ItemKind.transport,
    mode: 1,
    startMinutes: start,
    endMinutes: end,
    actualStartMinutes: actualStart,
    actualEndMinutes: actualEnd,
    endDayOffset: endDayOffset,
    chordDisplay: TrackDisplay.auto,
    fromTimeZone: from,
    toTimeZone: to,
  );

  /// Helsinki 08:00 to Stockholm 07:55, 55 minutes in the air.
  final westward = leg(
    start: 8 * 60,
    end: 7 * 60 + 55,
    from: helsinki,
    to: stockholm,
  );

  /// Auckland 01:00 to Honolulu 11:00 the day before, 9 hours.
  final overDateLine = leg(
    start: 60,
    end: 11 * 60,
    endDayOffset: -1,
    from: 'Pacific/Auckland',
    to: 'Pacific/Honolulu',
  );

  int planned(List<ItineraryItem> items) =>
      computeTransportStats(items).totalPlannedMinutes;

  group('the time a leg takes', () {
    test('is what passes, not what the clocks differ by', () {
      expect(planned([westward]), 55);
      expect(
        planned([
          leg(start: 8 * 60, end: 10 * 60, from: stockholm, to: helsinki),
        ]),
        60,
      );
      // 01:00 in Auckland (+13) is 12:00Z the day before, 11:00 in Honolulu
      // (−10) on the day before is 21:00Z.
      expect(planned([overDateLine]), 9 * 60);
    });

    test('is read as the clocks stand without zones', () {
      expect(planned([leg(start: 8 * 60, end: 10 * 60)]), 120);
      expect(
        planned([leg(start: 8 * 60, end: 10 * 60, from: helsinki, to: 'X/Y')]),
        120,
      );
    });

    test('is right on the actual times too', () {
      final stats = computeTransportStats([
        leg(
          start: 8 * 60,
          end: 7 * 60 + 55,
          actualStart: 8 * 60 + 10,
          actualEnd: 8 * 60 + 15,
          from: helsinki,
          to: stockholm,
        ),
      ]);
      expect(stats.totalActualMinutes, 65);
    });

    test('is right for a night train through a change of clocks', () {
      // The clocks go forward on 28 March 2027: 22:00 to 07:00 is 8 hours.
      final night = leg(
        date: DateTime(2027, 3, 27),
        start: 22 * 60,
        end: 7 * 60,
        endDayOffset: 1,
        from: 'Europe/Berlin',
        to: 'Europe/Berlin',
      );
      expect(planned([night]), 8 * 60);
    });

    test('is right for a journey split around a stop, on either half', () {
      // 08:00 in Helsinki to 09:00 in Stockholm, two hours.
      expect(
        planned([
          leg(start: 8 * 60, from: helsinki, to: helsinki),
          leg(id: 2, end: 9 * 60, from: helsinki, to: stockholm),
        ]),
        120,
      );
      expect(
        planned([
          leg(start: 8 * 60, from: helsinki, to: stockholm),
          leg(id: 2, end: 9 * 60, from: stockholm, to: stockholm),
        ]),
        120,
      );
    });

    test('on a routine is by the clocks of today', () {
      // London and New York are five hours apart, four for two weeks in March.
      int shiftOn(DateTime today) => LegClocks.of(
        date: addDays(kRoutineAnchorDay, 1),
        fromTimeZone: 'Europe/London',
        toTimeZone: 'America/New_York',
        today: today,
      )!.shift(start: 600, end: 700);
      expect(shiftOn(DateTime(2027, 1, 10)), 300);
      expect(shiftOn(DateTime(2027, 3, 20)), 240);
    });
  });

  test('an arrival by an earlier clock is no end before its start', () {
    expect(endsBeforeStart(westward.times), isTrue);
    expect(endsBeforeStart(westward.elapsed), isFalse);
    expect(endsBeforeStart(overDateLine.elapsed), isFalse);
  });

  test('an arrival the day before is marked and adds no day', () {
    expect(formatTimeRange(60, 660, endDayOffset: -1), '01:00 – 11:00 −1');
    expect(daysCovered(day, -1), [day]);
  });

  test('a run goes from its first departure to its last arrival', () {
    expect(runSpan([westward]), (start: 480, end: 475, endDayOffset: 0));
    expect(runSpan([westward, leg(id: 2, start: 8 * 60 + 30, end: 9 * 60)]), (
      start: 480,
      end: 540,
      endDayOffset: 0,
    ));
    expect(runSpan([overDateLine]), (start: 60, end: 660, endDayOffset: -1));
  });

  test('the journey screen measures legs and changes on one clock', () {
    final view = journeyViewFromItems([
      westward,
      leg(id: 2, start: 8 * 60 + 25, end: 9 * 60 + 25),
    ], const {});
    expect(view.legs.first.duration, const Duration(minutes: 55));
    expect(view.duration, const Duration(minutes: 55 + 30 + 60));
    final arrival = view.legs.first.to;
    expect(view.legs.last.from.absolute! - arrival.absolute!, 30);
    // What is printed stays the local time.
    expect(arrival.minutes, 7 * 60 + 55);
  });

  test('a vehicle is placed by the zones of the leg\'s own ends', () {
    final calls = legCalls(westward);
    expect(calls.first.departure?.toUtc(), DateTime.utc(2027, 2, 20, 6));
    expect(calls.last.arrival?.toUtc(), DateTime.utc(2027, 2, 20, 6, 55));
  });

  group('you are here', () {
    tearDown(() => setTimeZone(null));

    test('compares the leg with the clock of the device', () {
      // In the air from 06:00Z to 06:55Z.
      for (final (zone, hour) in [
        (helsinki, 8),
        (stockholm, 7),
        ('Asia/Tokyo', 15),
      ]) {
        setTimeZone(zone);
        int? at(int hour, int minute) => happeningItemIdAt([
          leg(
            date: DateTime(2027, 2, 20),
            start: 8 * 60,
            end: 7 * 60 + 55,
            from: helsinki,
            to: stockholm,
          ),
        ], DateTime(2027, 2, 20, hour, minute));
        expect(at(hour - 1, 59), isNull, reason: zone);
        expect(at(hour, 0), 1, reason: zone);
        expect(at(hour, 54), 1, reason: zone);
        expect(at(hour, 55), isNull, reason: zone);
      }
    }, skip: skipWithoutTimeZones);

    test('leaves an entry without zones on the clock it is read on', () {
      setTimeZone('Asia/Tokyo');
      final item = leg(date: DateTime(2027, 2, 20), start: 480, end: 540);
      expect(itemSpan(item), (start: 480, end: 540));
    }, skip: skipWithoutTimeZones);
  });

  group('the calendar', () {
    Future<List<String>> exported(
      List<ItineraryItem> items, {
      Set<int> grouped = const {},
      Set<int> decided = const {},
    }) async {
      final ics = buildTripIcs(
        bundle: TripBundle(
          schemaVersion: 50,
          trip: BundleTrip(
            title: 'T',
            destination: '',
            colorValue: 0,
            createdAt: DateTime.utc(2027),
          ),
          groups: const [BundleGroup(localId: 1)],
          // A decision inside the group.
          alternativeSets: [
            BundleAlternativeSet(
              localId: 1,
              date: day,
              groupLocalId: 1,
              alternatives: const [
                BundleAlternative(localId: 1, sortOrder: 0, chosen: true),
              ],
            ),
          ],
          items: [
            for (final item in items)
              BundleItem(
                localId: item.id,
                groupLocalId: grouped.contains(item.id) ? 1 : null,
                alternativeLocalId: decided.contains(item.id) ? 1 : null,
                date: item.date,
                sortOrder: 0,
                kind: item.kind,
                startMinutes: item.startMinutes,
                endMinutes: item.endMinutes,
                endDayOffset: item.endDayOffset,
                fromTimeZone: item.fromTimeZone,
                toTimeZone: item.toTimeZone,
              ),
          ],
        ),
        l10n: await AppLocalizations.delegate.load(const Locale('en')),
        localeName: 'en',
      );
      return [
        for (final line in ics.split('\r\n'))
          if (line.startsWith('DTSTART') || line.startsWith('DTEND')) line,
      ];
    }

    Future<List<String>> times(ItineraryItem item) => exported([item]);

    test('gets the whole journey around such a leg as instants', () async {
      const london = 'Europe/London';
      const paris = 'Europe/Paris';
      final walk = leg(start: 861, end: 870, from: london, to: london);
      final train = leg(id: 2, start: 871, end: 1069, from: london, to: paris);
      final metro = leg(id: 3, start: 1076, end: 1081, from: paris, to: paris);
      final unzoned = leg(id: 4, start: 1090, end: 1100);
      const walkInstants = [
        'DTSTART:20270220T142100Z',
        'DTEND:20270220T143000Z',
      ];
      const trainInstants = [
        'DTSTART:20270220T143100Z',
        'DTEND:20270220T164900Z',
      ];

      expect(
        await exported(
          [walk, train, metro, unzoned],
          grouped: {1, 2, 4},
          decided: {3},
        ),
        [
          ...walkInstants,
          ...trainInstants,
          'DTSTART:20270220T165600Z',
          'DTEND:20270220T170100Z',
          'DTSTART:20270220T181000',
          'DTEND:20270220T182000',
        ],
      );
      // Outside the group, the walk stays with the places around it.
      expect(await exported([walk, train], grouped: {2}), [
        'DTSTART:20270220T142100',
        'DTEND:20270220T143000',
        ...trainInstants,
      ]);
    });

    test('gets a leg between two clocks as instants', () async {
      expect(await times(westward), [
        'DTSTART:20270220T060000Z',
        'DTEND:20270220T065500Z',
      ]);
      expect(await times(overDateLine), [
        'DTSTART:20270219T120000Z',
        'DTEND:20270219T210000Z',
      ]);
    });

    test('gets one between two zones that agree as local times', () async {
      expect(
        await times(
          leg(start: 480, end: 600, from: 'Europe/Berlin', to: 'Europe/Paris'),
        ),
        ['DTSTART:20270220T080000', 'DTEND:20270220T100000'],
      );
    });
  });
}
