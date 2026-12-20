import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:travelplanner/features/route_planner/domain/navigation.dart';
import 'package:travelplanner/features/route_planner/domain/navigation_announcer.dart';
import 'package:travelplanner/features/route_planner/domain/route_turn.dart';

/// A route of a kilometer due north with a point every ten meters, and [turns]
/// by their place in meters.
NavRoute _route(Map<int, TurnKind> turns, {NavMode mode = NavMode.foot}) =>
    NavRoute([
      NavLeg(
        points: [
          for (var i = 0; i <= 100; i++) LatLng(47 + i * 10 / 110574, 11),
        ],
        turns: [
          for (final MapEntry(:key, :value) in turns.entries)
            RouteTurn(key ~/ 10, value),
        ],
        mode: mode,
      ),
    ]);

/// An announcer and a clock that goes on a second with each reading.
class _Walk {
  _Walk(this.route);

  final NavRoute route;
  final announcer = NavAnnouncer();
  DateTime now = DateTime(2026, 7, 27, 9);

  /// What is said at [along], in short, or null.
  String? at(
    double along, {
    NavPlace place = NavPlace.route,
    bool wrongWay = false,
    Duration after = const Duration(seconds: 1),
  }) {
    now = now.add(after);
    final next = route.nextCue(along);
    final said = announcer.update(
      place: place,
      wrongWay: wrongWay,
      now: now,
      next: place == NavPlace.off || next == null
          ? null
          : (
              cue: next.cue,
              meters: next.meters,
              mode: route.modeAt(along),
              line: route,
            ),
    );
    String name(NavCue cue) => switch (cue) {
      TurnCue(:final kind) => kind.name,
      ArriveCue() => 'arrive',
      _ => '$cue',
    };
    return switch (said) {
      null => null,
      OffRouteAnnouncement() => 'off',
      WrongWayAnnouncement() => 'wrong way',
      CueAnnouncement(:final cue, :final ahead, :final then) => [
        if (ahead != null) '$ahead:',
        name(cue),
        if (then != null) 'then ${name(then)}',
      ].join(' '),
    };
  }

  /// Everything said on the way from [from] to [to], a meter a reading.
  List<String> walk(int from, int to) => [
    for (var i = from; i <= to; i++) ?at(i.toDouble()),
  ];
}

void main() {
  test('says each cue once ahead and once when it is due', () {
    final walk = _Walk(_route({500: TurnKind.left}));

    expect(walk.walk(0, 1000), ['50: left', 'left', '50: arrive', 'arrive']);
  });

  test('says it earlier the faster the leg is traveled', () {
    final walk = _Walk(_route({500: TurnKind.left}, mode: NavMode.car));

    expect(walk.at(50), isNull);
    expect(walk.at(90), '400: left');
    expect(walk.at(425), isNull);
    expect(walk.at(435), 'left');
  });

  test('a cue first met shortly before it is due is said only then', () {
    final walk = _Walk(_route({500: TurnKind.left}));

    expect(walk.at(475), isNull);
    expect(walk.at(486), 'left');
  });

  test('jitter back and forth repeats nothing', () {
    final walk = _Walk(_route({500: TurnKind.left}));

    expect(walk.at(451), '50: left');
    expect(walk.at(445), isNull);
    expect(walk.at(452), isNull);
    expect(walk.at(487), 'left');
    expect(walk.at(480), isNull);
    expect(walk.at(490), isNull);
  });

  test('a cue right after another is said with it, and again when due', () {
    final walk = _Walk(_route({500: TurnKind.left, 530: TurnKind.right}));

    expect(walk.walk(400, 600), ['50: left', 'left then right', 'right']);
  });

  test('a cue with time for its own announcement is not', () {
    final walk = _Walk(_route({500: TurnKind.left, 560: TurnKind.right}));

    expect(walk.walk(400, 600), ['50: left', 'left', '50: right', 'right']);
  });

  test('a missed turn is said again when it is come to again', () {
    final walk = _Walk(_route({500: TurnKind.left}));
    expect(walk.walk(400, 500), ['50: left', 'left']);

    expect(walk.at(500, place: NavPlace.off), 'off');
    expect(walk.at(490), 'left');
  });

  test('leaving the route is said once, and not again right away', () {
    final walk = _Walk(_route({}));

    expect(walk.at(100), isNull);
    expect(walk.at(100, place: NavPlace.off), 'off');
    expect(walk.at(100, place: NavPlace.off), isNull);
    expect(walk.at(100), isNull);
    expect(walk.at(100, place: NavPlace.off), isNull);
    expect(walk.at(100, place: NavPlace.off, after: kAnnouncementPause), 'off');
    expect(
      walk.at(100, place: NavPlace.off, after: kAnnouncementPause),
      isNull,
    );
  });

  test('the wrong way is said once', () {
    final walk = _Walk(_route({500: TurnKind.left}));
    expect(walk.at(455), '50: left');

    expect(walk.at(430, wrongWay: true), 'wrong way');
    expect(walk.at(425, wrongWay: true), isNull);
    expect(walk.at(440), isNull);
    expect(walk.at(490), 'left');
  });

  test('once arrived, walking on is no leaving of the route', () {
    final walk = _Walk(_route({}));
    expect(walk.walk(900, 1000), ['50: arrive', 'arrive']);

    expect(walk.at(1000, place: NavPlace.off), isNull);
    expect(walk.at(960, wrongWay: true), isNull);
  });

  test('a round trip put on its end at the start has not arrived', () {
    final walk = _Walk(_route({500: TurnKind.left}));

    expect(walk.at(995), isNull);
    expect(walk.at(990), isNull);
    // Put on its start as soon as the traveler sets off, and told all the rest.
    expect(walk.walk(20, 1000), ['50: left', 'left', '50: arrive', 'arrive']);
  });

  test('the way back says its own turns, and no arrival', () {
    final walk = _Walk(_route({500: TurnKind.left}));
    expect(walk.walk(400, 490), ['50: left', 'left']);
    expect(walk.at(490, place: NavPlace.off), 'off');

    expect(walk.at(490, place: NavPlace.wayBack), 'left');
    expect(walk.at(960, place: NavPlace.wayBack), isNull);
    expect(walk.at(995, place: NavPlace.wayBack), isNull);
    // On the route again: what was said on the way back was not its own.
    expect(walk.at(488), 'left');
  });

  test('meters are said round', () {
    expect(spokenMeters(3), 10);
    expect(spokenMeters(47), 50);
    expect(spokenMeters(94), 90);
    expect(spokenMeters(96), 100);
    expect(spokenMeters(130), 150);
    expect(spokenMeters(418), 400);
  });
}
