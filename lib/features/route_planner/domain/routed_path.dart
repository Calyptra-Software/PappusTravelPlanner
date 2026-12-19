import 'package:latlong2/latlong.dart';

import '../../../data/database/tables.dart';
import '../../map/elevation.dart';
import 'piste_difficulty.dart';
import 'route_turn.dart';

/// What a router answered for one stretch: the line, and what it measured
/// along it.
///
/// A proposal, never a record: written into a plan it becomes a
/// `TrackSource.routed` track, which the map draws dashed.
class RoutedPath {
  const RoutedPath({
    required this.points,
    required this.lengthMeters,
    this.elevations,
    this.ascentMeters,
    this.descentMeters,
    this.duration,
    this.segments,
    this.waypointIndices,
    this.turns = const [],
  }) : assert(elevations == null || elevations.length == points.length);

  /// A path whose climb is counted from its [elevations] (`climbOf`), the way
  /// every line with heights is counted: null without heights.
  factory RoutedPath.measured({
    required List<LatLng> points,
    required double lengthMeters,
    List<double>? elevations,
    Duration? duration,
    List<RouteTurn> turns = const [],
  }) {
    final climb = elevations == null ? null : climbOf(elevations);
    return RoutedPath(
      points: points,
      lengthMeters: lengthMeters,
      elevations: elevations,
      ascentMeters: climb?.ascent,
      descentMeters: climb?.descent,
      duration: duration,
      turns: turns,
    );
  }

  /// This path divided into [segments], with each waypoint it was asked with
  /// at [waypointIndices] along it.
  RoutedPath inSegments(
    List<PathSegment> segments, {
    List<int>? waypointIndices,
  }) => RoutedPath(
    points: points,
    lengthMeters: lengthMeters,
    elevations: elevations,
    ascentMeters: ascentMeters,
    descentMeters: descentMeters,
    duration: duration,
    segments: segments,
    waypointIndices: waypointIndices,
    turns: turns,
  );

  /// The line, in travel order. At least two points.
  final List<LatLng> points;

  /// The height of each of [points] in meters, or null when the router had none
  /// for **any** of them: a profile with holes in it would draw a cliff at each
  /// hole, so heights are kept all or nothing, as a recording's times are.
  final List<double>? elevations;

  /// The length of the line as the router measured it.
  final double lengthMeters;

  /// Meters climbed and descended, counted from [elevations] past a threshold
  /// (see `climbOf`), since a plain sum would count the noise of the elevation
  /// model as climbing. Null without heights.
  final double? ascentMeters;
  final double? descentMeters;

  /// How long the router expects the stretch to take. An estimate for a
  /// traveler it knows nothing about. Null where a ferry is part of it, whose
  /// crossing no router here can time ([SegmentKind.ferry]).
  final Duration? duration;

  /// The parts of the line that are traveled differently, in order, where the
  /// router told them apart: a ski day's lift rides, descents and walks, or a
  /// ferry and the roads on either side of it. Each becomes a leg of its own.
  /// Null for a line that is one leg.
  final List<PathSegment>? segments;

  /// Where along [points] each waypoint the router was asked with was reached,
  /// as an index into [points], in order. Known only where the line has
  /// [segments], since only then does a waypoint have to be placed in one of
  /// them.
  final List<int>? waypointIndices;

  /// Where the router said to turn, in order along [points], for navigating
  /// it. Empty where it said nothing: a line drawn by hand, a ski run (whose
  /// turns are its legs), one saved before turns were asked for.
  final List<RouteTurn> turns;
}

