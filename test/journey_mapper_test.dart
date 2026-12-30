import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:travelplanner/core/time_zone.dart';
import 'package:travelplanner/data/database/stopovers.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/features/transport_search/data/journey_mapper.dart';
import 'package:travelplanner/features/transport_search/data/motis_parser.dart';
import 'package:travelplanner/features/transport_search/domain/journey.dart';
import 'package:travelplanner/features/transport_search/domain/transit_mode.dart';

import 'support/dst.dart';

// A resolver stub: walk -> 1, anything else -> 6. Keeps the mapper test
// independent of the real TransportModes table.
int? _stubResolve(TransitMode m) => m == TransitMode.walk ? 1 : 6;

JourneyOption _plan(String fixture) => parsePlanResponse(
  jsonDecode(File('test/fixtures/$fixture').readAsStringSync()),
).options.single;

LegPoint _point(String name, DateTime utc, String? tz) =>
    LegPoint(name: name, scheduled: utc, timeZone: tz);

JourneyOption _oneLeg(JourneyLeg leg) => JourneyOption(
  departure: leg.from.scheduled,
  arrival: leg.to.scheduled,
  duration: leg.to.scheduled.difference(leg.from.scheduled),
  transfers: 0,
  legs: [leg],
);

void main() {
  setUpAll(loadTimeZones);

  group('journeyToLegs (overnight Hamburg -> Wien fixture)', () {
    test('projects each end into its own zone (Berlin, +2 in July)', () {
      final legs = journeyToLegs(
        _plan('motis_plan_overnight.json'),
        resolveMode: _stubResolve,
      );

      final first = legs.first; // ICE 607, Hamburg 16:34Z -> 18:33Z
      expect(first.date, DateTime(2026, 7, 27));
      expect(first.startMinutes, 18 * 60 + 34); // 16:34Z -> 18:34 Berlin
      expect(first.endMinutes, 20 * 60 + 33); // 18:33Z -> 20:33 Berlin
      expect(first.endDayOffset, 0);
      expect(first.title, 'ICE 607');
      expect(first.modeId, 6); // highSpeedRail via stub
    });

    test('the overnight leg is flagged, anchored to its departure day', () {
      final legs = journeyToLegs(
        _plan('motis_plan_overnight.json'),
        resolveMode: _stubResolve,
      );

      // Leg index 2 is the overnight coach: 19:45Z Berlin -> 04:20Z(+1) Vienna.
      final overnight = legs[2];
      expect(overnight.date, DateTime(2026, 7, 27)); // departure day
      expect(overnight.startMinutes, 21 * 60 + 45); // 19:45Z -> 21:45 Berlin
      expect(overnight.endMinutes, 6 * 60 + 20); // 04:20Z -> 06:20 Vienna
      expect(overnight.endDayOffset, 1);
    });

    test('every leg maps to a leg (walks included)', () {
      final legs = journeyToLegs(
        _plan('motis_plan_overnight.json'),
        resolveMode: _stubResolve,
      );
      expect(legs, hasLength(6));
      expect(legs[1].modeId, 1); // the walk, via stub
      expect(legs[1].title, isNull); // a walk has no line
    });
  });

  group('journeyToLegs (synthetic zones)', () {
    test('the two ends can sit at different UTC offsets', () {
      // London (BST, +1) -> Berlin (CEST, +2), same UTC hour apart.
      final leg = JourneyLeg(
        mode: TransitMode.highSpeedRail,
        from: _point('London', DateTime.utc(2026, 7, 27, 10), 'Europe/London'),
        to: _point('Berlin', DateTime.utc(2026, 7, 27, 12), 'Europe/Berlin'),
        realTime: false,
      );
      final mapped = journeyToLegs(
        _oneLeg(leg),
        resolveMode: _stubResolve,
      ).single;

      expect(mapped.startMinutes, 11 * 60); // 10:00Z -> 11:00 London
      expect(mapped.endMinutes, 14 * 60); // 12:00Z -> 14:00 Berlin
      expect(mapped.endDayOffset, 0);
      expect(mapped.timeZones, (from: 'Europe/London', to: 'Europe/Berlin'));
      final row = mappedLegToCompanion(1, mapped);
      expect(row.fromTimeZone.value, 'Europe/London');
      expect(row.toTimeZone.value, 'Europe/Berlin');
    });

    test('a flight over the date line arrives the day before', () {
      for (final (from, offset) in [
        ('Pacific/Auckland', -1),
        // Without both zones, an end before its start has no other reading.
        (null, 0),
      ]) {
        final mapped = journeyToLegs(
          _oneLeg(
            JourneyLeg(
              mode: TransitMode.highSpeedRail,
              // 01:00 on the 20th in Auckland, 11:00 on the 19th in Honolulu.
              from: _point('Auckland', DateTime.utc(2027, 2, 19, 12), from),
              to: _point(
                'Honolulu',
                DateTime.utc(2027, 2, 19, 21),
                'Pacific/Honolulu',
              ),
              realTime: false,
            ),
          ),
          resolveMode: _stubResolve,
        ).single;
        expect(mapped.endDayOffset, offset);
      }
    });

    test('a leg keeps no zone unless both are known', () {
      for (final (from, to) in [
        ('Europe/London', null),
        (null, 'Europe/Berlin'),
        ('Europe/London', 'Mars/Olympus'),
      ]) {
        final mapped = journeyToLegs(
          _oneLeg(
            JourneyLeg(
              mode: TransitMode.highSpeedRail,
              from: _point('A', DateTime.utc(2026, 7, 27, 10), from),
              to: _point('B', DateTime.utc(2026, 7, 27, 12), to),
              realTime: false,
            ),
          ),
          resolveMode: _stubResolve,
        ).single;
        expect(mapped.timeZones, isNull, reason: '$from, $to');
      }
    });

    test('captures real-time at import when the leg carries it', () {
      final leg = JourneyLeg(
        mode: TransitMode.highSpeedRail,
        from: LegPoint(
          name: 'A',
          scheduled: DateTime.utc(2026, 7, 27, 8),
          actual: DateTime.utc(2026, 7, 27, 8, 5), // +5 min
          timeZone: 'Europe/Berlin',
        ),
        to: LegPoint(
          name: 'B',
          scheduled: DateTime.utc(2026, 7, 27, 10),
          actual: DateTime.utc(2026, 7, 27, 10), // on time
          timeZone: 'Europe/Berlin',
        ),
        realTime: true,
      );
      final mapped = journeyToLegs(
        _oneLeg(leg),
        resolveMode: _stubResolve,
      ).single;
      expect(mapped.startMinutes, 10 * 60); // 08:00Z -> 10:00 Berlin
      expect(mapped.actualStartMinutes, 10 * 60 + 5); // +5
      expect(mapped.actualEndMinutes, 12 * 60); // on time
    });

    test('leaves actual times null for a purely scheduled leg', () {
      final leg = JourneyLeg(
        mode: TransitMode.bus,
        from: _point('A', DateTime.utc(2026, 7, 27, 8), 'Europe/Berlin'),
        to: _point('B', DateTime.utc(2026, 7, 27, 9), 'Europe/Berlin'),
        realTime: false,
      );
      final mapped = journeyToLegs(
        _oneLeg(leg),
        resolveMode: _stubResolve,
      ).single;
      expect(mapped.actualStartMinutes, isNull);
      expect(mapped.actualEndMinutes, isNull);
    });

    test(
      'crossing local midnight sets a one-day end offset and next-day minutes',
      () {
        final leg = JourneyLeg(
          mode: TransitMode.nightRail,
          from: _point('A', DateTime.utc(2026, 7, 27, 21, 30), 'Europe/Berlin'),
          to: _point('B', DateTime.utc(2026, 7, 27, 22, 30), 'Europe/Berlin'),
          realTime: false,
        );
        final mapped = journeyToLegs(
          _oneLeg(leg),
          resolveMode: _stubResolve,
        ).single;

        expect(mapped.date, DateTime(2026, 7, 27));
        expect(mapped.startMinutes, 23 * 60 + 30); // 23:30 Berlin
        expect(mapped.endMinutes, 30); // 00:30 next day
        expect(mapped.endDayOffset, 1);
      },
    );

    test('a journey through two nights arrives two days later', () {
      final leg = JourneyLeg(
        mode: TransitMode.nightRail,
        // 23:30 Berlin on the 27th to 07:00 Moscow on the 29th.
        from: _point('A', DateTime.utc(2026, 7, 27, 21, 30), 'Europe/Berlin'),
        to: _point('B', DateTime.utc(2026, 7, 29, 4), 'Europe/Moscow'),
        realTime: false,
      );
      final mapped = journeyToLegs(
        _oneLeg(leg),
        resolveMode: _stubResolve,
      ).single;

      expect(mapped.endMinutes, 7 * 60);
      // It used to read "the next day", whatever the timetable said.
      expect(mapped.endDayOffset, 2);
    });

    test('composes notes from direction and platforms (neutral labels)', () {
      final leg = JourneyLeg(
        mode: TransitMode.highSpeedRail,
        from: LegPoint(
          name: 'A',
          scheduled: DateTime.utc(2026, 7, 27, 8),
          timeZone: 'Europe/Berlin',
          track: '5',
        ),
        to: LegPoint(
          name: 'B',
          scheduled: DateTime.utc(2026, 7, 27, 10),
          timeZone: 'Europe/Berlin',
          track: '20',
        ),
        realTime: false,
        line: 'ICE 1',
        headsign: 'München Hbf',
      );
      final mapped = journeyToLegs(
        _oneLeg(leg),
        resolveMode: _stubResolve,
      ).single;

      expect(mapped.title, 'ICE 1'); // train number stays the item title
      expect(mapped.notes, '→ München Hbf · Pl. 5 → Pl. 20');
    });

    test('names the end when only one platform is known', () {
      // A walking transfer between two platforms of one station: with no arrow
      // to place it, a bare "Pl. 5" would read the same whichever end it is.
      JourneyLeg walk({String? fromTrack, String? toTrack}) => JourneyLeg(
        mode: TransitMode.walk,
        from: LegPoint(
          name: 'A',
          scheduled: DateTime.utc(2026, 7, 27, 8),
          timeZone: 'Europe/Berlin',
          track: fromTrack,
        ),
        to: LegPoint(
          name: 'A',
          scheduled: DateTime.utc(2026, 7, 27, 8, 6),
          timeZone: 'Europe/Berlin',
          track: toTrack,
        ),
        realTime: false,
      );

      String? notes(JourneyLeg leg) =>
          journeyToLegs(_oneLeg(leg), resolveMode: _stubResolve).single.notes;

      // From/to, not departure/arrival: on a transfer, "departure" is the word
      // for the *next* train's platform, so it would send a reader back to the
      // platform this walk leads away from.
      expect(notes(walk(fromTrack: '5')), 'from Pl. 5');
      expect(notes(walk(toTrack: '20')), 'to Pl. 20');
      // Both known: the arrow says which is which, so the labels stay bare.
      expect(notes(walk(fromTrack: '5', toTrack: '20')), 'Pl. 5 → Pl. 20');
      // An empty track is no track, not a nameless end.
      expect(notes(walk(fromTrack: '', toTrack: '20')), 'to Pl. 20');
      expect(notes(walk(fromTrack: '', toTrack: '')), isNull);
    });

    test('drops the direction when it just repeats the arrival stop', () {
      final leg = JourneyLeg(
        mode: TransitMode.bus,
        from: LegPoint(
          name: 'A',
          scheduled: DateTime.utc(2026, 7, 27, 8),
          timeZone: 'Europe/Berlin',
        ),
        to: LegPoint(
          name: 'B',
          scheduled: DateTime.utc(2026, 7, 27, 9),
          timeZone: 'Europe/Berlin',
        ),
        realTime: false,
        headsign: 'B', // == arrival stop
      );
      final mapped = journeyToLegs(
        _oneLeg(leg),
        resolveMode: _stubResolve,
      ).single;
      expect(mapped.notes, isNull); // no direction, no platforms
    });

    test('an unknown or absent zone falls back to the device\'s, not UTC', () {
      final start = DateTime.utc(2026, 7, 27, 10);
      final end = DateTime.utc(2026, 7, 27, 11);
      final leg = JourneyLeg(
        mode: TransitMode.bus,
        from: _point('A', start, 'Not/AZone'),
        to: _point('B', end, null),
        realTime: false,
      );
      final mapped = journeyToLegs(
        _oneLeg(leg),
        resolveMode: _stubResolve,
      ).single;

      // Stated against the device's own zone rather than a fixed number, so the
      // test says what the rule is wherever it runs. Reading these as UTC put a
      // walk between two coordinates two hours early in Berlin's summer.
      int minutesOf(DateTime utc) {
        final local = utc.toLocal();
        return local.hour * 60 + local.minute;
      }

      expect(mapped.startMinutes, minutesOf(start));
      expect(mapped.endMinutes, minutesOf(end));
      expect(
        mapped.date,
        DateTime(
          start.toLocal().year,
          start.toLocal().month,
          start.toLocal().day,
        ),
      );
    });
  });

  group('builtinTransportModeFor', () {
    test('granular rail collapses onto train', () {
      for (final m in [
        TransitMode.rail,
        TransitMode.highSpeedRail,
        TransitMode.longDistanceRail,
        TransitMode.nightRail,
        TransitMode.regionalRail,
        TransitMode.regionalFastRail,
        TransitMode.suburban,
      ]) {
        expect(builtinTransportModeFor(m), TransportMode.train, reason: '$m');
      }
    });

    test('road and water modes', () {
      expect(builtinTransportModeFor(TransitMode.coach), TransportMode.bus);
      expect(builtinTransportModeFor(TransitMode.bus), TransportMode.bus);
      expect(builtinTransportModeFor(TransitMode.tram), TransportMode.tram);
      expect(builtinTransportModeFor(TransitMode.subway), TransportMode.subway);
      expect(builtinTransportModeFor(TransitMode.ferry), TransportMode.ferry);
      expect(builtinTransportModeFor(TransitMode.walk), TransportMode.walk);
    });

    test('modes with no sensible built-in map to null, not other', () {
      expect(builtinTransportModeFor(TransitMode.other), isNull);
    });

    test('a lift is a gondola and a funicular a train', () {
      expect(
        builtinTransportModeFor(TransitMode.gondola),
        TransportMode.gondola,
      );
      expect(
        builtinTransportModeFor(TransitMode.aerialLift),
        TransportMode.gondola,
      );
      expect(
        builtinTransportModeFor(TransitMode.funicular),
        TransportMode.train,
      );
    });
  });

  group('journeyToLegs stopovers', () {
    test('each stop keeps its position, zone and dwell', () {
      final leg = journeyToLegs(
        _plan('motis_plan_stops.json'),
        resolveMode: _stubResolve,
      ).firstWhere((l) => l.stopovers.isNotEmpty);

      final buechen = leg.stopovers.first;
      expect(buechen.name, 'Büchen');
      expect(buechen.minutes, 11 * 60 + 37); // 09:37Z, Berlin +2
      expect(buechen.dwellMinutes, 2); // arrives 09:35Z
      expect(buechen.lat, closeTo(53.4748, 1e-4));
      expect(buechen.lon, closeTo(10.6240, 1e-4));
      expect(buechen.timeZone, 'Europe/Berlin');
    });

    test(
      'a stop past midnight after the clocks went forward is the next day',
      () {
        // Departs 23:00 CEST on 29 March, the day the clocks went forward,
        // and calls at 01:00 on the 30th. Midnight to midnight that day is 23
        // hours, which a count of 24-hour spans reads as no day at all.
        final leg = JourneyLeg(
          mode: TransitMode.nightRail,
          from: _point('A', DateTime.utc(2026, 3, 29, 21), 'Europe/Berlin'),
          to: _point('B', DateTime.utc(2026, 3, 30, 4), 'Europe/Berlin'),
          realTime: false,
          stops: [
            LegStop(
              name: 'M',
              scheduledDeparture: DateTime.utc(2026, 3, 29, 23),
              timeZone: 'Europe/Berlin',
            ),
          ],
        );
        final mapped = journeyToLegs(
          _oneLeg(leg),
          resolveMode: _stubResolve,
        ).single;

        expect(mapped.stopovers, const [
          Stopover(
            name: 'M',
            minutes: 60,
            dayOffset: 1,
            timeZone: 'Europe/Berlin',
          ),
        ]);
      },
      skip: skipWithoutEuropeanDst,
    );
  });
}
