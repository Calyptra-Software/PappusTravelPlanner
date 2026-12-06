import 'package:latlong2/latlong.dart';

import '../../../data/database/tables.dart';
import 'piste_difficulty.dart';
import 'route_profile.dart';

/// One point a tour is led through. Pointed at by the user, never derived:
/// where a tour changes from the car to the trail is a waypoint somebody set.
class TourWaypoint {
  const TourWaypoint(
    this.position, {
    this.name,
    this.isPlace = false,
    this.stayMinutes = 0,
    this.key,
    this.byRouter = false,
  });

  final LatLng position;

  /// Whether the router chose the point: a lift station where a ski run's
  /// legs meet. Such a point ends a leg but is no waypoint of the tour; it is
  /// never in [Tour.waypoints].
  final bool byRouter;

  /// Which point of a saved tour this is, kept through being moved, renamed
  /// and reordered; null for a point set since the tour was opened. It is how
  /// saving the tour again tells an entry that stayed from one that is new
  /// (`keptEntryIds`).
  final int? key;

  /// What the point is called, when it was given a name. A named waypoint ends
  /// one leg and starts the next, since a leg can only carry names at its ends.
  final String? name;

  /// Whether the point becomes an entry of its own in the plan (a summit, a
  /// hut), beside ending the leg that reaches it.
  final bool isPlace;

  /// How long the tour stops at the point before it goes on; 0 for not at all.
  /// Only a place has one: it is the place's entry that the time is spent in.
  final int stayMinutes;

  bool get isNamed => name != null && name!.trim().isNotEmpty;

  /// Whether a leg has to end here.
  bool get splitsLeg => isNamed || isPlace;
}

/// How one section of a tour, from a waypoint to the next, is traveled.
sealed class SectionMode {
  const SectionMode();

  /// The built-in mode the section is filed under in the itinerary; null for a
  /// hand-drawn line nobody gave one.
  TransportMode? get transportMode;
}

/// Over the street and path network, along the way a router finds.
class RoutedMode extends SectionMode {
  const RoutedMode(this.profile);

  final RouteProfile profile;

  @override
  TransportMode get transportMode => profile.transportMode;

  @override
  bool operator ==(Object other) =>
      other is RoutedMode && other.profile == profile;

  @override
  int get hashCode => profile.hashCode;
}

/// Over the pistes and lifts of a ski area, the way the device's own router
/// finds through them (`SkiGraph`): up by lift, down by piste, and a few steps
/// on foot between the two. One run becomes a leg per ride and per descent.
class SkiMode extends SectionMode {
  const SkiMode([this.maxDifficulty = PisteDifficulty.standard]);

  /// The hardest piste the run may take.
  final PisteDifficulty maxDifficulty;

  @override
  TransportMode get transportMode => TransportMode.ski;

  @override
  bool operator ==(Object other) =>
      other is SkiMode && other.maxDifficulty == maxDifficulty;

  @override
  int get hashCode => Object.hash(SkiMode, maxDifficulty);
}

/// Straight from waypoint to waypoint, drawn by hand: a ski tour off the
/// paths, a glacier, a boat. No router is asked.
class StraightMode extends SectionMode {
  const StraightMode([this.transportMode]);

  @override
  final TransportMode? transportMode;

  @override
  bool operator ==(Object other) =>
      other is StraightMode && other.transportMode == transportMode;

  @override
  int get hashCode => Object.hash(StraightMode, transportMode);
}

/// A tour being planned: waypoints in order, and how each section between two
/// of them is traveled. A change of mode at a waypoint is what makes a tour
/// multimodal.
class Tour {
  Tour({required this.waypoints, required this.modes})
    : assert(
        modes.length == (waypoints.isEmpty ? 0 : waypoints.length - 1),
        'one mode per section',
      );

  const Tour.empty() : waypoints = const [], modes = const [];

  final List<TourWaypoint> waypoints;

  /// `modes[i]` is how the section from `waypoints[i]` to `waypoints[i + 1]` is
  /// traveled.
  final List<SectionMode> modes;

  /// The tour with [waypoint] added at its end, reached by [mode]. The first
  /// waypoint is reached by nothing, so its [mode] is ignored.
  Tour extendedBy(TourWaypoint waypoint, SectionMode mode) => Tour(
    waypoints: [...waypoints, waypoint],
    modes: [...modes, if (waypoints.isNotEmpty) mode],
  );

  /// The tour with the waypoint at [index] exchanged for [waypoint]: moved,
  /// named, or marked as a place.
  Tour withWaypoint(int index, TourWaypoint waypoint) =>
      Tour(waypoints: [...waypoints]..[index] = waypoint, modes: modes);

  /// The tour with [waypoint] set into the section at [section], between the
  /// two waypoints that section joins. Both halves keep the section's mode.
  Tour withInserted(int section, TourWaypoint waypoint) => Tour(
    waypoints: [...waypoints]..insert(section + 1, waypoint),
    modes: [...modes]..insert(section, modes[section]),
  );

