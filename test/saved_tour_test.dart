import 'dart:convert';
import 'dart:typed_data';

import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:travelplanner/core/providers.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/features/attachments/attachment_import.dart';
import 'package:travelplanner/data/database/route_plan.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/data/database/track_points.dart';
import 'package:travelplanner/data/repositories/trip_repository.dart';
import 'package:travelplanner/features/route_planner/application/route_engine.dart';
import 'package:travelplanner/features/route_planner/application/route_planner_providers.dart';
import 'package:travelplanner/features/route_planner/application/tour_planner_controller.dart';
import 'package:travelplanner/features/route_planner/data/saved_tour.dart';
import 'package:travelplanner/features/route_planner/data/tour_mapper.dart';
import 'package:travelplanner/features/map/map_features.dart' show lineLength;
import 'package:travelplanner/features/route_planner/domain/pace.dart';
import 'package:travelplanner/features/route_planner/domain/route_profile.dart';
import 'package:travelplanner/features/route_planner/domain/route_turn.dart';
import 'package:travelplanner/features/route_planner/domain/routed_path.dart';
import 'package:travelplanner/features/route_planner/domain/terrain.dart'
    show densify;
import 'package:travelplanner/features/route_planner/domain/tour.dart';
import 'package:travelplanner/features/route_planner/tour_entries.dart';
import 'package:travelplanner/features/route_planner/presentation/saved_route.dart'
    show loadSavedRoute, plannerModeForEntry;
import 'support/terrain_overrides.dart';

const _car = RoutedMode(RouteProfile.car);
const _foot = RoutedMode(RouteProfile.foot);
const _ski = StraightMode(TransportMode.ski);

const _home = LatLng(47, 11);
const _carPark = LatLng(47.1, 11);
const _bend = LatLng(47.15, 11.01);
const _summit = LatLng(47.2, 11);

final _day = DateTime(2026, 3, 14);

/// Home, by car to the car park, on foot over a bend to the summit (a place),
/// and on skis straight back down to the car park.
final _tour = Tour(
  waypoints: const [
    TourWaypoint(_home, name: 'Home'),
    TourWaypoint(_carPark, name: 'Car park'),
    TourWaypoint(_bend),
    TourWaypoint(_summit, name: 'Summit', isPlace: true),
    TourWaypoint(_carPark, name: 'Car park'),
  ],
  modes: const [_car, _foot, _foot, _ski],
);

/// A router's answer through [points], with a point between each pair so the
/// line is longer than its waypoints, and a height on every point.
RoutedPath _answer(List<LatLng> points, {required int minutes}) {
  final line = <LatLng>[points.first];
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1];
    final b = points[i];
    line
      ..add(
        LatLng(
          (a.latitude + b.latitude) / 2,
          (a.longitude + b.longitude) / 2 + 0.002,
        ),
      )
      ..add(b);
  }
  return RoutedPath.measured(
    points: line,
    elevations: [for (var i = 0; i < line.length; i++) 800.0 + i * 100],
    lengthMeters: 1000.0 * points.length,
    duration: Duration(minutes: minutes),
  );
}

/// A router that counts what it is asked and answers at once.
class _CountingEngine implements RouteEngine {
  final asked = <(List<LatLng>, RouteProfile)>[];

  @override
  Future<RoutedPath> route({
    required List<LatLng> waypoints,
    required RouteProfile profile,
  }) async {
    asked.add((waypoints, profile));
    return _answer(waypoints, minutes: 30);
  }
}

