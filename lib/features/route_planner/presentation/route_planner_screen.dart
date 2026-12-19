import 'package:flutter/services.dart'
    show FilteringTextInputFormatter, LengthLimitingTextInputFormatter;
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/format/date_format.dart';
import '../../../core/format/distance_format.dart';
import '../../../core/providers.dart';
import '../../../core/widgets/app_sheet.dart';
import '../../../core/widgets/attribution.dart';
import '../../../core/widgets/text_prompt_dialog.dart';
import '../../../l10n/app_localizations.dart';
import '../../map/basemap.dart' show osmAttribution;
import '../../map/basemap_provider.dart';
import '../../map/elevation.dart';
import '../../map/finite_camera.dart';
import '../../map/widgets/device_location_overlay.dart';
import '../../map/location/device_location.dart';
import '../../map/presentation/map_picker_screen.dart' show formatCoordinates;
import '../../map/widgets/elevation_profile_chart.dart';
import '../../map/widgets/map_overlays.dart';
import '../../map/widgets/map_style_button.dart';
import '../../transport_search/presentation/journey_formats.dart';
import '../application/route_engine.dart';
import '../application/tour_planner_controller.dart';
import '../data/saved_tour.dart';
import '../data/ski/ski_graph.dart' show kDescentSpeed;
import '../domain/pace.dart';
import '../domain/piste_difficulty.dart';
import '../domain/route_profile.dart';
import '../domain/tour.dart';
import '../tour_entries.dart';
import '../tour_geometry.dart';

/// Opens the tour planner for [day] of the trip [tripId], and answers whether
/// a tour was added to it. With [editing] it opens on that saved tour, and
/// saving replaces the entries the tour was read from.
///
/// A full screen route for the reason the point picker is one: a sheet answers
/// a vertical drag by closing, which is the gesture that pans a map.
Future<bool> planRoute(
  BuildContext context, {
  required int tripId,
  required DateTime day,
  required Color color,
  List<LatLng> nearby = const [],
  SavedTour? editing,
  int? latestTime,
  int? alternativeId,
}) async {
  final saved = await Navigator.of(context).push<bool>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (_) => RoutePlannerScreen(
        tripId: tripId,
        day: day,
        color: color,
        nearby: nearby,
        editing: editing,
        latestTime: latestTime,
        alternativeId: alternativeId,
      ),
    ),
  );
  return saved ?? false;
}

/// The modes a section can be given, in the order the chips offer them.
const List<SectionMode> kPlannerModes = [
  RoutedMode(RouteProfile.foot),
  RoutedMode(RouteProfile.run),
  RoutedMode(RouteProfile.bike),
  RoutedMode(RouteProfile.roadBike),
  RoutedMode(RouteProfile.gravelBike),
  RoutedMode(RouteProfile.mountainBike),
  RoutedMode(RouteProfile.car),
  // Over pistes and lifts; its grade is the tour's (see [plannerModeOf]).
  SkiMode(),
  // Off the paths and pistes nothing is routed: a ski tour, a glacier or a
  // crossing is drawn by hand, and its entries are given their mode after.
  StraightMode(),
];

/// Whether [a] and [b] are one choice among [kPlannerModes]: equal, or both
/// ski runs, whatever their grade.
bool samePlannerMode(SectionMode a, SectionMode b) =>
    a == b || (a is SkiMode && b is SkiMode);

/// [choice], one of [kPlannerModes], as the tour in [state] takes it: a ski
/// run with the tour's grade.
SectionMode plannerModeOf(SectionMode choice, TourPlannerState state) =>
    choice is SkiMode ? SkiMode(state.skiDifficulty) : choice;

/// The grades a ski run can be held to, gentlest first.
const List<PisteDifficulty> kPlannerSkiDifficulties = [
  PisteDifficulty.easy,
  PisteDifficulty.intermediate,
  PisteDifficulty.advanced,
  PisteDifficulty.expert,
  PisteDifficulty.extreme,
];

/// The color a trail map in the Alps marks [difficulty] with. OSM's grades
/// are not colors (`PisteDifficulty`); this is the European reading, which
/// North America does not share.
String pisteColorName(AppLocalizations l10n, PisteDifficulty difficulty) =>
    switch (difficulty) {
      PisteDifficulty.novice => l10n.routePisteGreen,
      PisteDifficulty.easy => l10n.routePisteBlue,
      PisteDifficulty.intermediate => l10n.routePisteRed,
      PisteDifficulty.advanced ||
      PisteDifficulty.expert => l10n.routePisteBlack,
      PisteDifficulty.freeride => l10n.routePisteYellow,
      PisteDifficulty.extreme => l10n.routePisteExtreme,
    };

/// Planning a tour by tapping the map.
///
/// A tap sets the next waypoint, reached by the mode selected below the map;
/// selecting another mode before a tap is what makes the tour change from the
/// car to the trail there. A waypoint is named, marked as a place, moved or
/// removed from the sheet a tap on it opens; a tap on a line opens the section
/// it landed in, to travel it another way or to set a point into it. *Add to
/// day* stays disabled until every section has a line.
class RoutePlannerScreen extends ConsumerStatefulWidget {
  const RoutePlannerScreen({
    super.key,
    required this.tripId,
    required this.day,
    required this.color,
    this.nearby = const [],
    this.editing,
    this.latestTime,
    this.alternativeId,
  });

  /// The option of a decision the tour is planned into, or null for the day
  /// itself. A saved tour keeps the place it has, so this is for a new one.
  final int? alternativeId;

  /// The latest time [day] already has, in minutes since midnight: where the
  /// start-time picker opens, the tour being added after the day's entries.
  final int? latestTime;

  /// The saved tour being edited, or null for a new one. A new tour that
  /// opens on its first points is one too ([SavedTour.isNew]).
  final SavedTour? editing;

  final int tripId;
  final DateTime day;

  /// The trip's accent, which its lines are drawn in on every other map.
  final Color color;

  /// The trip's positions, to open the map where the trip is.
  final List<LatLng> nearby;

  @override
  ConsumerState<RoutePlannerScreen> createState() => _RoutePlannerScreenState();
}