  /// The tour with the section at [section] traveled by [mode] instead.
  Tour withMode(int section, SectionMode mode) =>
      Tour(waypoints: waypoints, modes: [...modes]..[section] = mode);

  /// The tour with the waypoint at [oldIndex] taken out and put back at
  /// [newIndex], counted in the list without it.
  ///
  /// A waypoint keeps the mode it is **reached by**: the summit walked up to is
  /// still walked up to wherever it comes in the tour. The first waypoint is
  /// reached by nothing, so it carries the mode it is left by, which is what it
  /// is reached by once something stands before it; whichever waypoint ends up
  /// first has its own set aside.
  Tour reordered(int oldIndex, int newIndex) {
    if (waypoints.length < 2 || oldIndex == newIndex) return this;
    final reachedBy = [modes.first, ...modes];
    final order = [for (var i = 0; i < waypoints.length; i++) i];
    order.insert(newIndex, order.removeAt(oldIndex));
    return Tour(
      waypoints: [for (final index in order) waypoints[index]],
      modes: [for (final index in order.skip(1)) reachedBy[index]],
    );
  }

  /// The tour without the waypoint at [index].
  ///
  /// The section that reached it goes with it, so the one that left it now
  /// starts a waypoint earlier and keeps its own mode. Removing the first
  /// waypoint drops the section that left it.
  Tour without(int index) => Tour(
    waypoints: [...waypoints]..removeAt(index),
    modes: modes.isEmpty
        ? const []
        : ([...modes]..removeAt(index == 0 ? 0 : index - 1)),
  );
}

/// A stretch of a tour that becomes one leg: consecutive sections traveled the
/// same way, with no waypoint between them at which a leg has to end.
class TourRun {
  const TourRun({required this.first, required this.last, required this.mode});

  /// Indices into [Tour.waypoints] of the run's two ends.
  final int first;
  final int last;

  final SectionMode mode;

  /// Every waypoint of the run, ends included: what a router is asked to lead
  /// the leg through.
  List<TourWaypoint> waypointsOf(Tour tour) =>
      tour.waypoints.sublist(first, last + 1);
}

/// Divides [tour] into the runs its legs are made of, in order.
///
/// A run ends where the mode changes or at a waypoint that [TourWaypoint
/// .splitsLeg]. The router is asked section by section ([sectionKey]); a run
/// is the line its sections' answers join into.
List<TourRun> tourRuns(Tour tour) {
  final runs = <TourRun>[];
  var first = 0;
  for (var section = 0; section < tour.modes.length; section++) {
    final end = section + 1;
    final isLast = end == tour.modes.length;
    if (isLast ||
        tour.modes[end] != tour.modes[section] ||
        tour.waypoints[end].splitsLeg) {
      runs.add(TourRun(first: first, last: end, mode: tour.modes[section]));
      first = end;
    }
  }
  return runs;
}

/// What a routed run is asked as: its profile as the router is asked it
/// ([RouteProfile.routedAs]) and its waypoints. Two runs with the same key get
/// the same answer. Null for a run nobody routes.
///
/// The planner asks section by section ([sectionKey]); a run's own key is what
/// a saved tour hands its stored lines over by, and where a line kept for a
/// point set into it is filed.
String? runKey(Tour tour, TourRun run) => _key(run.mode, run.waypointsOf(tour));

/// What the section from waypoint [section] to the next is asked as, the way
/// [runKey] keys a run. Null for a section nobody routes.
String? sectionKey(Tour tour, int section) =>
    _key(tour.modes[section], tour.waypoints.sublist(section, section + 2));

/// What the heights of a straight run are kept under, the way [runKey] keys a
/// routed one: nobody routes the line, but its heights are asked for. Null
/// for a routed run.
String? lineRunKey(Tour tour, TourRun run) =>
    run.mode is StraightMode ? _joined('line', run.waypointsOf(tour)) : null;

/// [lineRunKey] for the straight section from waypoint [section] to the
/// next.
String? lineKey(Tour tour, int section) => tour.modes[section] is StraightMode
    ? _joined('line', tour.waypoints.sublist(section, section + 2))
    : null;

String? _key(SectionMode mode, List<TourWaypoint> waypoints) {
  final asked = switch (mode) {
    StraightMode() => null,
    RoutedMode(:final profile) => profile.routedAs.name,
    SkiMode(:final maxDifficulty) => 'ski:${maxDifficulty.name}',
  };
  return asked == null ? null : _joined(asked, waypoints);
}

String _joined(String asked, List<TourWaypoint> waypoints) => [
  asked,
  for (final waypoint in waypoints)
    '${waypoint.position.latitude.toStringAsFixed(6)},'
        '${waypoint.position.longitude.toStringAsFixed(6)}',
].join('|');
