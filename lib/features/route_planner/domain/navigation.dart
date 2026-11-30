import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../../../data/database/tables.dart';
import 'route_progress.dart' show kOnRouteMeters;
import 'route_turn.dart';

/// What a traveler is told to do at a point of a route.
sealed class NavCue {
  const NavCue(this.along);

  /// Where along the route, in meters from its start.
  final double along;
}

/// A turn the router named ([RouteTurn]).
class TurnCue extends NavCue {
  const TurnCue(super.along, this.kind, {this.exit = 0});

  final TurnKind kind;
  final int exit;
}

/// Getting on a lift, on a ski run: its name and the mode it is filed under.
class RideCue extends NavCue {
  const RideCue(super.along, {this.name, this.mode});

  final String? name;
  final TransportMode? mode;
}

/// Setting off down a descent, on a ski run, named after its pistes.
class DescentCue extends NavCue {
  const DescentCue(super.along, {this.name});

  final String? name;
}

/// The route's end.
class ArriveCue extends NavCue {
  const ArriveCue(super.along);
}

/// One leg of a route as navigation reads it: its line, the turns the router
/// named on it, and, for a leg of a ski run, what the leg is.
class NavLeg {
  const NavLeg({
    required this.points,
    this.turns = const [],
    this.ride,
    this.descent,
  });

  final List<LatLng> points;
  final List<RouteTurn> turns;

  /// A lift ride's cue at the leg's start, without its position.
  final ({String? name, TransportMode? mode})? ride;

  /// A descent's cue at the leg's start, by the name the leg has.
  final ({String? name})? descent;
}

/// A route laid out for navigating: its legs' lines one after the other as one
/// line, how far along it each point is, and the cues along it in order, the
/// arrival last.
class NavRoute {
  NavRoute._(this.points, this.along, this.cues);

  /// Joins [legs] in order; a point shared by two legs is kept once.
  factory NavRoute(List<NavLeg> legs) {
    final points = <LatLng>[];
    final cues = <NavCue>[];
    final along = <double>[];
    for (final leg in legs) {
      if (leg.points.isEmpty) continue;
      final shared = points.isNotEmpty && points.last == leg.points.first;
      final base = shared ? points.length - 1 : points.length;
      for (final (i, point) in leg.points.indexed) {
        if (i == 0 && shared) continue;
        along.add(
          points.isEmpty ? 0 : along.last + _meters(points.last, point),
        );
        points.add(point);
      }
      if (leg.ride case (:final name, :final mode)) {
        cues.add(RideCue(along[base], name: name, mode: mode));
      }
      if (leg.descent case (:final name)) {
        cues.add(DescentCue(along[base], name: name));
      }
      for (final turn in leg.turns) {
        final index = base + turn.index;
        if (turn.index < 0 || index >= points.length) continue;
        cues.add(TurnCue(along[index], turn.kind, exit: turn.exit));
      }
    }
    if (points.isNotEmpty) cues.add(ArriveCue(along.last));
    cues.sort((a, b) => a.along.compareTo(b.along));
    return NavRoute._(points, along, cues);
  }

  final List<LatLng> points;
  final List<double> along;
  final List<NavCue> cues;

  /// The route's length in meters.
  double get length => along.isEmpty ? 0 : along.last;

  /// The next cue at or beyond [at] meters along, with how far it is; a cue
  /// passed by less than [passed] meters still counts as coming, since a fix
  /// is a few meters off and the turn is being made.
  ({NavCue cue, double meters})? nextCue(double at, {double passed = 5}) {
    for (final cue in cues) {
      if (cue.along >= at - passed) {
        return (cue: cue, meters: math.max(0, cue.along - at));
      }
    }
    return null;
  }
}

/// Where a position stands on a [NavRoute]: how far along, and how far off
/// its line.
typedef NavFix = ({double along, double offset});

/// How much farther from the line than the nearest point of it a point may
/// lie and still be taken for where the traveler is: room for a path walked
/// out and back, whose two ways lie a few meters apart, and none for a
/// stretch beside it.
const double kAlongsideMeters = 30;

/// Puts [position] on [route]. Of the points of the line within reach
/// ([kOnRouteMeters] plus [accuracyMeters]), only those about as near as the
/// nearest ([kAlongsideMeters]) count; of those, the one nearest to
/// [lastAlong], where the traveler was a moment ago, so that a path walked out
/// and back, or a loop crossing itself, is followed the way it is traveled,
/// and without a last place the nearest. Null when no point of the line is
/// within reach: off the route.
NavFix? trackOnRoute(
  NavRoute route,
  LatLng position, {
  double? lastAlong,
  double accuracyMeters = 0,
}) {
  final points = route.points;
  if (points.length < 2) return null;
  final reach = kOnRouteMeters + math.max(0, accuracyMeters);
  final east = 111320 * math.cos(position.latitude * math.pi / 180);
  const north = 110574.0;
  final near = <NavFix>[];
  for (var i = 0; i + 1 < points.length; i++) {
    final ax = (points[i].longitude - position.longitude) * east;
    final ay = (points[i].latitude - position.latitude) * north;
    final bx = (points[i + 1].longitude - position.longitude) * east;
    final by = (points[i + 1].latitude - position.latitude) * north;
    final dx = bx - ax;
    final dy = by - ay;
    final squared = dx * dx + dy * dy;
    final t = squared == 0
        ? 0.0
        : ((-ax * dx - ay * dy) / squared).clamp(0.0, 1.0);
    final x = ax + t * dx;
    final y = ay + t * dy;
    final offset = math.sqrt(x * x + y * y);
    if (offset > reach) continue;
    near.add((
      along: route.along[i] + t * (route.along[i + 1] - route.along[i]),
      offset: offset,
    ));
  }
  if (near.isEmpty) return null;
  final nearest = near.map((fix) => fix.offset).reduce(math.min);
  final alongside = [
    for (final fix in near)
      if (fix.offset <= nearest + kAlongsideMeters) fix,
  ];
  double score(NavFix fix) =>
      lastAlong == null ? fix.offset : (fix.along - lastAlong).abs();
  return alongside.reduce((a, b) => score(b) < score(a) ? b : a);
}

double _meters(LatLng a, LatLng b) {
  final east = 111320 * math.cos((a.latitude + b.latitude) * math.pi / 360);
  final x = (b.longitude - a.longitude) * east;
  final y = (b.latitude - a.latitude) * 110574;
  return math.sqrt(x * x + y * y);
}