class _RoutePlannerScreenState extends ConsumerState<RoutePlannerScreen> {
  final MapController _controller = MapController();

  /// When the tour starts, in minutes since midnight; null leaves its entries
  /// untimed. A saved tour opens on the time its first entry has.
  late int? _startMinutes = widget.editing?.startMinutes;

  /// The tour this screen plans: its own, so two planners never share one.
  late final _planner = tourPlannerProvider(widget.editing);

  /// What the map opens on: a saved tour's own points, else the trip's. An
  /// entry given its route may have no point yet, and then opens where its
  /// trip is rather than on the whole world.
  late final List<LatLng> _opensOn = switch (widget.editing?.tour.waypoints) {
    final waypoints? when waypoints.isNotEmpty => [
      for (final waypoint in waypoints) waypoint.position,
    ],
    _ => widget.nearby,
  };

  bool _saving = false;

  /// The waypoint the next tap on the map moves, or null when a tap adds one.
  ///
  /// Moved by a tap and not by a drag: the router is asked when a point is
  /// set, and a point being dragged is not set. The state is said in the panel
  /// for as long as it lasts, with the way out beside it.
  int? _moving;

  /// Which line the last tap landed on, filled in by `PolylineLayer` before
  /// the gesture around it reads it, as on the trip map.
  final _lineHits = ValueNotifier<LayerHitResult<int>?>(null);

  /// Whether the elevation profile is shown over the bottom of the map.
  bool _profileShown = false;

  /// The point of the profile the cursor stands on, drawn on the map. A
  /// notifier of its own, so a finger drawn across the profile redraws one
  /// marker and not the screen.
  final _scrub = ValueNotifier<ProfilePoint?>(null);

  /// The profile of the tour as it stands, worked out once per state of the
  /// planner rather than on every build: the chart keeps its cursor only while
  /// it is handed the same profile.
  TourPlannerState? _profiledState;
  LaidProfile _profile = LaidProfile.empty;

  LaidProfile _profileOf(TourPlannerState state) {
    if (!identical(state, _profiledState)) {
      _profiledState = state;
      final entries = state.entries;
      _profile = entries == null ? LaidProfile.empty : tourProfile(entries);
    }
    return _profile;
  }

  @override
  void dispose() {
    _lineHits.dispose();
    _scrub.dispose();
    super.dispose();
  }

  /// Whether the locate button is waiting for the reading it will set as a
  /// point. A tap on the map in the meantime answers the question instead, and
  /// the reading that turns up afterwards moves only the blue mark.
  bool _awaitingFix = false;

  /// Sets where the device is as the next point, or as where the point being
  /// moved goes, and centers the map there.
  ///
  /// A pointing act like a tap, as in the point picker: only the reading the
  /// press was waiting for is taken, so a receiver that goes on reading does
  /// not go on moving the tour.
  void _useMyLocation() {
    final fix = ref.read(deviceLocationProvider).fix;
    if (fix != null) {
      _placeAt(fix.position);
      centerOnFix(_controller, fix);
      return;
    }
    setState(() => _awaitingFix = true);
    ref.read(deviceLocationProvider.notifier).start();
  }

  /// A tap on the map away from any line or waypoint.
  void _onMapTap(LatLng point) {
    _awaitingFix = false;
    _placeAt(point);
  }

  /// Puts [point] into the tour: the waypoint being moved goes there, or else
  /// the next one is set there.
  void _placeAt(LatLng point) {
    final planner = ref.read(_planner.notifier);
    final moving = _moving;
    if (moving == null) {
      planner.addWaypoint(point);
      return;
    }
    planner.moveWaypoint(moving, point);
    setState(() => _moving = null);
  }

  /// A tap on a line: the section it landed in, unless a waypoint is waiting
  /// to be put down, which a line is as good a place for as any.
  Future<void> _onLineTap() async {
    final hit = _lineHits.value;
    if (hit == null || hit.hitValues.isEmpty) return;
    if (_moving != null) {
      _onMapTap(hit.coordinate);
      return;
    }
    final state = ref.read(_planner);
    final run = state.runs[hit.hitValues.first];
    final location = locateOnRun(
      state.tour,
      run,
      _linePoints(state, run),
      hit.coordinate,
    );
    if (location == null) return;
    final edit = await showAppSheet<_SectionEdit>(
      context,
      builder: (_) => _SectionSheet(mode: state.tour.modes[location.section]),
    );
    if (!mounted) return;
    final planner = ref.read(_planner.notifier);
    switch (edit) {
      case null:
        return;
      case _InsertPoint():
        planner.insertWaypoint(location.section, location.point);
      case _SetSectionMode(:final mode):
        planner.setSectionMode(
          location.section,
          plannerModeOf(mode, ref.read(_planner)),
        );
      case _ReloadSki():
        await planner.reloadSki();
    }
  }

  /// The line a run is drawn as: the router's, with a straight line for each
  /// section still waiting for its answer.
  List<LatLng> _linePoints(TourPlannerState state, TourRun run) => [
    for (final (index, line) in state.linesOf(run).indexed)
      ...index == 0 ? line.points : line.points.skip(1),
  ];

  Future<void> _save() async {
    setState(() => _saving = true);
    // Read now: the names are asked for after the save's first await.
    final l10n = AppLocalizations.of(context);
    final ids = await ref
        .read(_planner.notifier)
        .save(
          tripId: widget.tripId,
          date: widget.day,
          startMinutes: _startMinutes,
          alternativeId: widget.alternativeId,
          pisteColor: (difficulty) => pisteColorName(l10n, difficulty),
        );
    if (!mounted) return;
    if (ids == null) {
      setState(() => _saving = false);
      return;
    }
    Navigator.of(context).pop(true);
  }

  /// Picks the start time, opening on the one already set, else on where the
  /// day's entries leave off, else on the current time, as a new entry's
  /// planned times do.
  Future<void> _pickStartTime() async {
    final current = _startMinutes ?? widget.latestTime;
    final picked = await showTimePicker(
      context: context,
      initialTime: current == null
          ? TimeOfDay.now()
          : TimeOfDay(hour: current ~/ 60, minute: current % 60),
    );
    if (picked == null || !mounted) return;
    setState(() => _startMinutes = picked.hour * 60 + picked.minute);
  }

