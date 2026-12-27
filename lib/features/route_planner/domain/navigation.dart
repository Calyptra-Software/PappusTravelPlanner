import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../../../data/database/tables.dart';
import 'route_progress.dart' show PlannedStretch, kOnRouteMeters;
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

/// Getting on a lift, on a ski run, or a ferry: its name and the mode it is
/// filed under.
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

/// How a leg is traveled, as far as navigating it goes: how fast, which sets
/// how far ahead a cue is said, and how far off its line still counts as on
/// it.
enum NavMode {
  /// On foot: a street or path beside the planned one is another way.
  foot(metersPerSecond: 1.4, offRouteMeters: 35),
  bike(metersPerSecond: 5, offRouteMeters: 45),
  car(metersPerSecond: 14, offRouteMeters: 60),

  /// On a ski run: a piste is wide, the line down it is one of many, and a
  /// lift's is the chord between its stations.
  ski(metersPerSecond: 8, offRouteMeters: 100),

  /// On a ferry, which keeps no closer to the line drawn for it than wind,
  /// tide and other ships let it.
  ferry(metersPerSecond: 8, offRouteMeters: 1000);

  const NavMode({required this.metersPerSecond, required this.offRouteMeters});

  /// A speed to time the cues by, not one to time the route by.
  final double metersPerSecond;

  /// How far from the line a reading may lie, beyond its accuracy, and still
  /// be on the route.
  final double offRouteMeters;

  /// How near a cue is when it is due now: some 3 seconds ahead.
  double get nowMeters => math.max(10, 3 * metersPerSecond);

  /// How near a cue is when it is said as due: some 5 seconds ahead, as saying
  /// it takes one or two.
  double get dueMeters => math.max(15, 5 * metersPerSecond);

  /// How near a cue is when it is first said, with how far it is: some 30
  /// seconds ahead.
  double get aheadMeters => math.max(50, 30 * metersPerSecond);

  /// How far back along the route a traveler goes before being told it is the
  /// wrong way: some 6 seconds, well beyond a reading's jitter.
  double get wrongWayMeters => math.max(25, 6 * metersPerSecond);
}

/// One leg of a route as navigation reads it: its line, the turns the router
/// named on it, how it is traveled, and, for a leg of a ski run or a ferry, what
/// the leg is.
class NavLeg {
  const NavLeg({
    required this.points,
    this.turns = const [],
    this.mode = NavMode.foot,
    this.ride,
    this.descent,
    this.plan,
  });

  final List<LatLng> points;
  final List<RouteTurn> turns;
  final NavMode mode;

  /// A lift ride's or a ferry's cue at the leg's start, without its position.
  final ({String? name, TransportMode? mode})? ride;

  /// A descent's cue at the leg's start, by the name the leg has.
  final ({String? name})? descent;

  /// When the plan has its traveler where along [points], which are its own.
  /// Null for a leg without times.
  final PlannedStretch? plan;
}

/// How near the place where one leg ends and the next starts later a traveler
/// is taken to be staying there, in meters.
const double kStayMeters = 50;

/// A leg within a [NavRoute]: where it starts, in meters along and as a point
/// of the route's line, how it is traveled, and its plan.
typedef _LegStart = ({
  double from,
  int base,
  NavMode mode,
  PlannedStretch? plan,
});

/// A route laid out for navigating: its legs' lines one after the other as one
/// line, how far along it each point is, and the cues along it in order, the
/// arrival last. "Go straight on" is no cue: the router says it at every
/// junction passed straight across, where nothing is to be done.
class NavRoute {
  NavRoute._(this.points, this.along, this.cues, this._legs);

