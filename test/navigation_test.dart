import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/features/route_planner/domain/navigation.dart';
import 'package:travelplanner/features/route_planner/domain/pace.dart';
import 'package:travelplanner/features/route_planner/domain/route_progress.dart';
import 'package:travelplanner/features/route_planner/domain/route_turn.dart';

/// A point [meters] north of 47° N, 11° E.
LatLng _north(double meters) => LatLng(47 + meters / 110574, 11);

/// A point [meters] north and [east] meters east of 47° N, 11° E.
LatLng _at(double meters, double east) =>
    LatLng(47 + meters / 110574, 11 + east / (111320 * 0.6819983600624985));

void main() {
  group('NavRoute', () {
    test('joins its legs, measures them, and ends on the arrival', () {
      final route = NavRoute([
        NavLeg(
          points: [_north(0), _north(100), _north(200)],
          turns: const [RouteTurn(1, TurnKind.left)],
        ),
        NavLeg(
          points: [_north(200), _north(300)],
          turns: const [RouteTurn(0, TurnKind.right)],
        ),
      ]);

      expect(route.points, hasLength(4));
      expect(route.length, closeTo(300, 0.5));
      expect(route.cues.map((cue) => cue.runtimeType), [
        TurnCue,
        TurnCue,
        ArriveCue,
      ]);
      final [left, right, _] = route.cues;
      expect((left as TurnCue).kind, TurnKind.left);
      expect(left.along, closeTo(100, 0.5));
      // A turn at a leg's first point is where the legs meet.
      expect((right as TurnCue).kind, TurnKind.right);
      expect(right.along, closeTo(200, 0.5));
    });

    test('says no "straight on", and knows how each leg is traveled', () {
      final route = NavRoute([
        NavLeg(
          points: [_north(0), _north(100), _north(200)],
          turns: const [RouteTurn(1, TurnKind.straight)],
        ),
        NavLeg(points: [_north(200), _north(300)], mode: NavMode.bike),
      ]);

      expect(route.cues.single, isA<ArriveCue>());
      expect(route.modeAt(150), NavMode.foot);
      expect(route.modeAt(route.along[2]), NavMode.bike, reason: 'its start');
      expect(route.modeAt(250), NavMode.bike);
    });

    test('a cue is said ahead by the time it is away, not the meters', () {
      expect(NavMode.foot.nowMeters, 10);
      expect(NavMode.car.nowMeters, 42);
    });

    test('a ski run\'s legs say what to ride and what to ski down', () {
      final route = NavRoute([
        NavLeg(
          points: [_north(0), _north(500)],
          ride: (name: 'Sonnenbahn', mode: TransportMode.chairLift),
        ),
        NavLeg(points: [_north(500), _north(1500)], descent: (name: 'Piste 1')),
      ]);

      final [ride, descent, arrive] = route.cues;
      expect((ride as RideCue).name, 'Sonnenbahn');
      expect(ride.mode, TransportMode.chairLift);
      expect(ride.along, 0);
      expect((descent as DescentCue).name, 'Piste 1');
      expect(descent.along, closeTo(500, 0.5));
      expect(arrive, isA<ArriveCue>());
    });

    test(
      'names the next cue and how far it is, a turn being made included',
      () {
        final route = NavRoute([
          NavLeg(
            points: [_north(0), _north(100), _north(200)],
            turns: const [RouteTurn(1, TurnKind.left)],
          ),
        ]);

        final ahead = route.nextCue(40)!;
        expect(ahead.cue, isA<TurnCue>());
        expect(ahead.meters, closeTo(60, 0.5));
        // Three meters past the turn: still the turn, at no distance.
        final turning = route.nextCue(103)!;
        expect(turning.cue, isA<TurnCue>());
        expect(turning.meters, 0);
        // Well past it: the arrival.
        expect(route.nextCue(150)!.cue, isA<ArriveCue>());
      },
    );
  });

  group('the plan along the route', () {
    DateTime time(int hour, [int minute = 0]) =>
        DateTime(2026, 7, 27, hour, minute);

    NavLeg leg(List<LatLng> points, [DateTime? start, DateTime? end]) => NavLeg(
      points: points,
      plan: start == null
          ? null
          : PlannedStretch(
              points: points,
              effort: effortAlong(null, points, null),
              start: start,
              end: end!,
            ),
    );

    void expectMinutes(Duration? actual, num minutes) =>
        expect(actual!.inSeconds / 60, closeTo(minutes, 0.2));

    test('the time left is the plan\'s from there, however late', () {
      // 1 km out and the same way back, from 9 to 11.
      final route = NavRoute([
        leg([_north(0), _north(500), _north(1000)], time(9), time(10)),
        leg([_north(1000), _north(500), _north(0)], time(10), time(11)),
      ]);

      expect(route.plannedStart, time(9));
      for (final now in [time(8), time(9, 30), time(10, 30), time(15)]) {
        expectMinutes(route.timeLeft(0, now), 120);
        expectMinutes(route.timeLeft(500, now), 90);
        expectMinutes(route.timeLeft(1500, now), 30);
        expectMinutes(route.timeLeft(route.length, now), 0);
      }
    });

    test('at a stay any time of it is on plan, and the rest of it is left', () {
      final route = NavRoute([
        leg([_north(0), _north(1000)], time(9), time(10)),
        leg([_north(1000), _north(2000)], time(11), time(12)),
      ]);

      // On the way there the whole stay is still to come.
      expectMinutes(route.timeLeft(500, time(9, 30)), 150);
      // Either side of the place, where a reading may lie.
      for (final at in <double>[990, 1010]) {
        expect(route.plannedAt(at, time(9, 50)), time(10));
        expect(route.plannedAt(at, time(10, 20)), time(10, 20));
        expect(route.plannedAt(at, time(11, 30)), time(11));
        expectMinutes(route.timeLeft(at, time(10, 20)), 100);
      }
      expectMinutes(route.timeLeft(1500, time(11, 30)), 30);
    });

    test('is unknown on a leg without times, and where the end has none', () {
      final first = leg([_north(0), _north(1000)], time(9), time(10));
      final untimed = leg([_north(1000), _north(2000)]);
      final last = leg([_north(2000), _north(3000)], time(11), time(12));

      final ending = NavRoute([first, untimed]);
      expect(ending.plannedAt(500, time(9, 30)), isNotNull);
      expect(ending.timeLeft(500, time(9, 30)), isNull);

      final through = NavRoute([first, untimed, last]);
      expectMinutes(through.timeLeft(500, time(9, 30)), 150);
      expect(through.timeLeft(1500, time(10, 30)), isNull);

      final none = NavRoute([untimed]);
      expect(none.plannedStart, isNull);
      expect(none.timeLeft(0, time(9)), isNull);
      expect(NavRoute(const []).timeLeft(0, time(9)), isNull);
    });
  });

  group('turnArrowOf', () {
    // North for 100 m, then east.
    final route = NavRoute([
      NavLeg(points: [_north(0), _north(100), _at(100, 300)]),
    ]);

    void expectNear(LatLng point, LatLng expected) => expect(
      const Distance(
        roundResult: false,
        calculator: Haversine(),
      ).distance(point, expected),
      lessThan(0.5),
    );

    test('runs along the line, from before the turn to past it', () {
      final arrow = turnArrowOf(route, const TurnCue(100, TurnKind.right))!;

      expect(arrow, hasLength(3));
      expectNear(arrow[0], _north(100 - kTurnArrowBefore));
      expectNear(arrow[1], _north(100));
      expectNear(arrow[2], _at(100, kTurnArrowAfter));
    });

    test('is cut off at the ends of the route', () {
      final start = turnArrowOf(route, const TurnCue(5, TurnKind.left))!;
      final end = turnArrowOf(route, TurnCue(route.length, TurnKind.left))!;

      expect(start.first, route.points.first);
      expect(end.last, route.points.last);
    });

    test('goes round a roundabout as far as its exit, on either side', () {
      double reach(TurnKind kind, int exit) =>
          const Distance(calculator: Haversine()).distance(
            _north(100),
            turnArrowOf(route, TurnCue(100, kind, exit: exit))!.last,
          );

      expect(reach(TurnKind.roundabout, 3), 100);
      expect(reach(TurnKind.roundaboutLeft, -3), 100);
      expect(reach(TurnKind.roundabout, 0), 50);
    });

    test('there is none for a turn around, nor for what is no turn', () {
      expect(turnArrowOf(route, const TurnCue(100, TurnKind.uTurn)), isNull);
      expect(turnArrowOf(route, const RideCue(100)), isNull);
      expect(turnArrowOf(route, ArriveCue(route.length)), isNull);
    });
  });

  group('trackOnRoute', () {
    final straight = NavRoute([
      NavLeg(points: [_north(0), _north(1000)]),
    ]);

    test('puts a position beside the line on it', () {
      final fix = trackOnRoute(straight, _at(400, 30))!;

      expect(fix.along, closeTo(400, 1));
      expect(fix.offset, closeTo(30, 1));
    });

    test('off every line, within reach of none, is off the route', () {
      expect(trackOnRoute(straight, _at(400, 300)), isNull);
      // A poor fix reaches further.
      expect(
        trackOnRoute(straight, _at(400, 300), accuracyMeters: 200),
        isNotNull,
      );
    });

    test('out and back on one path follows the way it is traveled', () {
      final outAndBack = NavRoute([
        NavLeg(points: [_north(0), _north(1000), _north(0)]),
      ]);

      // At 300 m from the start: going out, then coming back.
      expect(
        trackOnRoute(outAndBack, _north(300), lastAlong: 280)!.along,
        closeTo(300, 1),
      );
      expect(
        trackOnRoute(outAndBack, _north(300), lastAlong: 1680)!.along,
        closeTo(1700, 1),
      );
    });

    test('just past a point of a straight line, past it', () {
      final line = NavRoute([
        NavLeg(points: [_north(0), _north(500), _north(1000)]),
      ]);

      // The first stretch's end lies 20 m behind, and is no pass of its own.
      final fix = trackOnRoute(line, _north(520), lastAlong: 503)!;
      expect(fix.along, closeTo(520, 1));
    });

    test('at the end of a path walked out and back, the way back', () {
      final outAndBack = NavRoute([
        NavLeg(points: [_north(0), _north(1000), _north(0)]),
      ]);

      // At the end, then a reading 2 m short of it: as near the way out as
      // the way back.
      final fix = trackOnRoute(outAndBack, _at(998, 1), lastAlong: 1000)!;
      expect(fix.along, closeTo(1002, 1));
    });

    test('past a bend, the stretch after it, not the bend', () {
      // North 500 m, then east: last seen before the bend, now 100 m past it.
      final bend = NavRoute([
        NavLeg(points: [_north(0), _north(500), _at(500, 600)]),
      ]);

      final fix = trackOnRoute(bend, _at(500, 100), lastAlong: 300)!;

      expect(fix.along, closeTo(600, 1));
      expect(fix.offset, closeTo(0, 1));
    });

    test('a stretch far beside is not taken for being near on the route', () {
      // Up 500 m, 140 m across, and back down: the way down passes 140 m
      // beside the way up.
      final hairpin = NavRoute([
        NavLeg(points: [_north(0), _north(500), _at(500, 140), _at(0, 140)]),
      ]);

      // On the way up at 300 m, having been at 280 m: not the way down, 140 m
      // off, though its point there lies only some 500 m on.
      final fix = trackOnRoute(hairpin, _at(300, 5), lastAlong: 280)!;
      expect(fix.along, closeTo(300, 1));
    });
  });
  group('NavFollower', () {
    final straight = NavRoute([
      NavLeg(points: [_north(0), _north(1000)]),
    ]);

    test('off the route after three readings off it, on after one', () {
      final follower = NavFollower()..update(straight, _north(100), 5);
      expect(follower.off, isFalse);

      // 60 m beside the way on foot: off, but not at the first reading.
      for (final meters in <double>[110, 120]) {
        follower.update(straight, _at(meters, 60), 5);
        expect(follower.off, isFalse);
      }
      follower.update(straight, _at(130, 60), 5);
      expect(follower.off, isTrue);
      // Still put on the route, as the place to return to.
      expect(follower.along, closeTo(130, 1));

      follower.update(straight, _at(140, 10), 5);
      expect(follower.off, isFalse);
    });

    test('never on the route, off it at once', () {
      final follower = NavFollower()..update(straight, _at(100, 300), 5);
      expect(follower.off, isTrue);
      expect(follower.along, isNull);
    });

    test('how far off still counts as on depends on the way of travel', () {
      final ski = NavRoute([
        NavLeg(points: [_north(0), _north(1000)], mode: NavMode.ski),
      ]);
      final follower = NavFollower();
      for (final meters in <double>[100, 110, 120, 130]) {
        follower.update(ski, _at(meters, 60), 5);
      }
      expect(follower.off, isFalse);
    });

    test('a poor reading is not put on the route', () {
      final follower = NavFollower()..update(straight, _north(100), 5);
      follower.update(straight, _north(400), kNavAccuracyMeters + 1);

      expect(follower.poor, isTrue);
      expect(follower.fix, isNull);
      expect(follower.along, closeTo(100, 1));
    });

    test('going back along the route is the wrong way, until turned', () {
      final follower = NavFollower();
      for (final meters in <double>[100, 150, 200, 190, 180]) {
        follower.update(straight, _north(meters), 5);
      }
      expect(follower.wrongWay, isFalse, reason: 'a step back is no turn');

      follower.update(straight, _north(170), 5);
      expect(follower.wrongWay, isTrue);
      follower.update(straight, _north(150), 5);
      expect(follower.wrongWay, isTrue);

      follower.update(straight, _north(160), 5);
      expect(follower.wrongWay, isTrue, reason: 'not yet far enough');
      follower.update(straight, _north(170), 5);
      expect(follower.wrongWay, isFalse);
    });
  });
}