  /// Asks for a pace of one's own for the selected way of travel, as the
  /// figure it is thought of in ([paceFromInput]), and sets it.
  Future<void> _askOwnPace() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final state = ref.read(_planner);
    final mode = state.mode;
    final current = state.paceOf(mode);
    if (current == null) return;
    final typed = await showTextPromptDialog(
      context,
      title: l10n.routePaceOwn,
      helper: paceInputLabel(mode, l10n),
      suffix: paceUnit(mode),
      initial: paceInput(mode, current),
      confirmLabel: l10n.save,
      keyboardType: TextInputType.text,
    );
    if (typed == null || !mounted) return;
    final pace = paceFromInput(mode, typed);
    if (pace == null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            l10n.routePaceOutOfRange(
              paceFigure(mode, const Pace(Pace.min), l10n),
              paceFigure(mode, const Pace(Pace.max), l10n),
            ),
          ),
        ),
      );
      return;
    }
    ref.read(_planner.notifier).setPace(mode, pace);
  }

  Future<void> _editWaypoint(int index) async {
    final planner = ref.read(_planner.notifier);
    final waypoint = ref.read(_planner).tour.waypoints[index];
    final edit = await showAppSheet<_WaypointEdit>(
      context,
      builder: (_) => _WaypointSheet(waypoint: waypoint),
    );
    switch (edit) {
      case null:
        return;
      case _RemoveWaypoint():
        planner.removeWaypoint(index);
      case _MoveWaypoint():
        setState(() => _moving = index);
      case _ChangeWaypoint(:final waypoint):
        planner.updateWaypoint(index, waypoint);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final basemap = ref.watch(basemapProvider);
    final overlays = ref.watch(mapOverlaysProvider);
    final state = ref.watch(_planner);
    final location = ref.watch(deviceLocationProvider);
    reportLocationProblems(context, ref);
    listenForFirstFix(ref, (fix) {
      if (!_awaitingFix) return;
      _awaitingFix = false;
      _placeAt(fix.position);
      centerOnFix(_controller, fix);
    });
    final planner = ref.read(_planner.notifier);
    final tour = state.tour;
    final entries = state.entries;
    final profile = _profileOf(state);
    final profileShown = _profileShown && !profile.isEmpty;

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.routePlanTitle),
        actions: [
          TextButton(
            onPressed: entries == null || _saving ? null : _save,
            // Editing replaces what is there, which "add" would not say.
            child: Text(
              widget.editing?.isNew ?? true
                  ? l10n.connectionAddToDay
                  : l10n.save,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            // Without the system's bottom inset: the map does not reach the
            // foot of the screen, the panel below it does and takes the inset
            // itself. Left in, the attribution bar (and the profile over it)
            // added the navigation bar's height again and stood that much too
            // high, as it once did on the journey screen.
            child: MediaQuery.removePadding(
              context: context,
              removeBottom: true,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  FlutterMap(
                    mapController: _controller,
                    options: MapOptions(
                      minZoom: kMinMapZoom,
                      // See finite_camera.dart: a pinch can hand over a NaN.
                      cameraConstraint: const FiniteCamera(),
                      maxZoom: maxZoomOf(basemap),
                      initialCenter: _opensOn.isNotEmpty
                          ? _opensOn.first
                          : const LatLng(0, 0),
                      initialZoom: _opensOn.isNotEmpty ? 12 : 2,
                      initialCameraFit: _opensOn.length > 1
                          ? CameraFit.bounds(
                              bounds: LatLngBounds.fromPoints(_opensOn),
                              padding: const EdgeInsets.all(48),
                            )
                          : null,
                      interactionOptions: const InteractionOptions(
                        flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                      ),
                      onTap: (_, point) => _onMapTap(point),
                    ),
                    children: [
                      ...basemapTileLayers(
                        basemap,
                        overlays,
                        ref.watch(appVersionProvider),
                      ),
                      GestureDetector(
                        onTap: _onLineTap,
                        child: PolylineLayer<int>(
                          hitNotifier: _lineHits,
                          // A fingertip, not the stroke: the trip map's constant.
                          minimumHitbox: kLineHitbox,
                          polylines: [
                            for (final (index, run) in state.runs.indexed)
                              ..._linesOf(
                                state,
                                run,
                                index,
                                theme.colorScheme.surface,
                              ),
                          ],
                        ),
                      ),
                      MarkerLayer(
                        markers: [
                          for (final (index, waypoint)
                              in tour.waypoints.indexed)
                            Marker(
                              point: waypoint.position,
                              width: 44,
                              height: 44,
                              child: GestureDetector(
                                key: ValueKey('waypoint-$index'),
                                behavior: HitTestBehavior.opaque,
                                onTap: () => _editWaypoint(index),
                                child: _WaypointMark(
                                  number: index + 1,
                                  color: widget.color,
                                  // The ends are what a tour is read from.
                                  large:
                                      index == 0 ||
                                      index == tour.waypoints.length - 1 ||
                                      waypoint.splitsLeg,
                                  filled: waypoint.isPlace,
                                  moving: index == _moving,
                                ),
                              ),
                            ),
                        ],
                      ),
                      // Where the device is: context for the tour, and the point
                      // the locate button sets. Under the tour's own marks.
                      const DeviceLocationLayer(),
                      // Where the point of the profile under the cursor is.
                      ValueListenableBuilder(
                        valueListenable: _scrub,
                        builder: (context, point, _) => MarkerLayer(
                          markers: [
                            if (point != null)
                              Marker(
                                point: point.position,
                                width: 22,
                                height: 22,
                                child: const IgnorePointer(child: _ScrubMark()),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Positioned(
                    top: 12,
                    right: 12 + MediaQuery.paddingOf(context).right,
                    child: Column(
                      children: [
                        MapZoomButtons(
                          controller: _controller,
                          basemap: basemap,
                          zoomInTooltip: l10n.mapZoomIn,
                          zoomOutTooltip: l10n.mapZoomOut,
                        ),
                        const SizedBox(height: 8),
                        MapRoundButton(
                          icon: Icons.my_location,
                          tooltip: _moving == null
                              ? l10n.routePlanUseMyLocation
                              : l10n.mapUseMyLocation,
                          onPressed: _useMyLocation,
                          busy: location.locating,
                        ),
                        const SizedBox(height: 8),
                        const MapStyleButton(),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // Over the map rather than in a sheet: the map is what
                        // the profile is read against, and a sheet's scrim would
                        // hide it.
                        if (profileShown)
                          Material(
                            key: const ValueKey('profile-overlay'),
                            color: theme.colorScheme.surface.withValues(
                              alpha: 0.94,
                            ),
                            child: Padding(
                              padding: EdgeInsets.fromLTRB(
                                12 + MediaQuery.paddingOf(context).left,
                                8,
                                12 + MediaQuery.paddingOf(context).right,
                                4,
                              ),
                              child: ElevationProfileChart(
                                profile: profile,
                                color: widget.color,
                                height: 96,
                                onScrub: (point) => _scrub.value = point,
                              ),
                            ),
                          ),
                        MapAttributionBar(
                          basemap: basemap,
                          overlays: overlays,
                          // The routes are BRouter's, computed on OpenStreetMap
                          // data, whichever style the map is drawn in, as are a
                          // ski run's pistes; a wrong way is often wrong data,
                          // and overpass-api.de's terms ask for a way to report
                          // it. The heights of a ski run or a straight line are
                          // Mapterhorn's, whose sources ask to be credited.
                          extra: [
                            osmAttribution,
                            (label: l10n.attributionBrouter, url: kBrouterUrl),
                            (
                              label: l10n.attributionFixTheMap,
                              url: kOsmFixTheMapUrl,
                            ),
                            if (state.tour.modes.any(
                              (m) => m is SkiMode || m is StraightMode,
                            ))
                              (
                                label: l10n.attributionMapterhorn,
                                url: kMapterhornAttributionUrl,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          _PlannerPanel(
            state: state,
            startMinutes: _startMinutes,
            onSelectMode: (mode) =>
                planner.selectMode(plannerModeOf(mode, ref.read(_planner))),
            onSkiDifficulty: planner.setSkiDifficulty,
            onPace: (pace) => planner.setPace(ref.read(_planner).mode, pace),
            onOwnPace: _askOwnPace,
            onRetry: planner.retry,
            onPickStartTime: _pickStartTime,
            moving: _moving != null,
            onCancelMove: () => setState(() => _moving = null),
            profileShown: profileShown,
            onToggleProfile: profile.isEmpty
                ? null
                : () => setState(() {
                    _profileShown = !_profileShown;
                    _scrub.value = null;
                  }),
            onShowPoints: tour.waypoints.isEmpty
                ? null
                : () => showAppSheet<void>(
                    context,
                    builder: (_) =>
                        _PointsSheet(planner: _planner, color: widget.color),
                  ),
          ),
        ],
      ),
    );
  }

  /// One run's line. Dashed like every line that is a proposal and not a
  /// record; a section still waiting for its answer is a thin dotted chord,
  /// so it reads as "not known yet" rather than as the way, beside the
  /// sections of the run that are known.
  List<Polyline<int>> _linesOf(
    TourPlannerState state,
    TourRun run,
    int index,
    Color casing,
  ) => [
    for (final (:points, :known) in state.linesOf(run))
      Polyline<int>(
        points: points,
        hitValue: index,
        strokeWidth: known ? 3.5 : 2,
        pattern: known
            ? StrokePattern.dashed(segments: const [7, 5])
            : const StrokePattern.dotted(),
        color: known ? widget.color : const Color(0xFF5F6368),
        borderStrokeWidth: known ? 2 : 0,
        borderColor: casing,
      ),
  ];
}

/// A waypoint: its number in the tour on a ringed disc in map colors. The ring
/// is heavier where a leg ends, and the disc is filled where the point is a
/// place of its own.
///
/// Numbered so that a point in the list of waypoints can be found on the map,
/// most of them having no name to go by.
class _WaypointMark extends StatelessWidget {
  const _WaypointMark({
    required this.number,
    required this.color,
    required this.large,
    required this.filled,
    this.moving = false,
  });

  final int number;
  final Color color;
  final bool large;
  final bool filled;

  /// Whether this is the waypoint the next tap moves: drawn dark, so the one
  /// being moved is the one that stands out.
  final bool moving;

  @override
  Widget build(BuildContext context) {
    const ink = Color(0xFF202124);
    const paper = Color(0xFFFFFFFF);
    final fill = moving ? ink : (filled ? color : paper);
    // A trip's accent is the user's choice and may be pale: the number takes
    // whichever of the two reads on it.
    final onFill = ThemeData.estimateBrightnessForColor(fill) == Brightness.dark
        ? paper
        : ink;
    return Center(
      child: Container(
        width: 24,
        height: 24,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: fill,
          shape: BoxShape.circle,
          border: Border.all(
            color: moving || filled ? paper : color,
            width: large || moving ? 3 : 2,
          ),
          boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 2)],
        ),
        child: Text(
          '$number',
          style: TextStyle(
            color: onFill,
            fontSize: 11,
            height: 1,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}

/// Below the map: the mode the next section takes, what the tour adds up to
/// (or what is in its way), the list of its points and its start time.
class _PlannerPanel extends StatelessWidget {
  const _PlannerPanel({
    required this.state,
    required this.startMinutes,
    required this.onSelectMode,
    required this.onSkiDifficulty,
    required this.onPace,
    required this.onOwnPace,
    required this.onRetry,
    required this.onPickStartTime,
    required this.moving,
    required this.onCancelMove,
    required this.onShowPoints,
    required this.profileShown,
    required this.onToggleProfile,
  });

  /// Shows or hides the tour's elevation profile over the map. Null while the
  /// tour is not complete or none of its legs has heights.
  final VoidCallback? onToggleProfile;
  final bool profileShown;

  /// Opens the list of waypoints, where one is removed and their order is
  /// changed. Null while there is none.
  final VoidCallback? onShowPoints;

  /// Whether a waypoint is waiting to be put down. The panel then says that
  /// and how to call it off, with the chips at rest, and keeps its height: a
  /// map that changed size now would shift under the finger about to tap it.
  final bool moving;
  final VoidCallback onCancelMove;

  final TourPlannerState state;
  final int? startMinutes;
  final ValueChanged<SectionMode> onSelectMode;
  final ValueChanged<PisteDifficulty> onSkiDifficulty;

  /// Sets the pace of the selected way of travel, for the whole tour.
  final ValueChanged<Pace> onPace;

  /// Asks for a pace of one's own, as a speed for the selected way of travel.
  final VoidCallback onOwnPace;
  final VoidCallback onRetry;
  final VoidCallback onPickStartTime;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Material(
      color: theme.colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    for (final mode in kPlannerModes)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          avatar: Icon(plannerModeIcon(mode), size: 18),
                          label: Text(plannerModeLabel(mode, l10n)),
                          selected: samePlannerMode(mode, state.mode),
                          onSelected: moving ? null : (_) => onSelectMode(mode),
                        ),
                      ),
                  ],
                ),
              ),
              // Both lines keep their height whatever they say: the panel sits
              // under the map, and a panel that grew by a line would shift the
              // map under a finger on its way to it.
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: _status(context, l10n, theme),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: switch ((state.mode, state.paceOf(state.mode))) {
                  (SkiMode(:final maxDifficulty), final pace?) => Row(
                    children: [
                      _skiDifficulty(l10n, muted, maxDifficulty),
                      const SizedBox(width: 16),
                      _pace(l10n, muted, state.mode, pace),
                    ],
                  ),
                  (StraightMode(), _) => Text(
                    l10n.routePlanStraightHint,
                    style: muted,
                  ),
                  (_, final pace?) => _pace(l10n, muted, state.mode, pace),
                  _ => Text('', style: muted),
                },
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  children: [
                    if (moving)
                      TextButton(
                        onPressed: onCancelMove,
                        child: Text(l10n.cancel),
                      )
                    else ...[
                      IconButton(
                        onPressed: onShowPoints,
                        icon: const Icon(Icons.format_list_numbered),
                        tooltip: l10n.routePlanPoints,
                      ),
                      IconButton(
                        onPressed: onToggleProfile,
                        isSelected: profileShown,
                        icon: const Icon(Icons.area_chart_outlined),
                        selectedIcon: const Icon(Icons.area_chart),
                        tooltip: l10n.elevationProfile,
                      ),
                      const Spacer(),
                      TextButton.icon(
                        onPressed: onPickStartTime,
                        icon: const Icon(Icons.schedule, size: 18),
                        label: Text(
                          startMinutes == null
                              ? l10n.routePlanStartTime
                              : l10n.routePlanStartsAt(
                                  formatMinutes(startMinutes),
                                ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The grade the tour's ski runs are held to, to change in place: a line no
  /// taller than the hint it stands in for.
  Widget _skiDifficulty(
    AppLocalizations l10n,
    TextStyle? style,
    PisteDifficulty selected,
  ) => Row(
    children: [
      Text(l10n.routeSkiDifficulty, style: style),
      const SizedBox(width: 4),
      PopupMenuButton<PisteDifficulty>(
        enabled: !moving,
        initialValue: selected,
        onSelected: onSkiDifficulty,
        tooltip: l10n.routeSkiDifficulty,
        itemBuilder: (_) => [
          for (final difficulty in kPlannerSkiDifficulties)
            PopupMenuItem(
              value: difficulty,
              child: Text(skiDifficultyLabel(difficulty, l10n)),
            ),
        ],
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              skiDifficultyLabel(selected, l10n),
              style: style?.copyWith(fontWeight: FontWeight.w600),
            ),
            Icon(Icons.arrow_drop_down, size: 16, color: style?.color),
          ],
        ),
      ),
    ],
  );

  Widget _pace(
    AppLocalizations l10n,
    TextStyle? style,
    SectionMode mode,
    Pace selected,
  ) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(l10n.routePace, style: style),
      const SizedBox(width: 4),
      PopupMenuButton<Pace>(
        enabled: !moving,
        initialValue: selected.isPreset ? selected : null,
        onSelected: (pace) =>
            identical(pace, _ownPace) ? onOwnPace() : onPace(pace),
        tooltip: l10n.routePace,
        itemBuilder: (_) => [
          for (final pace in Pace.presets)
            PopupMenuItem(
              value: pace,
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(paceLabel(mode, pace, l10n)),
                subtitle: Text(paceDetail(mode, pace, l10n)),
              ),
            ),
          const PopupMenuDivider(),
          PopupMenuItem(value: _ownPace, child: Text(l10n.routePaceOwn)),
        ],
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              paceLabel(mode, selected, l10n),
              style: style?.copyWith(fontWeight: FontWeight.w600),
            ),
            Icon(Icons.arrow_drop_down, size: 16, color: style?.color),
          ],
        ),
      ),
    ],
  );

  /// One line saying where the tour stands: refused, being routed, complete
  /// with its totals, or what to do next.
  Widget _status(BuildContext context, AppLocalizations l10n, ThemeData theme) {
    if (moving) return Text(l10n.routePlanMoveHint);
    final failure = state.failure;
    if (failure != null) {
      return Row(
        children: [
          Expanded(
            child: Text(
              routeFailureText(failure, l10n),
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
          TextButton(onPressed: onRetry, child: Text(l10n.connectionRetry)),
        ],
      );
    }
    if (state.routing) {
      return Row(
        children: [
          const SizedBox.square(
            dimension: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              state.routingSki
                  ? l10n.routePlanLoadingPistes
                  : l10n.routePlanRouting,
            ),
          ),
        ],
      );
    }
    final entries = state.entries;
    if (entries != null) {
      final totals = tourTotals(entries, paces: state.paces);
      final style = theme.textTheme.titleMedium?.copyWith(
        fontFeatures: const [FontFeature.tabularFigures()],
      );
      // The duration wears a clock and is written "1 h 35 min": beside two
      // figures in meters, the compact "1h 35m" read as a third distance.
      return Text.rich(
        TextSpan(
          children: [
            TextSpan(text: formatTourTotals(totals)),
            if (totals.duration case final duration?) ...[
              const TextSpan(text: ' · '),
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Icon(Icons.schedule, size: 18, color: style?.color),
              ),
              TextSpan(
                text:
                    ' ${formatStayDuration(l10n, (duration.inSeconds / 60).ceil())}',
              ),
              if (totals.withoutFerry)
                TextSpan(text: ' ${l10n.routePlanPlusFerry}'),
            ],
          ],
        ),
        style: style,
      );
    }
    // An entry given its route asks for its ends by their names; where it
    // has none, as for any tour.
    if (state.nextAdoptedName case final name?) {
      return Text(l10n.routePlanHintEnd(name));
    }
    return Text(
      state.tour.waypoints.isEmpty
          ? l10n.routePlanHintStart
          : l10n.routePlanHintNext,
    );
  }
}

/// A tour's length and climb on one line: `12 km · ↑ 850 m · ↓ 850 m`, with
/// the climb or the descent left out when the tour has none. The duration is
/// written beside it by the panel, behind a clock.
String formatTourTotals(TourTotals totals) => [
  formatDistance(totals.lengthMeters),
  if (totals.ascentMeters case final ascent?) '↑ ${ascent.round()} m',
  if (totals.descentMeters case final descent?) '↓ ${descent.round()} m',
].join(' · ');

String plannerModeLabel(SectionMode mode, AppLocalizations l10n) =>
    switch (mode) {
      RoutedMode(:final profile) => switch (profile) {
        RouteProfile.foot => l10n.routeProfileFoot,
        RouteProfile.run => l10n.routeProfileRun,
        RouteProfile.bike => l10n.routeProfileBike,
        RouteProfile.roadBike => l10n.routeProfileRoadBike,
        RouteProfile.gravelBike => l10n.routeProfileGravelBike,
        RouteProfile.mountainBike => l10n.routeProfileMountainBike,
        RouteProfile.car => l10n.routeProfileCar,
      },
      SkiMode() => l10n.routeModeSki,
      StraightMode() => l10n.routeModeStraight,
    };

/// The menu entry that asks for a pace of one's own: no pace a user can
/// pick, so it cannot be mistaken for one.
const Pace _ownPace = Pace(0);

/// What the planner calls a pace: a preset's name, or one's own as its figure
/// ([paceFigure]).
String paceLabel(SectionMode mode, Pace pace, AppLocalizations l10n) =>
    switch (pace) {
      Pace.leisurely => l10n.routePaceLeisurely,
      Pace.easy => l10n.routePaceEasy,
      Pace.average => l10n.routePaceAverage,
      Pace.brisk => l10n.routePaceBrisk,
      Pace.fast => l10n.routePaceFast,
      _ => paceFigure(mode, pace, l10n),
    };

/// The figure [pace] is thought of in for [mode]: a walking speed or a
/// descent speed in km/h, a running pace in min/km, a share of the router's
/// estimate in percent.
String paceFigure(SectionMode mode, Pace pace, AppLocalizations l10n) =>
    switch (mode) {
      RoutedMode(profile: RouteProfile.foot) => l10n.routePaceKmh(
        _kmh(kHikingSpeed * pace.factor),
      ),
      RoutedMode(profile: RouteProfile.run) => l10n.routePaceMinPerKm(
        _minPerKm(kRunningSpeed * pace.factor),
      ),
      SkiMode() => l10n.routePaceKmh(_kmh(kDescentSpeed * 3.6 * pace.factor)),
      _ => l10n.routePacePercent((pace.factor * 100).round()),
    };

/// What [pace] means for [mode], in figures, under its name in the menu: on
/// foot the climb too, on skis that it is the descents.
String paceDetail(SectionMode mode, Pace pace, AppLocalizations l10n) =>
    switch (mode) {
      RoutedMode(profile: RouteProfile.foot) => l10n.routePaceFoot(
        _kmh(kHikingSpeed * pace.factor),
        (kHikingAscentPerHour * pace.factor).round(),
      ),
      SkiMode() => l10n.routePaceSki(_kmh(kDescentSpeed * 3.6 * pace.factor)),
      RoutedMode(profile: RouteProfile.run) => paceFigure(mode, pace, l10n),
      _ => l10n.routePaceShare((pace.factor * 100).round()),
    };

/// What the field for a pace of one's own asks for.
String paceInputLabel(SectionMode mode, AppLocalizations l10n) =>
    switch (mode) {
      RoutedMode(profile: RouteProfile.foot) => l10n.routePaceOwnFoot,
      RoutedMode(profile: RouteProfile.run) => l10n.routePaceOwnRun,
      SkiMode() => l10n.routePaceOwnSki,
      _ => l10n.routePaceOwnShare,
    };

/// The unit a pace of one's own is typed in for [mode] ([paceFromInput]).
String paceUnit(SectionMode mode) => switch (mode) {
  RoutedMode(profile: RouteProfile.foot) || SkiMode() => 'km/h',
  RoutedMode(profile: RouteProfile.run) => 'min/km',
  _ => '%',
};

/// [pace] as the field for one's own shows it: the figure without its unit.
String paceInput(SectionMode mode, Pace pace) => switch (mode) {
  RoutedMode(profile: RouteProfile.foot) => _kmh(kHikingSpeed * pace.factor),
  RoutedMode(profile: RouteProfile.run) => _minPerKm(
    kRunningSpeed * pace.factor,
  ),
  SkiMode() => _kmh(kDescentSpeed * 3.6 * pace.factor),
  _ => '${(pace.factor * 100).round()}',
};

/// Reads what was typed as a pace of one's own for [mode]: km/h on foot and
/// on skis, min/km running (`5:30` or `5.5`), percent by bike; a comma for
/// the decimal point too. Null for what is no figure, or one outside
/// [Pace.min] to [Pace.max].
Pace? paceFromInput(SectionMode mode, String text) {
  final value = text.trim().replaceAll(',', '.');
  final double? factor;
  if (mode case RoutedMode(profile: RouteProfile.run)) {
    final minutes = _minutes(value);
    factor = minutes == null || minutes <= 0
        ? null
        : 60 / minutes / kRunningSpeed;
  } else {
    final number = double.tryParse(value);
    final standard = switch (mode) {
      RoutedMode(profile: RouteProfile.foot) => kHikingSpeed,
      SkiMode() => kDescentSpeed * 3.6,
      _ => 100.0,
    };
    factor = number == null ? null : number / standard;
  }
  return factor == null ? null : Pace.of(factor);
}

/// Minutes a kilometer from `5:30` or `5.5`; null for anything else.
double? _minutes(String value) {
  final parts = value.split(':');
  if (parts.length == 1) return double.tryParse(value);
  if (parts.length != 2 || parts[1].length != 2) return null;
  final minutes = int.tryParse(parts[0]);
  final seconds = int.tryParse(parts[1]);
  if (minutes == null || seconds == null || seconds >= 60) return null;
  return minutes + seconds / 60;
}

String _kmh(double value) => value.toStringAsFixed(1);

/// A running speed in km/h as minutes and seconds a kilometer.
String _minPerKm(double kmh) {
  final seconds = (3600 / kmh).round();
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

/// What the planner calls a grade a ski run is held to.
String skiDifficultyLabel(PisteDifficulty difficulty, AppLocalizations l10n) =>
    switch (difficulty) {
      PisteDifficulty.novice || PisteDifficulty.easy => l10n.routeSkiUpToEasy,
      PisteDifficulty.intermediate => l10n.routeSkiUpToIntermediate,
      PisteDifficulty.advanced => l10n.routeSkiUpToAdvanced,
      PisteDifficulty.expert => l10n.routeSkiAllPistes,
      PisteDifficulty.freeride ||
      PisteDifficulty.extreme => l10n.routeSkiWithFreeride,
    };

IconData plannerModeIcon(SectionMode mode) => switch (mode) {
  RoutedMode(:final profile) => switch (profile) {
    RouteProfile.foot => Icons.directions_walk,
    RouteProfile.run => Icons.directions_run,
    RouteProfile.bike => Icons.directions_bike,
    RouteProfile.roadBike => Icons.pedal_bike,
    RouteProfile.gravelBike => Icons.pedal_bike,
    RouteProfile.mountainBike => Icons.terrain,
    RouteProfile.car => Icons.directions_car,
  },
  SkiMode() => Icons.downhill_skiing,
  StraightMode() => Icons.show_chart,
};

String routeFailureText(RouteEngineFailure failure, AppLocalizations l10n) =>
    switch (failure) {
      RouteEngineFailure.unreachable => l10n.routeFailureUnreachable,
      RouteEngineFailure.noRoute => l10n.routeFailureNoRoute,
      RouteEngineFailure.gaveUp => l10n.routeFailureGaveUp,
      RouteEngineFailure.busy => l10n.routeFailureBusy,
      RouteEngineFailure.tooLarge => l10n.routeFailureTooLarge,
      RouteEngineFailure.failed => l10n.routeFailureFailed,
    };

/// What the waypoint sheet answers with.
sealed class _WaypointEdit {
  const _WaypointEdit();
}

class _RemoveWaypoint extends _WaypointEdit {
  const _RemoveWaypoint();
}

class _MoveWaypoint extends _WaypointEdit {
  const _MoveWaypoint();
}

class _ChangeWaypoint extends _WaypointEdit {
  const _ChangeWaypoint(this.waypoint);

  final TourWaypoint waypoint;
}

/// One waypoint's name, whether it is a place of its own and how long the tour
/// stays there, and its removal.
class _WaypointSheet extends StatefulWidget {
  const _WaypointSheet({required this.waypoint});

  final TourWaypoint waypoint;

  @override
  State<_WaypointSheet> createState() => _WaypointSheetState();
}

class _WaypointSheetState extends State<_WaypointSheet> {
  late final TextEditingController _name = TextEditingController(
    text: widget.waypoint.name,
  );
  late bool _isPlace = widget.waypoint.isPlace;
  late final TextEditingController _hours = _figure(
    widget.waypoint.stayMinutes ~/ 60,
  );
  late final TextEditingController _minutes = _figure(
    widget.waypoint.stayMinutes % 60,
  );

  /// A field holding [value], empty for 0.
  static TextEditingController _figure(int value) =>
      TextEditingController(text: value == 0 ? null : '$value');

  /// The stay as typed. More than 59 minutes are taken as they are: "90" in
  /// the minutes is an hour and a half.
  int get _stayMinutes =>
      (int.tryParse(_hours.text) ?? 0) * 60 +
      (int.tryParse(_minutes.text) ?? 0);

  @override
  void dispose() {
    _name.dispose();
    _hours.dispose();
    _minutes.dispose();
    super.dispose();
  }

  // Clear of the navigation bar, which a sheet leaves to its body.
  @override
  Widget build(BuildContext context) => SafeArea(child: _content(context));

  Widget _content(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        16 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.routeWaypointTitle, style: theme.textTheme.titleLarge),
          const SizedBox(height: 12),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(labelText: l10n.routeWaypointName),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.routeWaypointAsPlace),
            value: _isPlace,
            onChanged: (value) => setState(() => _isPlace = value),
          ),
          if (_isPlace) _stayRow(l10n, theme),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => Navigator.of(context).pop(const _MoveWaypoint()),
              icon: const Icon(Icons.open_with, size: 18),
              label: Text(l10n.routeWaypointMove),
            ),
          ),
          const SizedBox(height: 8),
          // A Wrap, so the two part onto two lines where one is too narrow
          // for both.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 4,
            children: [
              TextButton(
                onPressed: () =>
                    Navigator.of(context).pop(const _RemoveWaypoint()),
                style: TextButton.styleFrom(
                  foregroundColor: theme.colorScheme.error,
                ),
                child: Text(l10n.routeWaypointRemove),
              ),
              FilledButton(
                onPressed: () {
                  final name = _name.text.trim();
                  Navigator.of(context).pop(
                    _ChangeWaypoint(
                      TourWaypoint(
                        widget.waypoint.position,
                        name: name.isEmpty ? null : name,
                        isPlace: _isPlace,
                        stayMinutes: _isPlace ? _stayMinutes : 0,
                        key: widget.waypoint.key,
                      ),
                    ),
                  );
                },
                child: Text(l10n.save),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// How long the tour stays at the place, in hours and minutes.
  Widget _stayRow(AppLocalizations l10n, ThemeData theme) {
    Widget field(String key, TextEditingController controller, String label) =>
        SizedBox(
          width: 88,
          child: TextField(
            key: ValueKey(key),
            controller: controller,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(3),
            ],
            decoration: InputDecoration(labelText: label),
          ),
        );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              l10n.routeWaypointStay,
              style: theme.textTheme.bodyLarge,
            ),
          ),
          const SizedBox(width: 8),
          field('stay-hours', _hours, l10n.routeWaypointStayHours),
          const SizedBox(width: 8),
          field('stay-minutes', _minutes, l10n.routeWaypointStayMinutes),
        ],
      ),
    );
  }
}