/// [paths], one after the other, as one path: the sections of a run, each
/// asked about on its own, joined into the run's line.
///
/// A point shared by two of them is kept once. Lengths and durations add up
/// (no duration where one has none), heights are kept only when every path
/// has them, and the climb is counted again over the whole, as for every line
/// with heights. Where a path has [RoutedPath.segments], so does the result,
/// one without them being a single [SegmentKind.routed] one, and what runs
/// across the joint is one segment, a lift excepted; a transfer that only the
/// joining makes whole is folded ([foldTransfers]).
RoutedPath joinPaths(List<RoutedPath> paths) {
  if (paths.length == 1) return paths.single;
  final points = <LatLng>[];
  final elevations = <double>[];
  final withHeights = paths.every((path) => path.elevations != null);
  final withSegments = paths.any((path) => path.segments != null);
  final segments = <PathSegment>[];
  final turns = <RouteTurn>[];
  final reached = <int>[0];
  var seconds = 0;
  var timed = true;
  var meters = 0.0;
  for (final path in paths) {
    // Where the path's first point lands, and the first point its first
    // segment takes in: the joint itself, even where the two ends differ.
    final int base;
    final int from;
    if (points.isEmpty) {
      base = 0;
      from = 0;
      points.addAll(path.points);
      if (withHeights) elevations.addAll(path.elevations!);
    } else {
      final joint = points.length - 1;
      final same = _closeTo(points.last, path.points.first);
      base = same ? joint : joint + 1;
      from = joint;
      points.addAll(same ? path.points.skip(1) : path.points);
      if (withHeights) {
        elevations.addAll(same ? path.elevations!.skip(1) : path.elevations!);
      }
    }
    if (withSegments) {
      for (final (index, segment)
          in (path.segments ?? [_wholeOf(path)]).indexed) {
        final shifted = PathSegment(
          start: index == 0 ? from : segment.start + base,
          end: segment.end + base,
          kind: segment.kind,
          lengthMeters: segment.lengthMeters,
          duration: segment.duration,
          liftMode: segment.liftMode,
          name: segment.name,
          fromName: segment.fromName,
          toName: segment.toName,
          pistes: segment.pistes,
        );
        final last = segments.lastOrNull;
        if (index == 0 &&
            last != null &&
            last.kind == shifted.kind &&
            last.kind != SegmentKind.lift) {
          segments.last = _merged(last, shifted);
        } else {
          segments.add(shifted);
        }
      }
    }
    // A turn keeps its point: the path's first lands on [base], the rest
    // follow it.
    turns.addAll([for (final turn in path.turns) turn.at(turn.index + base)]);
    reached.add(points.length - 1);
    meters += path.lengthMeters;
    if (path.duration == null) timed = false;
    seconds += path.duration?.inSeconds ?? 0;
  }
  final measured = RoutedPath.measured(
    points: points,
    lengthMeters: meters,
    elevations: withHeights ? elevations : null,
    duration: timed ? Duration(seconds: seconds) : null,
    turns: turns,
  );
  return withSegments
      ? measured.inSegments(foldTransfers(segments), waypointIndices: reached)
      : measured;
}

/// A descent between two lift rides shorter than this is no run but the way
/// from one lift to the next, and is folded into the ride after it
/// ([foldTransfers]). In Arosa Lenzerheide every such descent up to 131 m
/// joined two lifts at one station (often under one station name at both
/// ends); from about 150 m on they include short runs a beginner may well
/// want to see, such as those from Garmisch's Kinderland to its lifts.
const double kFoldTransferMeters = 150;

/// [segments] with each descent shorter than [kFoldTransferMeters] between two
/// lift rides taken into the ride after it, which starts that much earlier,
/// along the piste, under its own name and stations: the way to a lift
/// belongs to boarding it, and the ride before keeps its arrival.
List<PathSegment> foldTransfers(List<PathSegment> segments) {
  final folded = <PathSegment>[];
  for (var i = 0; i < segments.length; i++) {
    final segment = segments[i];
    final next = i + 1 < segments.length ? segments[i + 1] : null;
    final isTransfer =
        segment.kind == SegmentKind.descent &&
        segment.lengthMeters < kFoldTransferMeters &&
        folded.lastOrNull?.kind == SegmentKind.lift &&
        next?.kind == SegmentKind.lift;
    if (!isTransfer) {
      folded.add(segment);
      continue;
    }
    folded.add(
      PathSegment(
        start: segment.start,
        end: next!.end,
        kind: SegmentKind.lift,
        liftMode: next.liftMode,
        name: next.name,
        fromName: next.fromName,
        toName: next.toName,
        lengthMeters: segment.lengthMeters + next.lengthMeters,
        duration: _together(segment.duration, next.duration),
      ),
    );
    i++;
  }
  return folded;
}