  /// Joins [legs] in order; a point shared by two legs is kept once.
  factory NavRoute(List<NavLeg> legs) {
    final points = <LatLng>[];
    final cues = <NavCue>[];
    final along = <double>[];
    final starts = <_LegStart>[];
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
      starts.add((
        from: along[base],
        base: base,
        mode: leg.mode,
        plan: leg.plan,
      ));
      if (leg.ride case (:final name, :final mode)) {
        cues.add(RideCue(along[base], name: name, mode: mode));
      }
      if (leg.descent case (:final name)) {
        cues.add(DescentCue(along[base], name: name));
      }
      for (final turn in leg.turns) {
        if (turn.kind == TurnKind.straight) continue;
        final index = base + turn.index;
        if (turn.index < 0 || index >= points.length) continue;
        cues.add(TurnCue(along[index], turn.kind, exit: turn.exit));
      }
    }
    if (points.isNotEmpty) cues.add(ArriveCue(along.last));
    cues.sort((a, b) => a.along.compareTo(b.along));
    return NavRoute._(points, along, cues, starts);
  }

  final List<LatLng> points;
  final List<double> along;
  final List<NavCue> cues;

  final List<_LegStart> _legs;

  /// How the leg [at] meters along is traveled; where two legs meet, the one
  /// that starts there.
  NavMode modeAt(double at) => _legAt(at)?.mode ?? NavMode.foot;

  _LegStart? _legAt(double at) {
    var found = _legs.firstOrNull;
    for (final leg in _legs) {
      if (leg.from > at) break;
      found = leg;
    }
    return found;
  }

  /// When the route is set off on, by the actual time where one is entered,
  /// else by the plan, or null where no leg has times.
  DateTime? get leaves =>
      _legs.map((leg) => leg.plan).nonNulls.firstOrNull?.leaves;

  /// When the plan has its traveler [at] meters along, or null on a leg
  /// without times. At a place the plan stays at, any time of the stay is on
  /// plan: the one nearest to [now].
  DateTime? plannedAt(double at, DateTime now) {
    for (var i = 1; i < _legs.length; i++) {
      final arrival = _legs[i - 1].plan?.end;
      final departure = _legs[i].plan?.start;
      if (arrival == null || departure == null) continue;
      if (!departure.isAfter(arrival)) continue;
      if ((at - _legs[i].from).abs() > kStayMeters) continue;
      if (now.isBefore(arrival)) return arrival;
      return now.isAfter(departure) ? departure : now;
    }
    final leg = _legAt(at);
    final plan = leg?.plan;
    if (leg == null || plan == null) return null;
    for (var i = 0; i + 1 < plan.points.length; i++) {
      final from = along[leg.base + i];
      final to = along[leg.base + i + 1];
      if (to < at) continue;
      final fraction = to == from ? 0.0 : (at - from) / (to - from);
      return plan.timeAt(i, fraction.clamp(0.0, 1.0));
    }
    return plan.end;
  }

  /// How long the plan takes from [at] meters along to the route's end, its
  /// stays included, or null where it has no times: on the leg there, or at
  /// the end.
  Duration? timeLeft(double at, DateTime now) {
    final end = _legs.lastOrNull?.plan?.end;
    final planned = plannedAt(at, now);
    if (end == null || planned == null) return null;
    final left = end.difference(planned);
    return left.isNegative ? Duration.zero : left;
  }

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

  /// The point of the line [at] meters along, its ends beyond them. The route
  /// must have a point.
  LatLng pointAt(double at) {
    if (at <= 0) return points.first;
    for (var i = 1; i < points.length; i++) {
      if (along[i] < at) continue;
      final length = along[i] - along[i - 1];
      final t = length == 0 ? 0.0 : (at - along[i - 1]) / length;
      final (a, b) = (points[i - 1], points[i]);
      return LatLng(
        a.latitude + t * (b.latitude - a.latitude),
        a.longitude + t * (b.longitude - a.longitude),
      );
    }
    return points.last;
  }

  /// The line from [from] to [to] meters along, cut off at the route's ends.
  List<LatLng> between(double from, double to) => [
    pointAt(from),
    for (final (i, point) in points.indexed)
      if (along[i] > from && along[i] < to) point,
    pointAt(to),
  ];
}

/// How far before a turn its arrow on the map starts, in meters.
const double kTurnArrowBefore = 15;

/// How far past a turn its arrow on the map reaches, in meters: enough to show
/// which way it goes.
const double kTurnArrowAfter = 25;

/// How much farther the arrow reaches for each exit of a roundabout, in
/// meters. The router names a roundabout where it is entered, so the arrow has
/// to go round it: about a quarter of a common one's circle per exit.
const double kTurnArrowPerExit = 25;

/// The stretch of [route] the arrow of [cue] is drawn along on the map, from
/// shortly before the turn to past it, the way it is traveled. Null for what
/// an arrow along the line does not show: a cue that is no turn, and a turn
/// around, whose way there and back lie on each other.
List<LatLng>? turnArrowOf(NavRoute route, NavCue cue) {
  if (cue is! TurnCue) return null;
  final after = switch (cue.kind) {
    TurnKind.uTurn || TurnKind.uTurnLeft || TurnKind.uTurnRight => null,
    TurnKind.roundabout || TurnKind.roundaboutLeft =>
      kTurnArrowAfter + kTurnArrowPerExit * math.max(1, cue.exit.abs()),
    _ => kTurnArrowAfter,
  };
  if (after == null) return null;
  return route.between(cue.along - kTurnArrowBefore, cue.along + after);
}

/// Where a position stands on a [NavRoute]: how far along, and how far off
/// its line.
typedef NavFix = ({double along, double offset});