/// What the section sheet answers with.
sealed class _SectionEdit {
  const _SectionEdit();
}

class _InsertPoint extends _SectionEdit {
  const _InsertPoint();
}

class _SetSectionMode extends _SectionEdit {
  const _SetSectionMode(this.mode);

  final SectionMode mode;
}

class _ReloadSki extends _SectionEdit {
  const _ReloadSki();
}

/// One section of the tour: how it is traveled, and setting a point into it
/// where the line was tapped.
class _SectionSheet extends StatelessWidget {
  const _SectionSheet({required this.mode});

  /// How the section is traveled now.
  final SectionMode mode;

  // Clear of the navigation bar, which a sheet leaves to its body.
  @override
  Widget build(BuildContext context) => SafeArea(child: _content(context));

  Widget _content(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(l10n.routeSectionTitle, style: theme.textTheme.titleLarge),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final option in kPlannerModes)
                ChoiceChip(
                  avatar: Icon(plannerModeIcon(option), size: 18),
                  label: Text(plannerModeLabel(option, l10n)),
                  selected: samePlannerMode(option, mode),
                  onSelected: (_) =>
                      Navigator.of(context).pop(_SetSectionMode(option)),
                ),
            ],
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: () => Navigator.of(context).pop(const _InsertPoint()),
            icon: const Icon(Icons.add_location_alt_outlined, size: 18),
            label: Text(l10n.routeSectionAddPoint),
          ),
          if (mode is SkiMode)
            TextButton.icon(
              onPressed: () => Navigator.of(context).pop(const _ReloadSki()),
              icon: const Icon(Icons.refresh, size: 18),
              label: Text(l10n.routeSkiReload),
            ),
        ],
      ),
    );
  }
}