/// [path], which is one leg, as the one segment it is.
PathSegment _wholeOf(RoutedPath path) => PathSegment(
  start: 0,
  end: path.points.length - 1,
  kind: SegmentKind.routed,
  lengthMeters: path.lengthMeters,
  duration: path.duration,
);

/// Both durations together; null where either is not known.
Duration? _together(Duration? a, Duration? b) =>
    a == null || b == null ? null : a + b;

/// Within about a meter.
bool _closeTo(LatLng a, LatLng b) =>
    (a.latitude - b.latitude).abs() < 1e-5 &&
    (a.longitude - b.longitude).abs() < 1e-5;

/// Two segments of one kind that meet, as one: a descent down the pistes of
/// both, each named once.
PathSegment _merged(PathSegment a, PathSegment b) {
  final names = <String>[];
  for (final name in [a.name, b.name]) {
    for (final part in name?.split(', ') ?? const <String>[]) {
      if (!names.contains(part)) names.add(part);
    }
  }
  return PathSegment(
    start: a.start,
    end: b.end,
    kind: a.kind,
    lengthMeters: a.lengthMeters + b.lengthMeters,
    duration: _together(a.duration, b.duration),
    name: names.isEmpty ? null : names.join(', '),
    fromName: a.fromName,
    toName: b.toName,
    pistes: joinStretches(a.pistes, b.pistes),
  );
}

/// How a [PathSegment] is traveled.
enum SegmentKind {
  /// Skied down one or more pistes.
  descent,

  /// Ridden up (or down) one lift.
  lift,

  /// Walked, between a piste and a lift.
  walk,

  /// Traveled as the run itself is, by its routing profile: the way to a ferry
  /// and the way on from it.
  routed,

  /// Crossed by ferry, on a routed run.
  ferry,
}

/// One part of a [RoutedPath] that is traveled one way: points [start] to
/// [end] of the path, both included, so a segment shares its first point with
/// the one before it.
class PathSegment {
  const PathSegment({
    required this.start,
    required this.end,
    required this.kind,
    required this.lengthMeters,
    required this.duration,
    this.liftMode,
    this.name,
    this.fromName,
    this.toName,
    this.pistes = const [],
  }) : assert(end > start),
       assert((kind == SegmentKind.lift) == (liftMode != null));

  final int start;
  final int end;
  final SegmentKind kind;
  final double lengthMeters;

  /// Null on a [SegmentKind.ferry] segment until somebody gave its entry
  /// times: the router times a crossing by how it travels otherwise, which
  /// makes one ferry half an hour by car and a quarter by bike, and knows
  /// nothing of a timetable or the wait for it.
  final Duration? duration;

  /// The kind of lift, for a [SegmentKind.lift] segment only: one of
  /// [TransportMode.gondola], [TransportMode.chairLift] and
  /// [TransportMode.dragLift], the lift modes the itinerary tells apart, or
  /// [TransportMode.train] for a funicular.
  final TransportMode? liftMode;

  /// What the segment is called in the map data: a lift's name, or the names
  /// of the pistes a descent runs down. Null when they have none.
  final String? name;

  /// The stations the segment starts and ends at, when the map data names
  /// them.
  final String? fromName;
  final String? toName;

  /// The pistes a [SegmentKind.descent] runs down, in order, each stretch of
  /// one name and grade once ([joinStretches]). Empty on any other segment.
  final List<PisteStretch> pistes;
}

/// A stretch of a descent down one piste, as the map data names and grades
/// it; either may be missing.
class PisteStretch {
  const PisteStretch({this.name, this.difficulty});

  final String? name;
  final PisteDifficulty? difficulty;

  @override
  bool operator ==(Object other) =>
      other is PisteStretch &&
      other.name == name &&
      other.difficulty == difficulty;

  @override
  int get hashCode => Object.hash(name, difficulty);
}

/// [a] followed by [b], a stretch that continues the one before it taken in.
List<PisteStretch> joinStretches(List<PisteStretch> a, List<PisteStretch> b) {
  final joined = [...a];
  for (final stretch in b) {
    if (joined.lastOrNull != stretch) joined.add(stretch);
  }
  return joined;
}