void main() {
  late AppDatabase db;
  late TripRepository repo;
  late int tripId;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = TripRepository(db);
    tripId = await db.tripDao.createTrip(
      TripsCompanion.insert(title: 'Ski tour'),
    );
  });
  tearDown(() => db.close());

  /// Saves [_tour] the way the planner does and returns the new rows' ids.
  Future<List<int>> saveTour({
    String tourId = 't1',
    int? startMinutes,
    int summitStay = 0,
    Map<String, Pace> paces = const {},
  }) async {
    final tour = _tour.withWaypoint(
      3,
      TourWaypoint(
        _summit,
        name: 'Summit',
        isPlace: true,
        stayMinutes: summitStay,
      ),
    );
    final entries = tourEntries(tour, {
      0: _answer(const [_home, _carPark], minutes: 45),
      1: _answer(const [_carPark, _bend, _summit], minutes: 120),
    })!;
    final mapped = tourToItems(
      entries,
      tripId: tripId,
      date: _day,
      resolveMode: builtinModeResolver(await repo.transportModes()),
      tourId: tourId,
      startMinutes: startMinutes,
      paces: paces,
    );
    return repo.insertJourney(
      tripId,
      mapped.items,
      shapes: mapped.shapes,
      elevations: mapped.elevations,
    );
  }

  Future<List<ItineraryItem>> items() =>
      (db.select(db.itineraryItems)..orderBy([
            (item) => OrderingTerm(expression: item.date),
            (item) => OrderingTerm(expression: item.sortOrder),
          ]))
          .get();

  Future<SavedTour?> open(ItineraryItem opened) async {
    final all = await items();
    final tracks = await db.select(db.tracks).get();
    return savedTourOf(
      tourItemsAround(all, opened),
      (itemId) => [
        for (final track in tracks)
          if (track.itemId == itemId) track,
      ],
    );
  }

  group('what a saved tour keeps', () {
    test(
      'each leg says how it was planned, each place which tour it is of',
      () async {
        await saveTour();

        final plans = [
          for (final item in await items()) decodeRoutePlan(item.routePlan)!,
        ];

        expect(plans.map((plan) => plan.tour).toSet(), {'t1'});
        expect(plans.map((plan) => plan.profile), ['car', 'foot', null, null]);
        expect(plans.map((plan) => plan.isLeg), [true, true, false, true]);
        expect(plans.last.straight, isTrue);
        expect(plans.last.straightMode, 'ski');
        // The walk keeps the bend it was led over, and what the router said.
        expect(plans[1].waypoints, hasLength(3));
        expect(plans[1].waypoints.last.isPlace, isTrue);
        expect(plans[1].seconds, 120 * 60);
        expect(plans[1].meters, 3000);
      },
    );

    test('a routed line is stored with its heights', () async {
      final ids = await saveTour();

      final tracks = await db.select(db.tracks).get();
      // The straight descent is its own chord and stores no line.
      expect(tracks.map((t) => t.itemId), [ids[0], ids[1]]);
      expect(tracks.every((t) => t.elevations != null), isTrue);
    });
  });

  group('reading a tour back', () {
    test('gives a leg back the turns the router named on it', () async {
      final walk = _answer(const [_carPark, _bend, _summit], minutes: 120);
      final turned = RoutedPath.measured(
        points: walk.points,
        elevations: walk.elevations,
        lengthMeters: walk.lengthMeters,
        duration: walk.duration,
        turns: const [
          RouteTurn(1, TurnKind.left),
          RouteTurn(3, TurnKind.slightRight),
        ],
      );
      final mapped = tourToItems(
        tourEntries(_tour, {
          0: _answer(const [_home, _carPark], minutes: 45),
          1: turned,
        })!,
        tripId: tripId,
        date: _day,
        resolveMode: builtinModeResolver(await repo.transportModes()),
        tourId: 't1',
      );
      await repo.insertJourney(
        tripId,
        mapped.items,
        shapes: mapped.shapes,
        elevations: mapped.elevations,
      );

      final saved = (await open((await items()).first))!;
      final run = tourRuns(saved.tour)[1];

      expect(saved.paths[runKey(saved.tour, run)]!.turns, turned.turns);
    });

    test('a routed leg saved before turns were asked is asked again', () async {
      await saveTour();
      final plans = [
        for (final item in await items()) decodeRoutePlan(item.routePlan)!,
      ];
      // The router was asked, and named no turn on the way.
      expect(plans[1].turnsAsked, isTrue);
      expect(plans.last.turnsAsked, isFalse, reason: 'drawn by hand');

      var saved = (await open((await items()).first))!;
      final walk = runKey(saved.tour, tourRuns(saved.tour)[1]);
      expect(saved.paths, contains(walk));

      // As a plan written before turns were asked for reads.
      final old = (await items())[1];
      final json = jsonDecode(old.routePlan!) as Map<String, Object?>
        ..remove('turns');
      await db
          .update(db.itineraryItems)
          .replace(old.copyWith(routePlan: Value(jsonEncode(json))));

      saved = (await open((await items()).first))!;
      expect(saved.paths, isNot(contains(walk)));
      // The drive keeps its line, asked for with its turns.
      final drive = runKey(saved.tour, tourRuns(saved.tour)[0]);
      expect(saved.paths, contains(drive));
    });

    test('a way of travel saved at the average pace opens at it', () async {
      await saveTour(startMinutes: 8 * 60);

      final saved = (await open((await items()).first))!;

      expect(saved.paces, {'foot': Pace.average});
    });

    test('gives each way of travel the pace it was timed at', () async {
      await saveTour(startMinutes: 8 * 60, paces: {'foot': Pace.brisk});

      final saved = (await open((await items()).first))!;

      // A drive has no pace, nor has the descent, a line drawn by hand.
      expect(saved.paces, {'foot': Pace.brisk});
      // The walk was timed at the brisk pace, and the plan keeps the router's
      // two hours.
      final walk = (await items()).firstWhere(
        (item) => decodeRoutePlan(item.routePlan)?.profile == 'foot',
      );
      expect(decodeRoutePlan(walk.routePlan)!.seconds, 7200);
      final opened = tourEntries(saved.tour, {
        for (final (index, run) in tourRuns(saved.tour).indexed)
          index: ?saved.paths[runKey(saved.tour, run)],
      })!;
      final walkLeg = opened.whereType<TourLeg>().firstWhere(
        (leg) => leg.mode == _foot,
      );
      expect(
        walk.endMinutes! - walk.startMinutes!,
        (walkLeg.durationAt(saved.paces)!.inSeconds / 60).ceil(),
      );
    });

    test('gives the tour that was saved, from any of its entries', () async {
      await saveTour(startMinutes: 8 * 60);

      for (final opened in await items()) {
        final saved = (await open(opened))!;

        expect(saved.tourId, 't1');
        expect(saved.itemIds, hasLength(4));
        expect(saved.startMinutes, 480);
        expect(saved.tour.modes, _tour.modes);
        expect(
          saved.tour.waypoints.map((w) => (w.position, w.name, w.isPlace)),
          _tour.waypoints.map((w) => (w.position, w.name, w.isPlace)),
        );
      }
    });

    test('gives a place its stay, with or without times', () async {
      for (final startMinutes in [null, 8 * 60]) {
        await db.delete(db.itineraryItems).go();
        await saveTour(startMinutes: startMinutes, summitStay: 45);

        final saved = (await open((await items()).first))!;

        expect(saved.tour.waypoints.map((w) => w.stayMinutes), [
          0,
          0,
          0,
          45,
          0,
        ], reason: 'started at $startMinutes');
      }
    });

    test(
      'a stay changed in the entry since is the one it opens with',
      () async {
        await saveTour(startMinutes: 8 * 60, summitStay: 45);
        final summit = (await items())[2];
        await db
            .update(db.itineraryItems)
            .replace(
              summit.copyWith(endMinutes: Value(summit.startMinutes! + 90)),
            );

        final saved = (await open((await items()).first))!;

        expect(saved.tour.waypoints[3].stayMinutes, 90);
      },
    );

    test('keeps the router\'s answers, so opening asks nothing', () async {
      await saveTour();
      final saved = (await open((await items()).first))!;

      final entries = tourEntries(saved.tour, {
        for (final (index, run) in tourRuns(saved.tour).indexed)
          index: ?saved.paths[runKey(saved.tour, run)],
      });

      // Every routed run is answered: the tour is complete as it stands.
      expect(entries, isNotNull);
      final walk = entries!.whereType<TourLeg>().elementAt(1).path;
      expect(walk.duration, const Duration(minutes: 120));
      expect(walk.lengthMeters, 3000);
      expect(walk.elevations, hasLength(walk.points.length));
      expect(walk.ascentMeters, greaterThan(0));
    });

    test('an entry the planner did not make is no tour', () async {
      final id = await db
          .into(db.itineraryItems)
          .insert(
            ItineraryItemsCompanion.insert(
              tripId: tripId,
              date: _day,
              kind: ItemKind.transport,
            ),
          );
      final item = (await items()).firstWhere((item) => item.id == id);

      expect(tourItemsAround(await items(), item), isEmpty);
      expect(await open(item), isNull);
    });

    test('a copy of a leg on the same day is not part of the tour', () async {
      final ids = await saveTour();
      final copyId = await repo.duplicateItem(ids.first, day: _day);
      final all = await items();

      final saved = (await open(all.firstWhere((i) => i.id == ids.first)))!;
      expect(saved.itemIds, ids);

      // And the copy, opened, is a tour of its own leg only.
      final copy = (await open(all.firstWhere((i) => i.id == copyId)))!;
      expect(copy.itemIds, [copyId]);
      expect(copy.tour.waypoints, hasLength(2));
    });

    test('a leg moved to another day leaves the tour in two', () async {
      final ids = await saveTour();
      await repo.moveItem(ids.last, day: DateTime(2026, 3, 15));
      final all = await items();

      final first = (await open(all.firstWhere((i) => i.id == ids.first)))!;
      expect(first.itemIds, ids.take(3));

      final moved = (await open(all.firstWhere((i) => i.id == ids.last)))!;
      expect(moved.itemIds, [ids.last]);
    });

    test('a profile this version does not know cannot be opened', () async {
      final ids = await saveTour();
      final leg = (await items()).firstWhere((i) => i.id == ids.first);
      final plan = decodeRoutePlan(leg.routePlan)!;
      await (db.update(
        db.itineraryItems,
      )..where((i) => i.id.equals(leg.id))).write(
        ItineraryItemsCompanion(
          routePlan: Value(
            encodeRoutePlan(
              RoutePlan(
                tour: plan.tour,
                profile: 'hovercraft',
                waypoints: plan.waypoints,
              ),
            ),
          ),
        ),
      );

      expect(await open((await items()).first), isNull);
    });

    test(
      'a place moved away from its leg\'s end parts the tour there',
      () async {
        final ids = await saveTour();
        // The summit moved in the entry's form: it no longer stands where the
        // walk ends, so nothing ties the descent to the walk any more.
        await (db.update(db.itineraryItems)..where((i) => i.id.equals(ids[2])))
            .write(const ItineraryItemsCompanion(lat: Value(46.5)));
        final all = await items();

        expect(tourItemsAround(all, all.first).map((i) => i.id), ids.take(2));
        expect(tourItemsAround(all, all[2]).map((i) => i.id), [ids[2]]);
        expect(tourItemsAround(all, all[3]).map((i) => i.id), [ids[3]]);
      },
    );

    test('a line that will not decode is asked about again', () async {
      final ids = await saveTour();
      await (db.update(db.tracks)..where((t) => t.itemId.equals(ids[1]))).write(
        const TracksCompanion(points: Value('\u0001')),
      );

      final saved = (await open((await items()).first))!;
      final runs = tourRuns(saved.tour);

      expect(saved.paths.containsKey(runKey(saved.tour, runs[0])), isTrue);
      expect(saved.paths.containsKey(runKey(saved.tour, runs[1])), isFalse);
    });

    test('a leg whose line was removed is asked about again', () async {
      final ids = await saveTour();
      await repo.deleteTracksForItem(ids.first);

      final saved = (await open((await items()).first))!;
      final runs = tourRuns(saved.tour);

      expect(saved.paths.containsKey(runKey(saved.tour, runs[0])), isFalse);
      expect(saved.paths.containsKey(runKey(saved.tour, runs[1])), isTrue);
    });
  });

  group('the planner opened on a saved tour', () {
    late _CountingEngine engine;
    late ProviderContainer container;

    Future<SavedTour> openInPlanner() async {
      final saved = (await open((await items()).first))!;
      engine = _CountingEngine();
      container = ProviderContainer(
        overrides: [
          routeEngineProvider.overrideWithValue(engine),
          noTerrainHeights,
          noRememberedPaces,
          databaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);
      container.listen(tourPlannerProvider(saved), (_, _) {});
      // Past the look for runs that have no answer.
      await Future<void>.delayed(Duration.zero);
      return saved;
    }

    test('shows the tour complete and asks the router nothing', () async {
      await saveTour();
      final saved = await openInPlanner();

      final state = container.read(tourPlannerProvider(saved));

      expect(engine.asked, isEmpty);
      expect(state.entries, hasLength(4));
      expect(state.mode, _ski, reason: 'goes on as the tour ended');
    });

    test('asks only about a leg whose line is gone', () async {
      final ids = await saveTour();
      await repo.deleteTracksForItem(ids.first);
      final saved = await openInPlanner();
      await Future<void>.delayed(Duration.zero);

      expect(engine.asked.single.$2, RouteProfile.car);
      expect(container.read(tourPlannerProvider(saved)).entries, isNotNull);
    });

    test(
      'saving keeps the entries that stayed, in their slot and group',
      () async {
        final ids = await saveTour();
        // Something planned for after the tour, which must stay after it.
        final dinner = await repo.addItem(
          ItineraryItemsCompanion.insert(
            tripId: tripId,
            date: _day,
            kind: ItemKind.place,
            title: const Value('Dinner'),
            sortOrder: Value(await repo.nextSortOrder(tripId, _day)),
          ),
        );
        final group = (await items()).first.groupId;
        expect(group, isNotNull);
        final saved = await openInPlanner();
        final planner = container.read(tourPlannerProvider(saved).notifier);

        // Without the ski descent: the tour now ends on the summit.
        planner.removeWaypoint(4);
        final newIds = await planner.save(tripId: tripId, date: _day);

        // The drive, the walk and the summit are the rows they were; the
        // descent is gone.
        expect(newIds, ids.take(3));
        final after = await items();
        expect(after.map((i) => i.id), [...ids.take(3), dinner]);
        expect(after.take(3).map((i) => i.groupId).toSet(), {group});
        expect(
          after.take(3).map((i) => decodeRoutePlan(i.routePlan)!.tour).toSet(),
          {'t1'},
        );
        // Each routed leg holds one computed line again, with its heights.
        final tracks = await db.select(db.tracks).get();
        expect(tracks.map((t) => t.itemId), [ids[0], ids[1]]);
        expect(tracks.every((t) => t.elevations != null), isTrue);
        expect(engine.asked, isEmpty, reason: 'nothing new was routed');
      },
    );

    test('a kept entry keeps what was hung on it', () async {
      final ids = await saveTour(startMinutes: 8 * 60);
      // A note and an actual time on the walk, a recording beside its route,
      // a cost on it, and a note on the summit.
      await (db.update(
        db.itineraryItems,
      )..where((i) => i.id.equals(ids[1]))).write(
        const ItineraryItemsCompanion(
          notes: Value('Icy above the hut'),
          actualStartMinutes: Value(9 * 60),
        ),
      );
      await (db.update(db.itineraryItems)..where((i) => i.id.equals(ids[2])))
          .write(const ItineraryItemsCompanion(notes: Value('Cairn')));
      await db.trackDao.addTracks(ids[1], [
        (points: const [_carPark, _summit], name: 'walked'),
      ], source: TrackSource.recorded);
      await db
          .into(db.costs)
          .insert(
            CostsCompanion.insert(
              itemId: Value(ids[1]),
              amountMinor: 500,
              currency: (await db.select(db.currencies).get()).first.id,
              reason: 'Toll',
            ),
          );
      final saved = await openInPlanner();
      final planner = container.read(tourPlannerProvider(saved).notifier);

      // The bend is moved: the walk is still the walk.
      planner.moveWaypoint(2, const LatLng(47.16, 11.02));
      await Future<void>.delayed(Duration.zero);
      await planner.save(tripId: tripId, date: _day);

      final walk = (await items()).firstWhere((i) => i.id == ids[1]);
      expect(walk.notes, 'Icy above the hut');
      expect(walk.actualStartMinutes, 9 * 60);
      // No start time given: the planned times stay as they were.
      expect(walk.startMinutes, 8 * 60 + 45);
      // The new route through the moved bend replaced the old one; the
      // recording stays beside it.
      final waypoints = decodeRoutePlan(walk.routePlan)!.waypoints;
      expect(waypoints[1].lat, 47.16);
      final tracks = await (db.select(
        db.tracks,
      )..where((t) => t.itemId.equals(ids[1]))).get();
      expect(
        tracks.map((t) => t.source).toList()..sort((a, b) => a.index - b.index),
        [TrackSource.recorded, TrackSource.routed],
      );
      expect((await items()).firstWhere((i) => i.id == ids[2]).notes, 'Cairn');
      expect((await db.select(db.costs).getSingle()).itemId, ids[1]);
    });

    test(
      'a line drawn by hand is stored as drawn, and redrawn on save',
      () async {
        final ids = await saveTour();
        final saved = await openInPlanner();
        final planner = container.read(tourPlannerProvider(saved).notifier);

        // A bend in the ski descent: three points, so a line of its own.
        planner.insertWaypoint(3, const LatLng(47.15, 11.02));
        await planner.save(tripId: tripId, date: _day);

        final lines = await (db.select(
          db.tracks,
        )..where((t) => t.itemId.equals(ids[3]))).get();
        expect(lines.single.source, TrackSource.drawn);
        expect(decodeTrackPoints(lines.single.points), hasLength(3));

        // Saved again without the bend: the drawn line goes with it.
        final again = (await open((await items()).first))!;
        container.listen(tourPlannerProvider(again), (_, _) {});
        final second = container.read(tourPlannerProvider(again).notifier);
        second.removeWaypoint(4);
        await second.save(tripId: tripId, date: _day);
        expect(
          await (db.select(
            db.tracks,
          )..where((t) => t.itemId.equals(ids[3]))).get(),
          isEmpty,
        );
      },
    );

    test(
      'a start time given rewrites the planned times of kept entries',
      () async {
        final ids = await saveTour(startMinutes: 8 * 60);
        final saved = await openInPlanner();

        await container
            .read(tourPlannerProvider(saved).notifier)
            .save(tripId: tripId, date: _day, startMinutes: 6 * 60);

        final drive = (await items()).firstWhere((i) => i.id == ids[0]);
        expect((drive.startMinutes, drive.endMinutes), (360, 405));
      },
    );

    test('a stay taken away ends the place no longer', () async {
      await saveTour(startMinutes: 8 * 60, summitStay: 45);
      final summit = (await items())[2];
      expect(summit.endMinutes, summit.startMinutes! + 45);
      final saved = await openInPlanner();
      final planner = container.read(tourPlannerProvider(saved).notifier);

      planner.updateWaypoint(
        3,
        const TourWaypoint(_summit, name: 'Summit', isPlace: true, key: 3),
      );
      await planner.save(tripId: tripId, date: _day, startMinutes: 8 * 60);

      final again = (await items())[2];
      expect(again.id, summit.id);
      expect(again.startMinutes, summit.startMinutes);
      expect(again.endMinutes, isNull);
    });

    test(
      'a cost on an entry the tour no longer has moves to its group',
      () async {
        final ids = await saveTour();
        await db
            .into(db.costs)
            .insert(
              CostsCompanion.insert(
                itemId: Value(ids.last),
                amountMinor: 1200,
                currency: (await db.select(db.currencies).get()).first.id,
                reason: 'Lift pass',
              ),
            );
        final saved = await openInPlanner();
        final planner = container.read(tourPlannerProvider(saved).notifier);

        planner.removeWaypoint(4);
        await planner.save(tripId: tripId, date: _day);

        final cost = await db.select(db.costs).getSingle();
        expect(cost.amountMinor, 1200);
        expect(cost.itemId, isNull, reason: 'moved onto the group');
        expect(cost.groupId, (await items()).first.groupId);
      },
    );

    test(
      'a point added at the end is a new entry, and what follows moves down',
      () async {
        final ids = await saveTour();
        final dinner = await repo.addItem(
          ItineraryItemsCompanion.insert(
            tripId: tripId,
            date: _day,
            kind: ItemKind.place,
            title: const Value('Dinner'),
            sortOrder: Value(await repo.nextSortOrder(tripId, _day)),
          ),
        );
        final saved = await openInPlanner();
        final planner = container.read(tourPlannerProvider(saved).notifier);

        planner
          ..selectMode(const RoutedMode(RouteProfile.car))
          ..addWaypoint(_home);
        await Future<void>.delayed(Duration.zero);
        final newIds = await planner.save(tripId: tripId, date: _day);

        expect(newIds!.take(4), ids, reason: 'the four that were there stay');
        expect(newIds, hasLength(5));
        final after = await items();
        expect(after.map((i) => i.id), [...newIds, dinner]);
        expect(after[4].kind, ItemKind.transport);
        expect(after[4].groupId, after.first.groupId);
      },
    );

    test('a route of one leg that grows gets a group of its own', () async {
      final legIds = await repo.insertJourney(
        tripId,
        tourToItems(
          [
            TourLeg(
              from: const TourWaypoint(_home),
              to: const TourWaypoint(_carPark),
              mode: _car,
              path: _answer(const [_home, _carPark], minutes: 10),
              waypoints: const [TourWaypoint(_home), TourWaypoint(_carPark)],
            ),
          ],
          tripId: tripId,
          date: _day,
          resolveMode: (_) => null,
          tourId: 'solo',
        ).items,
        shapes: [null],
      );
      expect((await items()).single.groupId, isNull);
      final saved = (await open((await items()).single))!;
      engine = _CountingEngine();
      container = ProviderContainer(
        overrides: [
          routeEngineProvider.overrideWithValue(engine),
          noTerrainHeights,
          noRememberedPaces,
          databaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);
      container.listen(tourPlannerProvider(saved), (_, _) {});
      final planner = container.read(tourPlannerProvider(saved).notifier);
      await Future<void>.delayed(Duration.zero);

      planner
        ..updateWaypoint(
          1,
          TourWaypoint(
            _carPark,
            name: 'Car park',
            key: saved.tour.waypoints[1].key,
          ),
        )
        ..selectMode(_foot)
        ..addWaypoint(_summit);
      await Future<void>.delayed(Duration.zero);
      final ids = await planner.save(tripId: tripId, date: _day);

      expect(ids!.first, legIds.single);
      final group = (await items()).map((i) => i.groupId).toSet();
      expect(group, hasLength(1));
      expect(group.single, isNotNull);
    });

    test(
      'a file on an entry the route no longer has moves to its group',
      () async {
        final ids = await saveTour();
        await db.attachmentDao.addAttachment(
          PreparedAttachment(
            kind: AttachmentKind.document,
            mimeType: 'application/pdf',
            bytes: Uint8List.fromList(List.filled(16, 7)),
            name: 'lift-pass.pdf',
          ),
          itemId: ids.last,
        );
        final saved = await openInPlanner();
        final planner = container.read(tourPlannerProvider(saved).notifier);

        planner.removeWaypoint(4);
        await planner.save(tripId: tripId, date: _day);

        final group = (await items()).first.groupId!;
        final files = await db.attachmentDao
            .watchAttachmentsForGroup(group)
            .first;
        expect(files.single.name, 'lift-pass.pdf');
      },
    );

    test('a route of one leg that becomes another keeps its files', () async {
      // A single leg, so no group to move a file to.
      final ids = await repo.insertJourney(
        tripId,
        tourToItems(
          [
            TourLeg(
              from: const TourWaypoint(_home),
              to: const TourWaypoint(_carPark),
              mode: const StraightMode(),
              path: straightPath(const [_home, _carPark]),
              waypoints: const [TourWaypoint(_home), TourWaypoint(_carPark)],
            ),
          ],
          tripId: tripId,
          date: _day,
          resolveMode: (_) => null,
          tourId: 'solo',
        ).items,
      );
      await db.attachmentDao.addAttachment(
        PreparedAttachment(
          kind: AttachmentKind.document,
          mimeType: 'application/pdf',
          bytes: Uint8List.fromList(List.filled(16, 7)),
          name: 'map.pdf',
        ),
        itemId: ids.single,
      );
      final saved = (await open((await items()).single))!;
      engine = _CountingEngine();
      container = ProviderContainer(
        overrides: [
          routeEngineProvider.overrideWithValue(engine),
          noTerrainHeights,
          noRememberedPaces,
          databaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);
      container.listen(tourPlannerProvider(saved), (_, _) {});
      final planner = container.read(tourPlannerProvider(saved).notifier);

      // Started somewhere else: a leg that is not the old one.
      planner
        ..removeWaypoint(0)
        ..selectMode(const StraightMode())
        ..addWaypoint(_summit);
      final newIds = await planner.save(tripId: tripId, date: _day);

      expect(newIds!.single, isNot(ids.single));
      final files = await db.attachmentDao
          .watchAttachmentsForItem(newIds.single)
          .first;
      expect(files.single.name, 'map.pdf');
    });

    test('a straight leg saved with heights is opened with them', () async {
      final line = densify(const [_carPark, _summit]);
      final withHeights = RoutedPath.measured(
        points: line,
        elevations: [for (var i = 0; i < line.length; i++) 900.0 + i],
        lengthMeters: lineLength(const [_carPark, _summit]),
      );
      final plain = Tour(
        waypoints: const [TourWaypoint(_carPark), TourWaypoint(_summit)],
        modes: const [StraightMode()],
      );
      Future<SavedTour> saveAndOpen(RoutedPath? path) async {
        await (db.delete(db.itineraryItems)).go();
        final mapped = tourToItems(
          tourEntries(plain, {0: ?path})!,
          tripId: tripId,
          date: _day,
          resolveMode: (_) => null,
          tourId: 'line',
        );
        await repo.insertJourney(
          tripId,
          mapped.items,
          shapes: mapped.shapes,
          elevations: mapped.elevations,
        );
        return (await open((await items()).single))!;
      }

      final saved = await saveAndOpen(withHeights);
      final key = lineRunKey(saved.tour, tourRuns(saved.tour).single)!;
      expect(saved.paths[key]!.elevations, hasLength(line.length));
      expect(saved.paths[key]!.points.length, line.length);

      // Saved before its heights came: nothing kept, so the planner asks.
      final bare = await saveAndOpen(null);
      expect(bare.paths, isEmpty);
    });

    test('a straight leg keeps the mode given to its entry', () async {
      final ids = await repo.insertJourney(
        tripId,
        tourToItems(
          [
            TourLeg(
              from: const TourWaypoint(_carPark),
              to: const TourWaypoint(_summit),
              mode: const StraightMode(),
              path: straightPath(const [_carPark, _summit]),
              waypoints: const [TourWaypoint(_carPark), TourWaypoint(_summit)],
            ),
          ],
          tripId: tripId,
          date: _day,
          resolveMode: (_) => fail('a straight line resolves no mode'),
          tourId: 'tour',
        ).items,
      );
      expect((await items()).single.mode, isNull);
      final ski = (await repo.transportModes())
          .firstWhere((mode) => mode.builtinKey == 'ski')
          .id;
      // Set in the entry form: it was a ski tour.
      await (db.update(db.itineraryItems)
            ..where((i) => i.id.equals(ids.single)))
          .write(ItineraryItemsCompanion(mode: Value(ski)));
      final saved = (await open((await items()).single))!;
      container = ProviderContainer(
        overrides: [
          databaseProvider.overrideWithValue(db),
          noTerrainHeights,
          noRememberedPaces,
        ],
      );
      addTearDown(container.dispose);
      container.listen(tourPlannerProvider(saved), (_, _) {});

      final newIds = await container
          .read(tourPlannerProvider(saved).notifier)
          .save(tripId: tripId, date: _day);

      expect(newIds, ids);
      expect((await items()).single.mode, ski);
    });

    test('rewriting entries that are not there is refused', () async {
      await expectLater(
        repo.rewriteRoute(
          tripId,
          oldIds: const [999],
          entries: [
            (
              keepId: null,
              row: ItineraryItemsCompanion.insert(
                tripId: tripId,
                date: _day,
                kind: ItemKind.transport,
              ),
            ),
          ],
        ),
        throwsArgumentError,
      );
    });

    test(
      'a name changed in the entry form is what the planner shows',
      () async {
        final ids = await saveTour();
        await (db.update(
          db.itineraryItems,
        )..where((i) => i.id.equals(ids[2]))).write(
          const ItineraryItemsCompanion(
            location: Value('Gipfelkreuz'),
            title: Value('Brotzeit'),
          ),
        );
        await (db.update(db.itineraryItems)..where((i) => i.id.equals(ids[0])))
            .write(const ItineraryItemsCompanion(fromLocation: Value('Hotel')));

        final saved = (await open((await items()).first))!;

        expect(saved.tour.waypoints.first.name, 'Hotel');
        expect(saved.tour.waypoints[3].name, 'Gipfelkreuz');
      },
    );

    test('a place keeps the title of its note', () async {
      final ids = await saveTour();
      await (db.update(db.itineraryItems)..where((i) => i.id.equals(ids[2])))
          .write(const ItineraryItemsCompanion(title: Value('Brotzeit')));

      final saved = await openInPlanner();
      await container
          .read(tourPlannerProvider(saved).notifier)
          .save(tripId: tripId, date: _day);

      final summit = (await items()).firstWhere((i) => i.id == ids[2]);
      expect((summit.location, summit.title), ('Summit', 'Brotzeit'));
    });

    for (final startMinutes in [null, 7 * 60]) {
      test('a name saved as the title moves to the place '
          '(start: $startMinutes)', () async {
        final ids = await saveTour();
        await (db.update(
          db.itineraryItems,
        )..where((i) => i.id.equals(ids[2]))).write(
          const ItineraryItemsCompanion(
            location: Value(null),
            title: Value('Summit'),
          ),
        );

        final saved = await openInPlanner();
        expect(saved.tour.waypoints[3].name, 'Summit');
        await container
            .read(tourPlannerProvider(saved).notifier)
            .save(tripId: tripId, date: _day, startMinutes: startMinutes);

        final summit = (await items()).firstWhere((i) => i.id == ids[2]);
        expect((summit.location, summit.title), ('Summit', null));
      });
    }

    test('the saved tour can be opened again afterwards', () async {
      await saveTour();
      final saved = await openInPlanner();
      await container
          .read(tourPlannerProvider(saved).notifier)
          .save(tripId: tripId, date: _day, startMinutes: 7 * 60);

      final again = (await open((await items()).last))!;

      expect(again.itemIds, hasLength(4));
      expect(again.startMinutes, 420);
      expect(again.tour.modes, _tour.modes);
    });
  });

  test('an entry is routed the way it is traveled, if the planner can', () {
    expect(plannerModeForEntry(null), _foot);
    expect(plannerModeForEntry(TransportMode.walk), _foot);
    expect(
      plannerModeForEntry(TransportMode.bike),
      const RoutedMode(RouteProfile.bike),
    );
    expect(plannerModeForEntry(TransportMode.car), _car);
    expect(plannerModeForEntry(TransportMode.ski), isA<SkiMode>());
    for (final timetabled in [
      TransportMode.train,
      TransportMode.bus,
      TransportMode.flight,
      TransportMode.gondola,
    ]) {
      expect(plannerModeForEntry(timetabled), isNull, reason: '$timetabled');
    }
  });

  test('an entry starts its tour from the ends it has a position for', () {
    SavedTour of({LatLng? from, LatLng? to}) => entryAsSavedTour(
      itemId: 9,
      groupId: null,
      tourId: 't',
      mode: _foot,
      from: from,
      fromName: 'A',
      to: to,
      toName: 'B',
    );

    final both = of(from: _carPark, to: _summit).tour;
    expect(
      [for (final w in both.waypoints) (w.key, w.name)],
      [(0, 'A'), (1, 'B')],
    );
    expect(both.modes, [_foot]);
    // The end alone would be a start, so it waits to be set.
    expect(of(to: _summit).tour.waypoints, isEmpty);
    expect(of(from: _carPark).tour.waypoints.single.key, 0);
    expect(of().legItems, {(0, 1): 9});
  });

  group('an entry typed in by hand, given its route', () {
    late _CountingEngine engine;
    late ProviderContainer container;

    /// A walk typed into the day: names, a note and a toll, and the ends'
    /// positions where [placed].
    Future<int> typeWalk({bool placed = true}) async {
      final id = await db.itineraryDao.addItem(
        ItineraryItemsCompanion.insert(
          tripId: tripId,
          date: _day,
          kind: ItemKind.transport,
          fromLocation: const Value('Car park'),
          toLocation: const Value('Summit'),
          notes: const Value('Bring water'),
          startMinutes: const Value(9 * 60),
          fromLat: Value(placed ? _carPark.latitude : null),
          fromLon: Value(placed ? _carPark.longitude : null),
          toLat: Value(placed ? _summit.latitude : null),
          toLon: Value(placed ? _summit.longitude : null),
        ),
      );
      await db
          .into(db.costs)
          .insert(
            CostsCompanion.insert(
              itemId: Value(id),
              amountMinor: 500,
              currency: (await db.select(db.currencies).get()).first.id,
              reason: 'Parking',
            ),
          );
      return id;
    }

    TourPlannerController openOn(SavedTour saved) {
      engine = _CountingEngine();
      container = ProviderContainer(
        overrides: [
          routeEngineProvider.overrideWithValue(engine),
          noTerrainHeights,
          noRememberedPaces,
          databaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);
      container.listen(tourPlannerProvider(saved), (_, _) {});
      return container.read(tourPlannerProvider(saved).notifier);
    }

    SavedTour entryTour(int id, {bool placed = true}) => entryAsSavedTour(
      itemId: id,
      groupId: null,
      tourId: 'typed',
      mode: _foot,
      from: placed ? _carPark : null,
      fromName: 'Car park',
      to: placed ? _summit : null,
      toName: 'Summit',
      startMinutes: 9 * 60,
    );

    test(
      'keeps the entry, its note and its cost, and gives it the line',
      () async {
        final id = await typeWalk();
        final saved = entryTour(id);
        final planner = openOn(saved);
        await Future<void>.delayed(Duration.zero);
        // Its ends are known, so the way between them is asked for at once.
        expect(engine.asked.single.$1, [_carPark, _summit]);

        final ids = await planner.save(
          tripId: tripId,
          date: _day,
          startMinutes: 9 * 60,
        );

        expect(ids, [id]);
        final row = (await items()).single;
        expect(row.notes, 'Bring water');
        expect((row.fromLocation, row.toLocation), ('Car park', 'Summit'));
        expect(decodeRoutePlan(row.routePlan)!.isLeg, isTrue);
        // Timed from its start by the route.
        expect(row.startMinutes, 9 * 60);
        expect(row.endMinutes, greaterThan(9 * 60));
        expect(await db.select(db.costs).get(), hasLength(1));
        expect((await db.select(db.costs).getSingle()).itemId, id);
        expect(
          (await db.select(db.tracks).get()).single.source,
          TrackSource.routed,
        );
      },
    );

    test('without positions, the first points set are its ends', () async {
      final id = await typeWalk(placed: false);
      final saved = entryTour(id, placed: false);
      final planner = openOn(saved);
      final state = container.read(tourPlannerProvider(saved));
      expect(state.tour.waypoints, isEmpty);
      expect(state.nextAdoptedName, 'Car park');

      planner.addWaypoint(_carPark);
      expect(
        container.read(tourPlannerProvider(saved)).nextAdoptedName,
        'Summit',
      );
      planner.addWaypoint(_summit);
      await Future<void>.delayed(Duration.zero);
      final waypoints = container
          .read(tourPlannerProvider(saved))
          .tour
          .waypoints;
      expect(
        [for (final w in waypoints) (w.key, w.name)],
        [(0, 'Car park'), (1, 'Summit')],
      );
      expect(
        container.read(tourPlannerProvider(saved)).nextAdoptedName,
        isNull,
      );

      final ids = await planner.save(tripId: tripId, date: _day);

      expect(ids, [id]);
      expect((await items()).single.notes, 'Bring water');
    });

    test(
      'grown into several legs, the first keeps it and a group holds all',
      () async {
        final id = await typeWalk();
        final saved = entryTour(id);
        final planner = openOn(saved);
        await Future<void>.delayed(Duration.zero);

        planner
          ..selectMode(_car)
          ..addWaypoint(_home);
        await Future<void>.delayed(Duration.zero);
        final ids = await planner.save(tripId: tripId, date: _day);

        expect(ids, hasLength(2));
        expect(ids!.first, id);
        final rows = await items();
        expect(rows.map((r) => r.groupId).toSet(), hasLength(1));
        expect(rows.first.groupId, isNotNull);
      },
    );
  });

  group('a leg of an ungrouped tour', () {
    Future<List<int>> saveUngrouped() async {
      final ids = await saveTour();
      await repo.dissolveGroup((await items()).first.groupId!);
      return ids;
    }

    Future<SavedTour> openAlone(int id) async {
      final leg = (await items()).firstWhere((i) => i.id == id);
      return (await loadSavedRoute(repo, leg, alone: true))!.tour;
    }

    Future<List<int>?> saveAgain(SavedTour saved) async {
      final container = ProviderContainer(
        overrides: [
          routeEngineProvider.overrideWithValue(_CountingEngine()),
          noTerrainHeights,
          noRememberedPaces,
          databaseProvider.overrideWithValue(db),
        ],
      );
      addTearDown(container.dispose);
      container.listen(tourPlannerProvider(saved), (_, _) {});
      await Future<void>.delayed(Duration.zero);
      return container
          .read(tourPlannerProvider(saved).notifier)
          .save(tripId: tripId, date: _day);
    }

    test('opens and saves as that leg only', () async {
      final ids = await saveUngrouped();

      // The walk ends on the summit, which is an entry of its own, and the
      // descent starts there: neither may write the summit a second time.
      for (final id in [ids[0], ids[1], ids[3]]) {
        final saved = await openAlone(id);
        expect(saved.itemIds, [id]);
        expect(saved.tour.waypoints.any((w) => w.isPlace), isFalse);
        expect(await saveAgain(saved), [id]);
      }

      final after = await items();
      expect(after.map((i) => i.id), ids);
      expect(after.map((i) => i.groupId).toSet(), {null});
    });

    test('grouped again after it was saved alone, keeps its place', () async {
      final ids = await saveUngrouped();
      await saveAgain(await openAlone(ids[1]));

      final saved = (await open((await items()).first))!;

      expect(saved.itemIds, ids);
      expect(saved.placeItems, {3: ids[2]});
      expect(await saveAgain(saved), ids);
    });

    test('a place taken out of the group is not added again', () async {
      final ids = await saveTour();
      await repo.removeFromGroup(ids[2]);

      final saved = (await open((await items()).first))!;
      expect(saved.itemIds, [ids[0], ids[1], ids[3]]);
      expect(saved.placeItems, isEmpty);
      expect(await saveAgain(saved), [ids[0], ids[1], ids[3]]);

      final after = await items();
      expect(after.map((i) => i.id).toSet(), ids.toSet());
      expect(after.firstWhere((i) => i.id == ids[2]).groupId, isNull);
    });

    test('a deleted place does not come back', () async {
      final ids = await saveTour();
      await repo.deleteItem(ids[2]);

      final saved = (await open((await items()).first))!;
      expect(await saveAgain(saved), [ids[0], ids[1], ids[3]]);
      expect(await items(), hasLength(3));
    });

    test('legs that would become one without their place part there', () async {
      // Two walks that meet at a place without a name.
      const there = TourWaypoint(_carPark, isPlace: true);
      final mapped = tourToItems(
        tourEntries(
          Tour(
            waypoints: const [
              TourWaypoint(_home),
              there,
              TourWaypoint(_summit),
            ],
            modes: const [_foot, _foot],
          ),
          {
            0: _answer(const [_home, _carPark], minutes: 20),
            1: _answer(const [_carPark, _summit], minutes: 60),
          },
        )!,
        tripId: tripId,
        date: _day,
        resolveMode: (_) => null,
        tourId: 'walks',
      );
      final ids = await repo.insertJourney(
        tripId,
        mapped.items,
        shapes: mapped.shapes,
        elevations: mapped.elevations,
      );
      expect(routeStretches(await items()), hasLength(1));

      await repo.removeFromGroup(ids[1]);
      final run = [
        for (final item in await items())
          if (item.groupId != null) item,
      ];
      expect(routeStretches(run).map((s) => s.map((i) => i.id)), [
        [ids[0]],
        [ids[2]],
      ]);

      // With a name the point ends a leg by itself.
      await (db.update(db.itineraryItems)..where((i) => i.id.equals(ids[0])))
          .write(const ItineraryItemsCompanion(toLocation: Value('Hut')));
      final named = [
        for (final item in await items())
          if (item.groupId != null) item,
      ];
      expect(routeStretches(named), hasLength(1));
      expect(await saveAgain((await open(named.first))!), [ids[0], ids[2]]);
    });
  });

  group('a decision inside the tour\'s run', () {
    // The tour with a choice where the summit is: the walk still ends where
    // the descent starts, but the summit now stands in an option.
    Future<({List<int> ids, int setId})> decideSummit() async {
      final ids = await saveTour();
      final setId = await db.alternativeDao.createSetInRun([ids[2]]);
      return (ids: ids, setId: setId);
    }

    test('ends the stretch the planner opens on', () async {
      final (:ids, setId: _) = await decideSummit();
      final all = await items();
      final sets = (await repo.alternativeSetsFor(tripId)).values.toList();
      final drive = all.firstWhere((i) => i.id == ids.first);
      final descent = all.firstWhere((i) => i.id == ids.last);

      // Without the decision the walk and the descent read as one stretch.
      expect(tourItemsAround(all, drive).map((i) => i.id), [
        ids[0],
        ids[1],
        ids[3],
      ]);
      expect(
        tourItemsAround(all, drive, sets: sets).map((i) => i.id),
        ids.take(2),
      );
      expect(tourItemsAround(all, descent, sets: sets).map((i) => i.id), [
        ids[3],
      ]);
    });

    test('cuts the run\'s route in two stretches to choose from', () async {
      final (:ids, setId: _) = await decideSummit();
      final all = await items();
      final group = all.first.groupId;
      final run = [
        for (final i in all)
          if (i.groupId == group) i,
      ];
      final sets = (await repo.alternativeSetsFor(tripId)).values.toList();

      expect(
        routeStretches(
          run,
          sets: sets,
        ).map((stretch) => stretch.map((i) => i.id).toList()),
        [
          ids.take(2).toList(),
          [ids[3]],
        ],
      );
      expect(routeStretches(run), hasLength(1));
    });

    test('a new tour into an option opens on the gap it fills', () async {
      final (:ids, setId: _) = await decideSummit();
      final all = await items();
      final walk = all.firstWhere((i) => i.id == ids[1]);
      final descent = all.firstWhere((i) => i.id == ids[3]);

      final tour = newTourBetween(
        before: all.firstWhere((i) => i.id == ids[0]),
        after: descent,
        tourId: 'gap',
      )!;
      expect(tour.isNew, isTrue);
      expect(tour.tour.waypoints.map((w) => (w.position, w.name)), [
        (_carPark, 'Car park'),
        (_summit, 'Summit'),
      ]);
      expect(tour.tour.modes, [_car], reason: 'as the drive was planned');

      final last = newTourBetween(before: walk, after: null, tourId: 'gap')!;
      expect(last.tour.waypoints.single.position, _summit);
      expect(last.tour.modes, isEmpty);
      expect(last.nextMode, _foot);
    });

    test('a new tour has no start without a position before it', () async {
      final typed = await db.itineraryDao.addItem(
        ItineraryItemsCompanion.insert(
          tripId: tripId,
          date: _day,
          kind: ItemKind.transport,
          toLocation: const Value('Hut'),
        ),
      );
      final before = (await items()).firstWhere((i) => i.id == typed);

      expect(
        newTourBetween(before: before, after: null, tourId: 'gap'),
        isNull,
      );
      expect(
        newTourBetween(before: null, after: before, tourId: 'gap'),
        isNull,
      );
    });

    test(
      'saving it adds its entries to the option and keeps the rest',
      () async {
        final (:ids, :setId) = await decideSummit();
        final all = await items();
        final empty = (await db.select(db.alternatives).get()).firstWhere(
          (a) => a.setId == setId && !a.chosen,
        );
        final saved = newTourBetween(
          before: all.firstWhere((i) => i.id == ids[1]),
          after: all.firstWhere((i) => i.id == ids[3]),
          tourId: 'gap',
        )!;
        final engine = _CountingEngine();
        final container = ProviderContainer(
          overrides: [
            routeEngineProvider.overrideWithValue(engine),
            noTerrainHeights,
            noRememberedPaces,
            databaseProvider.overrideWithValue(db),
          ],
        );
        addTearDown(container.dispose);
        container.listen(tourPlannerProvider(saved), (_, _) {});
        final planner = container.read(tourPlannerProvider(saved).notifier);
        // The section between the two ends is asked about once it stands.
        await Future<void>.delayed(Duration.zero);
        await Future<void>.delayed(Duration.zero);
        expect(engine.asked, hasLength(1));

        final newIds = (await planner.save(
          tripId: tripId,
          date: _day,
          alternativeId: empty.id,
        ))!;

        final after = await items();
        expect(after.map((i) => i.id), containsAll(ids));
        final added = after.where((i) => newIds.contains(i.id)).toList();
        expect(added, isNotEmpty);
        expect(added.map((i) => i.alternativeId).toSet(), {empty.id});
        expect(added.map((i) => i.groupId).toSet(), {null});
      },
    );
  });

  group('keptEntryIds', () {
    // A saved walk from 0 over the hut (1, a place) to 2: legs (0, 1) and
    // (1, 2) and the hut's place entry. A waypoint without a name or a place
    // mark only shapes a leg, so the cases below name what must end one.
    SavedTour saved() => SavedTour(
      tourId: 't1',
      itemIds: const [10, 11, 12],
      groupId: 5,
      tour: Tour(
        waypoints: const [
          TourWaypoint(_home, key: 0),
          TourWaypoint(_carPark, name: 'Hut', isPlace: true, key: 1),
          TourWaypoint(_summit, key: 2),
        ],
        modes: const [_foot, _foot],
      ),
      paths: const {},
      legItems: const {(0, 1): 10, (1, 2): 12},
      placeItems: const {1: 11},
    );

    List<int?> kept(List<TourWaypoint> waypoints, List<SectionMode> modes) =>
        keptEntryIds(
          tourEntries(Tour(waypoints: waypoints, modes: modes), const {})!,
          saved(),
        );

    // Straight sections, so the entries need no router.
    const walk = StraightMode(TransportMode.walk);

    test('an unchanged tour keeps every entry', () {
      expect(
        kept(
          const [
            TourWaypoint(_home, key: 0),
            TourWaypoint(_carPark, name: 'Hut', isPlace: true, key: 1),
            TourWaypoint(_summit, key: 2),
          ],
          const [walk, walk],
        ),
        [10, 11, 12],
      );
    });

    test('a moved and renamed place is the same place', () {
      expect(
        kept(
          const [
            TourWaypoint(_home, key: 0),
            TourWaypoint(_bend, name: 'Upper hut', isPlace: true, key: 1),
            TourWaypoint(_summit, key: 2),
          ],
          const [walk, walk],
        ),
        [10, 11, 12],
      );
    });

    test('a leg split at a new point keeps its row for the first half', () {
      expect(
        kept(
          const [
            TourWaypoint(_home, key: 0),
            TourWaypoint(_carPark, name: 'Hut', isPlace: true, key: 1),
            TourWaypoint(_bend, name: 'Spring'),
            TourWaypoint(_summit, key: 2),
          ],
          const [walk, walk, walk],
        ),
        [10, 11, 12, null],
      );
    });

    test('a reorder keeps the places but not the legs it rearranged', () {
      expect(
        kept(
          const [
            TourWaypoint(_home, key: 0),
            TourWaypoint(_summit, name: 'Summit', key: 2),
            TourWaypoint(_carPark, name: 'Hut', isPlace: true, key: 1),
          ],
          const [walk, walk],
        ),
        [null, null, 11],
      );
    });

    test('points set since are new, and a removed place is not kept', () {
      expect(
        kept(
          const [
            TourWaypoint(_home, key: 0),
            TourWaypoint(_carPark, name: 'Hut', key: 1),
            TourWaypoint(_summit, name: 'Summit', key: 2),
            TourWaypoint(_bend),
          ],
          const [walk, walk, walk],
        ),
        [10, 12, null],
      );
    });
  });
}