/// The waypoints in order, to remove one or to change that order by dragging.
///
/// Watches the tour itself, so a drop or a removal is the change: the list
/// and the map behind it follow at once, and the router is asked about the
/// runs that made. Removing lives here, on each point, rather than as one
/// button taking the last: the unit an act applies to is where it is offered.
class _PointsSheet extends ConsumerWidget {
  const _PointsSheet({required this.planner, required this.color});

  /// The tour of the screen that opened this list.
  final NotifierProvider<TourPlannerController, TourPlannerState> planner;
  final Color color;

  // Clear of the navigation bar, which a sheet leaves to its body.
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      SafeArea(child: _content(context, ref));

  Widget _content(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final tour = ref.watch(planner).tour;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(l10n.routePlanPoints, style: theme.textTheme.titleLarge),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            l10n.routePlanPointsHint,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        Flexible(
          child: ReorderableListView(
            shrinkWrap: true,
            buildDefaultDragHandles: false,
            padding: const EdgeInsets.only(bottom: 16),
            // newIndex is already adjusted for the removal at oldIndex.
            onReorderItem: ref.read(planner.notifier).reorderWaypoint,
            children: [
              for (final (index, waypoint) in tour.waypoints.indexed)
                ListTile(
                  key: ValueKey('point-$index'),
                  leading: SizedBox.square(
                    dimension: 28,
                    child: _WaypointMark(
                      number: index + 1,
                      color: color,
                      large: true,
                      filled: waypoint.isPlace,
                    ),
                  ),
                  title: Text(
                    waypoint.isNamed
                        ? waypoint.name!.trim()
                        : formatCoordinates(waypoint.position),
                  ),
                  // What a point keeps when it is moved: how it is reached, and
                  // how long the tour stays there.
                  subtitle: Text(
                    [
                      index == 0
                          ? l10n.routePointStart
                          : plannerModeLabel(tour.modes[index - 1], l10n),
                      if (waypoint.stayMinutes > 0)
                        l10n.routePointStay(
                          formatStayDuration(l10n, waypoint.stayMinutes),
                        ),
                    ].join(' · '),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        key: ValueKey('point-remove-$index'),
                        icon: const Icon(Icons.delete_outline),
                        color: theme.colorScheme.error,
                        tooltip: l10n.routeWaypointRemove,
                        onPressed: () {
                          ref.read(planner.notifier).removeWaypoint(index);
                          // An empty list has nothing left to offer.
                          if (tour.waypoints.length == 1) {
                            Navigator.of(context).pop();
                          }
                        },
                      ),
                      ReorderableDragStartListener(
                        key: ValueKey('point-handle-$index'),
                        index: index,
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8),
                          child: Icon(Icons.drag_handle),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The point of the profile under the cursor, on the map: ink on a white
/// ring, in map colors like every mark here, and neither the reserved red nor
/// the device's blue.
class _ScrubMark extends StatelessWidget {
  const _ScrubMark();

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      key: const ValueKey('profile-scrub-mark'),
      width: 16,
      height: 16,
      decoration: BoxDecoration(
        color: const Color(0xFF202124),
        shape: BoxShape.circle,
        border: Border.all(color: const Color(0xFFFFFFFF), width: 3),
        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 2)],
      ),
    ),
  );
}