/// How much farther from the line than the nearest point of it a point may
/// lie and still be taken for where the traveler is: room for a path walked
/// out and back, whose two ways lie a few meters apart, and none for a
/// stretch beside it.
const double kAlongsideMeters = 30;

/// Puts [position] on [route]. Of the points where the line passes nearest
/// to it, coming nearer and going away again, and within reach
/// ([kOnRouteMeters] plus [accuracyMeters]), only those about as near as the
/// nearest ([kAlongsideMeters]) count; of those, the one nearest to
/// [lastAlong], where the traveler was a moment ago, so that a path walked out
/// and back, or a loop crossing itself, is followed the way it is traveled,
/// and without a last place the nearest. A step back counts double, so that
/// where two are about as near, at the end of a path walked out and back, the
/// one ahead is taken. Null when no point of the line is within reach.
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
  // Whether the last segment's nearest point was its end: the point shared
  // with this one.
  var lastAtEnd = false;
  final segments = points.length - 1;
  for (var i = 0; i < segments; i++) {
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
    final atStart = lastAtEnd;
    lastAtEnd = t == 1;
    // Only the nearest point of each pass counts: a segment's end is not one
    // where the next segment comes nearer, and is the next one's start where
    // it does not; a segment's start is one only where the last ended there.
    if (t == 1 && i + 1 < segments) continue;
    if (t == 0 && i > 0 && !atStart) continue;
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
  double score(NavFix fix) => switch (lastAlong) {
    null => fix.offset,
    final last when fix.along < last => 2 * (last - fix.along),
    final last => fix.along - last,
  };
  return alongside.reduce((a, b) => score(b) < score(a) ? b : a);
}

/// How poor a reading may be, by its accuracy in meters, and still be put on
/// the route: a poorer one, indoors or between tall buildings, may lie a
/// street off and would say a turn that is not there.
const double kNavAccuracyMeters = 50;

/// How many readings in a row have to lie off the route before navigation
/// says so: one is a reading's jitter, and at one a second three are still
/// soon.
const int kOffRouteReadings = 3;

/// How far a traveler told of the wrong way has to go the right way again
/// before that is taken back.
const double kRightWayMeters = 15;

/// Follows a traveler along a route reading by reading: where they are on
/// it, whether they have left it, and whether they go the wrong way along it.
class NavFollower {
  /// Where the traveler was last put on the route, in meters along it; kept
  /// while off it, as the place to return to.
  double? along;

  /// Where the last reading lay on the route, or null when it was within
  /// reach of no point of it ([trackOnRoute]) or was too poor to tell.
  NavFix? fix;

  /// Whether the last reading was too poor to put on the route
  /// ([kNavAccuracyMeters]).
  bool poor = false;

  /// Whether the traveler has left the route: [kOffRouteReadings] readings in
  /// a row farther from it than the leg's [NavMode.offRouteMeters] and their
  /// accuracy, or one before ever being on it. One reading on it again takes
  /// it back.
  bool off = false;

  /// Whether the traveler goes back along the route, by more than the leg's
  /// [NavMode.wrongWayMeters] from the farthest they came.
  bool wrongWay = false;

  int _beyond = 0;

  /// The farthest along the traveler came while going the right way, or the
  /// least while going the wrong way.
  double? _mark;

  /// Puts the reading [position], of [accuracyMeters], on [route].
  void update(NavRoute route, LatLng position, double accuracyMeters) {
    poor = accuracyMeters > kNavAccuracyMeters;
    if (poor) {
      fix = null;
      return;
    }
    final fixed = trackOnRoute(
      route,
      position,
      lastAlong: along,
      accuracyMeters: accuracyMeters,
    );
    fix = fixed;
    final mode = route.modeAt(fixed?.along ?? along ?? 0);
    final beyond =
        fixed == null || fixed.offset > mode.offRouteMeters + accuracyMeters;
    _beyond = beyond ? _beyond + 1 : 0;
    // Never on it yet, there is nothing to hold on to.
    off = beyond && (off || along == null || _beyond >= kOffRouteReadings);
    if (fixed == null) return;
    final at = fixed.along;
    final mark = _mark ?? at;
    if (!wrongWay) {
      if (at < mark - mode.wrongWayMeters) {
        wrongWay = true;
        _mark = at;
      } else {
        _mark = math.max(mark, at);
      }
    } else if (at > mark + kRightWayMeters) {
      wrongWay = false;
      _mark = at;
    } else {
      _mark = math.min(mark, at);
    }
    along = at;
  }
}

double _meters(LatLng a, LatLng b) {
  final east = 111320 * math.cos((a.latitude + b.latitude) * math.pi / 360);
  final x = (b.longitude - a.longitude) * east;
  final y = (b.latitude - a.latitude) * 110574;
  return math.sqrt(x * x + y * y);
}
