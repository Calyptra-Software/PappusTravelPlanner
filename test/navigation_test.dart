import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/features/route_planner/domain/navigation.dart';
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
}
