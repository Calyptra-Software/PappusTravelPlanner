import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:travelplanner/core/providers.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/route_plan.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/data/repositories/trip_repository.dart';
import 'package:travelplanner/features/map/map_features.dart';
import 'package:travelplanner/features/route_planner/application/route_engine.dart';
import 'package:travelplanner/features/route_planner/application/route_planner_providers.dart';
import 'package:travelplanner/features/route_planner/application/tour_planner_controller.dart';
import 'package:travelplanner/features/route_planner/data/saved_tour.dart';
import 'package:travelplanner/features/route_planner/data/tour_mapper.dart';
import 'package:travelplanner/features/route_planner/domain/navigation.dart';
import 'package:travelplanner/features/route_planner/domain/route_profile.dart';
import 'package:travelplanner/features/route_planner/domain/route_turn.dart';
import 'package:travelplanner/features/route_planner/domain/routed_path.dart';
import 'package:travelplanner/features/route_planner/domain/tour.dart';
import 'package:travelplanner/features/route_planner/presentation/navigation_screen.dart';
import 'package:travelplanner/features/route_planner/tour_entries.dart';

import 'support/terrain_overrides.dart';

/// The river runs at 47.04 to 47.06: whatever way crosses it takes the ferry
/// between these two piers.
const _southPier = LatLng(47.04, 11);
const _northPier = LatLng(47.06, 11);

const _home = LatLng(47, 11);
const _village = LatLng(47.02, 11);
const _hotel = LatLng(47.1, 11);

const _car = RoutedMode(RouteProfile.car);

final _day = DateTime(2026, 3, 14);

/// The way from [from] to [to], both on the one road north: ten minutes a
/// road, and the ferry where it has to cross. With a turn in the middle of
/// each road, and one at sea.
RoutedPath _way(LatLng from, LatLng to) {
  final crosses =
      from.latitude < _southPier.latitude && to.latitude > _northPier.latitude;
  final stops = [
    from,
    if (crosses) ...[_southPier, _northPier],
    to,
  ];
  final points = [from];
  for (var i = 1; i < stops.length; i++) {
    final a = stops[i - 1];
    final b = stops[i];
    points
      ..add(LatLng((a.latitude + b.latitude) / 2, 11.001))
      ..add(b);
  }
  final path = RoutedPath.measured(
    points: points,
    elevations: [for (final _ in points) 5],
    lengthMeters: 1000.0 * (stops.length - 1),
    duration: crosses ? null : const Duration(minutes: 10),
    turns: [
      for (var i = 1; i < points.length; i += 2) RouteTurn(i, TurnKind.left),
    ],
  );
  if (!crosses) return path;
  return path.inSegments([
    for (var i = 0; i < 3; i++)
      PathSegment(
        start: 2 * i,
        end: 2 * i + 2,
        kind: i == 1 ? SegmentKind.ferry : SegmentKind.routed,
        lengthMeters: 1000,
        duration: i == 1 ? null : const Duration(minutes: 10),
      ),
  ]);
}

class _FerryEngine implements RouteEngine {
  var asked = 0;

  @override
  Future<RoutedPath> route({
    required List<LatLng> waypoints,
    required RouteProfile profile,
  }) async {
    asked++;
    return _way(waypoints.first, waypoints.last);
  }
}

final _tour = Tour(
  waypoints: const [
    TourWaypoint(_home, name: 'Home'),
    TourWaypoint(_hotel, name: 'Hotel'),
  ],
  modes: const [_car],
);

List<TourLeg> _legsOf(Tour tour, RoutedPath path) =>
    tourEntries(tour, {0: path})!.cast<TourLeg>();

