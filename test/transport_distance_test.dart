import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:travelplanner/core/format/distance_total_format.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/data/database/track_points.dart';
import 'package:travelplanner/features/itinerary/transport_stats.dart';
import 'package:travelplanner/features/map/map_features.dart';

/// Covers [legDistance] and the distance and climb [computeTransportStats] and
/// [mergeTransportStats] add up per mode.
void main() {
  final day = DateTime(2026, 7, 5);
  var nextId = 0;
  int idOf(TransportMode mode) => mode.index + 1;

  const from = LatLng(47.0, 11.0);
  const to = LatLng(47.0, 11.1);

  ItineraryItem leg(
    TransportMode mode, {
    LatLng? fromPos = from,
    LatLng? toPos = to,
  }) => ItineraryItem(
    id: ++nextId,
    tripId: 1,
    date: day,
    sortOrder: 0,
    kind: ItemKind.transport,
    endDayOffset: 0,
    chordDisplay: TrackDisplay.auto,
    mode: idOf(mode),
    fromLat: fromPos?.latitude,
    fromLon: fromPos?.longitude,
    toLat: toPos?.latitude,
    toLon: toPos?.longitude,
  );

  var nextLine = 0;
  TrackLine line(
    TrackSource source,
    List<LatLng> points, {
    TrackDisplay display = TrackDisplay.auto,
    List<double>? heights,
  }) => TrackLine(
    id: ++nextLine,
    points: points,
    source: source,
    display: display,
    encodedElevations: heights == null ? null : encodeTrackElevations(heights),
  );

  // Two lines of clearly different length, so the test can tell which one was
  // counted.
  const short = [LatLng(47.0, 11.0), LatLng(47.0, 11.02)];
  const long = [LatLng(47.0, 11.0), LatLng(47.05, 11.05), LatLng(47.0, 11.1)];

  setUp(() {
    nextId = 0;
    nextLine = 0;
  });

  group('legDistance', () {
    test('falls back to the straight line between both ends', () {
      final d = legDistance(leg(TransportMode.flight), const [])!;
      expect(d.chord, isTrue);
      expect(d.meters, closeTo(lineLength([from, to]), 1e-6));
      expect(d.climbedMeters, 0);
    });

    test('cannot measure a leg with neither a line nor both ends', () {
      expect(legDistance(leg(TransportMode.walk, toPos: null), const []), null);
      expect(
        legDistance(leg(TransportMode.walk, fromPos: null, toPos: null), [
          line(TrackSource.recorded, short, display: TrackDisplay.hidden),
        ]),
        null,
      );
    });

    test('counts what was followed over what was proposed', () {
      final d = legDistance(leg(TransportMode.walk), [
        line(TrackSource.routed, long),
        line(TrackSource.recorded, short),
      ])!;
      expect(d.chord, isFalse);
      expect(d.meters, closeTo(lineLength(short), 1e-6));
    });

    test('never adds a recording and a route both shown', () {
      final d = legDistance(leg(TransportMode.walk), [
        line(TrackSource.recorded, short, display: TrackDisplay.shown),
        line(TrackSource.routed, long, display: TrackDisplay.shown),
      ])!;
      expect(d.meters, closeTo(lineLength(short), 1e-6));
    });

    test('counts an imported file as followed', () {
      final d = legDistance(leg(TransportMode.walk), [
        line(TrackSource.drawn, long),
        line(TrackSource.imported, short),
      ])!;
      expect(d.meters, closeTo(lineLength(short), 1e-6));
    });

    test('skips a hidden recording for the route beside it', () {
      final d = legDistance(leg(TransportMode.walk), [
        line(TrackSource.recorded, short, display: TrackDisplay.hidden),
        line(TrackSource.routed, long),
      ])!;
      expect(d.meters, closeTo(lineLength(long), 1e-6));
    });

    test('falls back to the straight line when every line is hidden', () {
      final d = legDistance(leg(TransportMode.walk), [
        line(TrackSource.recorded, short, display: TrackDisplay.hidden),
      ])!;
      expect(d.chord, isTrue);
      expect(d.meters, closeTo(lineLength([from, to]), 1e-6));
    });

    test('sums several followed lines, and climbs each on its own', () {
      // Up 20 m on each piece. Read as one line the jump of 80 m between the
      // pieces would count as climbing too.
      final d = legDistance(leg(TransportMode.walk), [
        line(TrackSource.recorded, short, heights: const [100, 120]),
        line(TrackSource.recorded, long, heights: const [200, 210, 220]),
      ])!;
      expect(d.meters, closeTo(lineLength(short) + lineLength(long), 1e-6));
      expect(d.ascent, 40);
      expect(d.descent, 0);
      expect(d.climbedMeters, closeTo(d.meters, 1e-6));
    });

    test('measures a line without heights but climbs only those with', () {
      final d = legDistance(leg(TransportMode.walk), [
        line(TrackSource.recorded, short, heights: const [500, 450]),
        line(TrackSource.recorded, long),
      ])!;
      expect(d.meters, closeTo(lineLength(short) + lineLength(long), 1e-6));
      expect(d.climbedMeters, closeTo(lineLength(short), 1e-6));
      expect(d.descent, 50);
    });
  });

  group('computeTransportStats distance', () {
    test('adds each mode up, keeping the straight-line part apart', () {
      final walk = leg(TransportMode.walk);
      final flight = leg(TransportMode.flight);
      final unplaced = leg(TransportMode.flight, toPos: null);
      final stats = computeTransportStats(
        [walk, flight, unplaced],
        tracks: {
          walk.id: [
            line(TrackSource.recorded, long, heights: const [0, 30, 0]),
          ],
        },
      );
      final byMode = {for (final m in stats.byMode) m.mode: m};

      final w = byMode[idOf(TransportMode.walk)]!;
      expect(w.meters, closeTo(lineLength(long), 1e-6));
      expect(w.chordMeters, 0);
      expect(w.ascent, 30);
      expect(w.descent, 30);
      expect(w.climbedMeters, closeTo(w.meters, 1e-6));

      final p = byMode[idOf(TransportMode.flight)]!;
      expect(p.legs, 2);
      expect(p.unmeasuredLegs, 1);
      expect(p.meters, closeTo(lineLength([from, to]), 1e-6));
      expect(p.chordMeters, p.meters);
      expect(p.climbedMeters, 0);

      expect(stats.totalMeters, closeTo(w.meters + p.meters, 1e-6));
      expect(stats.totalChordMeters, p.meters);
      expect(stats.totalUnmeasuredLegs, 1);
    });

    test('measures every leg by its straight line without tracks', () {
      final stats = computeTransportStats([leg(TransportMode.train)]);
      expect(stats.totalMeters, closeTo(lineLength([from, to]), 1e-6));
      expect(stats.totalChordMeters, stats.totalMeters);
    });

    test('merges distance and climb across trips', () {
      final a = leg(TransportMode.walk);
      final first = computeTransportStats(
        [a],
        tracks: {
          a.id: [
            line(TrackSource.recorded, short, heights: const [0, 50]),
          ],
        },
      );
      final second = computeTransportStats([
        leg(TransportMode.walk),
        leg(TransportMode.walk, fromPos: null),
      ]);
      final merged = mergeTransportStats([first, second]).byMode.single;
      expect(merged.legs, 3);
      expect(
        merged.meters,
        closeTo(lineLength(short) + lineLength([from, to]), 1e-6),
      );
      expect(merged.chordMeters, closeTo(lineLength([from, to]), 1e-6));
      expect(merged.unmeasuredLegs, 1);
      expect(merged.climbedMeters, closeTo(lineLength(short), 1e-6));
      expect(merged.ascent, 50);
    });
  });

  group('formatDistanceTotal', () {
    test('groups thousands the locale way', () {
      expect(formatDistanceTotal(1234400, 'de'), '1.234 km');
      expect(formatDistanceTotal(1234400, 'en'), '1,234 km');
    });

    test('keeps one decimal below ten kilometers, and meters below one', () {
      expect(formatDistanceTotal(4240, 'de'), '4,2 km');
      expect(formatDistanceTotal(4000, 'en'), '4 km');
      expect(formatDistanceTotal(820.4, 'en'), '820 m');
    });

    test('formats heights in whole meters', () {
      expect(formatHeightTotal(1230.4, 'de'), '1.230 m');
      expect(formatHeightTotal(1230.6, 'en'), '1,231 m');
    });
  });
}