void main() {
  group('joined sections', () {
    test('keep the ferry when only one of them takes it', () {
      final joined = joinPaths([_way(_home, _village), _way(_village, _hotel)]);

      // The road runs across the waypoint: one leg up to the pier.
      expect(joined.segments!.map((s) => (s.kind, s.start, s.end)), [
        (SegmentKind.routed, 0, 4),
        (SegmentKind.ferry, 4, 6),
        (SegmentKind.routed, 6, 8),
      ]);
      expect(joined.segments!.first.duration, const Duration(minutes: 20));
      expect(joined.waypointIndices, [0, 2, 8]);
      expect(joined.duration, isNull);
      expect(joined.turns.map((turn) => turn.index), [1, 3, 5, 7]);
    });

    test('are one leg without a ferry, as before', () {
      final joined = joinPaths([
        _way(_home, _village),
        _way(_village, const LatLng(47.03, 11)),
      ]);

      expect(joined.segments, isNull);
      expect(joined.duration, const Duration(minutes: 20));
    });
  });

  group('a drive over a ferry', () {
    final legs = _legsOf(_tour, _way(_home, _hotel));

    test('is a drive, a ferry and a drive, meeting at the piers', () {
      expect(legs.map((leg) => leg.transportMode), [
        TransportMode.car,
        TransportMode.ferry,
        TransportMode.car,
      ]);
      expect(legs.map((leg) => leg.to.position), [
        _southPier,
        _northPier,
        _hotel,
      ]);
      expect(legs.first.to.byRouter, isTrue);
      expect(legs.map((leg) => leg.title), everyElement(isNull));
    });

    test('keeps the turns of its roads, none at sea', () {
      expect(legs.map((leg) => leg.path.turns.map((turn) => turn.index)), [
        [1],
        <int>[],
        [1],
      ]);
    });

    test('adds up to the time on the road, and says what it leaves out', () {
      final totals = tourTotals(legs);

      expect(totals.lengthMeters, 3000);
      expect(totals.duration, const Duration(minutes: 20));
      expect(totals.withoutFerry, isTrue);
      expect(tourTotals([legs.first]).withoutFerry, isFalse);
    });

    test('that is the ferry alone has no time at all', () {
      final totals = tourTotals([legs[1]]);

      expect(totals.duration, isNull);
      expect(totals.withoutFerry, isFalse);
    });

    test('on foot leaves the crossing out of the hiking time', () {
      final hike = _legsOf(
        _tour.withMode(0, const RoutedMode(RouteProfile.foot)),
        _way(_home, _hotel),
      );

      expect(hike.map((leg) => leg.durationAt(const {})), [
        const Duration(minutes: 15),
        null,
        const Duration(minutes: 15),
      ]);
    });
  });

  group('a drive over a ferry, saved', () {
    late AppDatabase db;
    late TripRepository repo;
    late int tripId;
    late _FerryEngine router;

    setUp(() async {
      db = AppDatabase.forTesting(NativeDatabase.memory());
      repo = TripRepository(db);
      tripId = await db.tripDao.createTrip(
        TripsCompanion.insert(title: 'North'),
      );
    });
    tearDown(() => db.close());

    Future<List<ItineraryItem>> items() => (db.select(
      db.itineraryItems,
    )..orderBy([(i) => OrderingTerm(expression: i.sortOrder)])).get();

    Future<List<int>> save({RoutedPath? path, int? startMinutes}) async {
      final mapped = tourToItems(
        tourEntries(_tour, {0: path ?? _way(_home, _hotel)})!,
        tripId: tripId,
        date: _day,
        resolveMode: builtinModeResolver(await repo.transportModes()),
        tourId: 't1',
        startMinutes: startMinutes,
      );
      return repo.insertJourney(
        tripId,
        mapped.items,
        shapes: mapped.shapes,
        elevations: mapped.elevations,
        sources: mapped.sources,
      );
    }

    Future<SavedTour> open() async {
      final all = await items();
      final tracks = await db.select(db.tracks).get();
      return savedTourOf(
        tourItemsAround(all, all.first),
        (id) => [
          for (final track in tracks)
            if (track.itemId == id) track,
        ],
      )!;
    }

    /// Opens the saved tour in the planner.
    Future<(ProviderContainer, SavedTour)> inPlanner() async {
      final saved = await open();
      router = _FerryEngine();
      final container = ProviderContainer(
        overrides: [
          routeEngineProvider.overrideWithValue(router),
          noRememberedPaces,
          databaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);
      container.listen(tourPlannerProvider(saved), (_, _) {});
      await Future<void>.delayed(Duration.zero);
      return (container, saved);
    }

    Future<void> change(int id, ItineraryItemsCompanion values) => (db.update(
      db.itineraryItems,
    )..where((i) => i.id.equals(id))).write(values);

    test('files the ferry as one, and times nothing behind it', () async {
      await save(startMinutes: 8 * 60);

      final rows = await items();
      final modes = {
        for (final mode in await repo.transportModes()) mode.id: mode,
      };
      expect(rows.map((row) => modes[row.mode]!.builtinKey), [
        'car',
        'ferry',
        'car',
      ]);
      expect(rows.map((row) => (row.startMinutes, row.endMinutes)), [
        (480, 490),
        (490, null),
        (null, null),
      ]);
    });

    test('a ferry is no leg an app without them can open as a road', () async {
      await save();

      final plans = [
        for (final row in await items()) decodeRoutePlan(row.routePlan)!,
      ];
      expect(plans.map((plan) => plan.profile), ['car', null, 'car']);
      expect(plans.map((plan) => plan.ferry), [null, 'car', null]);
      expect(plans.map((plan) => plan.part), ['routed', 'ferry', 'routed']);
    });

    test('opens as the tour it was and saves onto its entries', () async {
      final ids = await save();
      final (container, saved) = await inPlanner();

      expect(saved.tour.waypoints.map((w) => w.name), ['Home', 'Hotel']);
      expect(saved.tour.modes, [_car]);
      expect(router.asked, 0);
      final path = saved.paths.values.single;
      expect(path.turns.map((turn) => turn.index), [1, 5]);
      expect(path.segments!.map((s) => s.duration?.inMinutes), [10, null, 10]);

      final planner = container.read(tourPlannerProvider(saved).notifier);
      expect(await planner.save(tripId: tripId, date: _day), ids);
    });

    test('takes the crossing time given to its entry', () async {
      final ids = await save(startMinutes: 8 * 60);
      await change(
        ids[1],
        const ItineraryItemsCompanion(
          startMinutes: Value(500),
          endMinutes: Value(525),
        ),
      );

      final (container, saved) = await inPlanner();
      final entries = container.read(tourPlannerProvider(saved)).entries!;
      final totals = tourTotals(entries);
      expect(totals.duration, const Duration(minutes: 45));
      expect(totals.withoutFerry, isFalse);

      await container
          .read(tourPlannerProvider(saved).notifier)
          .save(tripId: tripId, date: _day, startMinutes: 8 * 60);
      expect((await items()).map((row) => (row.startMinutes, row.endMinutes)), [
        (480, 490),
        (490, 515),
        (515, 525),
      ]);
    });

    test('keeps the ferry when the route around it changes', () async {
      final ids = await save();
      await change(
        ids[1],
        const ItineraryItemsCompanion(
          title: Value('Elbe ferry'),
          notes: Value('Booked'),
        ),
      );
      final (container, saved) = await inPlanner();
      final planner = container.read(tourPlannerProvider(saved).notifier);

      // A named point on the way to the pier ends a leg there.
      planner.insertWaypoint(0, _village);
      planner.updateWaypoint(
        1,
        const TourWaypoint(_village, name: 'Village', isPlace: true),
      );
      await Future<void>.delayed(Duration.zero);
      await planner.save(tripId: tripId, date: _day);

      final rows = await items();
      expect(rows.map((row) => row.kind), [
        ItemKind.transport,
        ItemKind.place,
        ItemKind.transport,
        ItemKind.transport,
        ItemKind.transport,
      ]);
      expect(rows.first.id, ids.first);
      expect(rows[3].id, ids[1]);
      expect((rows[3].title, rows[3].notes), ('Elbe ferry', 'Booked'));
    });

    test('a point set on the line lies in the leg it was set on', () async {
      await save();
      final (container, saved) = await inPlanner();
      final planner = container.read(tourPlannerProvider(saved).notifier);

      planner.insertWaypoint(0, const LatLng(47.02, 11.001));

      final state = container.read(tourPlannerProvider(saved));
      expect(router.asked, 0);
      expect(
        state.entries!.cast<TourLeg>().map((leg) => leg.waypoints.length),
        [3, 2, 2],
      );
    });

    test('a drive saved before ferries were told apart keeps its entry '
        'for the way to the ferry', () async {
      final whole = _way(_home, _hotel);
      final ids = await save(
        path: RoutedPath.measured(
          points: whole.points,
          elevations: whole.elevations,
          lengthMeters: whole.lengthMeters,
          duration: const Duration(minutes: 50),
        ),
      );
      expect(ids, hasLength(1));
      final (container, saved) = await inPlanner();
      final planner = container.read(tourPlannerProvider(saved).notifier);

      planner.moveWaypoint(1, const LatLng(47.11, 11));
      await Future<void>.delayed(Duration.zero);
      final kept = (await planner.save(tripId: tripId, date: _day))!;

      expect(kept, hasLength(3));
      expect(kept.first, ids.single);
    });

    test('is navigated aboard the ferry too', () async {
      await save();

      final legs = navLegsOf(await items(), const <int, List<TrackLine>>{});

      expect(legs.map((leg) => leg.mode), [
        NavMode.car,
        NavMode.ferry,
        NavMode.car,
      ]);
      final cues = NavRoute(legs).cues.whereType<RideCue>();
      expect(cues.single.mode, TransportMode.ferry);
      expect(navigationProfileOf(await items()), RouteProfile.car);
      expect((await items()).any(savedWithoutTurns), isFalse);
    });
  });
}
