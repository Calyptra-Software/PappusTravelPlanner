import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/clock.dart';
import '../../../core/format/distance_format.dart';
import '../../../core/platform/screen_awake.dart';
import '../../../core/providers.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/route_plan.dart';
import '../../../data/database/tables.dart';
import '../../../l10n/app_localizations.dart';
import '../../itinerary/application/itinerary_providers.dart';
import '../../map/basemap_provider.dart';
import '../../map/finite_camera.dart';
import '../../map/location/device_location.dart';
import '../../map/map_features.dart';
import '../../map/widgets/device_location_overlay.dart';
import '../../map/widgets/map_overlays.dart';
import '../application/route_engine.dart';
import '../application/route_planner_providers.dart';
import '../domain/navigation.dart';
import '../domain/route_profile.dart';
import '../domain/route_turn.dart';
import 'plan_status.dart';
import 'route_planner_screen.dart' show routeFailureText;

/// Within how many meters of a cue the phone vibrates for it, once.
const double kCueAlertMeters = 40;

/// The zoom the map follows the traveler at: streets and paths to be told
/// apart, the next turn in view.
const double kNavigationZoom = 17;

/// The legs of a route among [legs], in order, as navigation reads them: each
/// leg the route planner laid out, with its planned line from [tracks] (the
/// chord between its ends where none is stored), the turns its plan keeps, and
/// for a leg of a ski run what it is. A leg the planner did not lay out is
/// left out.
List<NavLeg> navLegsOf(
  List<ItineraryItem> legs,
  Map<int, List<TrackLine>> tracks,
) => [
  for (final leg in legs)
    if (leg.kind == ItemKind.transport)
      if (decodeRoutePlan(leg.routePlan) case final plan? when plan.isLeg)
        if (_lineOf(leg, tracks[leg.id] ?? const []) case final points?)
          NavLeg(
            points: points,
            // Named by point of the stored line, so only on it.
            turns: points.length > 2
                ? [
                    for (final turn in plan.turns)
                      if (TurnKind.byName(turn.kind) case final kind?)
                        if (turn.index >= 0 && turn.index < points.length)
                          RouteTurn(turn.index, kind, exit: turn.exit),
                  ]
                : const [],
            ride: switch (plan.part) {
              null || 'descent' || 'walk' => null,
              final lift => (
                name: leg.title,
                mode: TransportMode.values.asNameMap()[lift],
              ),
            },
            descent: plan.part == 'descent' ? (name: leg.title) : null,
          ),
];

/// The line a planned leg is navigated along: its stored routed or drawn
/// line, else the chord between its ends. Null without either.
List<LatLng>? _lineOf(ItineraryItem leg, List<TrackLine> tracks) {
  for (final source in [TrackSource.routed, TrackSource.drawn]) {
    for (final track in tracks) {
      if (track.source == source && track.points.length > 1) {
        return track.points;
      }
    }
  }
  if (leg.fromLat == null ||
      leg.fromLon == null ||
      leg.toLat == null ||
      leg.toLon == null) {
    return null;
  }
  return [LatLng(leg.fromLat!, leg.fromLon!), LatLng(leg.toLat!, leg.toLon!)];
}

/// The profile the way back to the route is asked with: the one the route's
/// first leg laid out by the router was, or none when every leg is a ski run
/// or drawn by hand, whose way back no router knows.
RouteProfile? navigationProfileOf(List<ItineraryItem> legs) {
  for (final leg in legs) {
    final plan = decodeRoutePlan(leg.routePlan);
    if (plan == null || !plan.isLeg || plan.ski != null || plan.straight) {
      continue;
    }
    if (RouteProfile.byName(plan.profile) case final profile?) return profile;
  }
  return null;
}

/// Opens navigation along the route the trip's entries [legIds] are.
Future<void> openNavigation(
  BuildContext context, {
  required int tripId,
  required List<int> legIds,
  Color? color,
}) => Navigator.of(context).push(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) =>
        NavigationScreen(tripId: tripId, legIds: legIds, color: color),
  ),
);

/// Navigating a planned route: the map follows the traveler, the next cue is
/// said with how far it is, and where the plan has them; off the route it
/// says so and offers the way back, asked of the router only on the press.
///
/// While open the screen stays on (`ScreenAwake`); the position is the map's
/// own (`deviceLocationProvider`), started by the press that opened this.
class NavigationScreen extends ConsumerStatefulWidget {
  const NavigationScreen({
    super.key,
    required this.tripId,
    required this.legIds,
    this.color,
  });

  final int tripId;
  final List<int> legIds;
  final Color? color;

  @override
  ConsumerState<NavigationScreen> createState() => _NavigationScreenState();
}

class _NavigationScreenState extends ConsumerState<NavigationScreen> {
  final MapController _controller = MapController();
  final ScreenAwake _awake = const ScreenAwake();

  /// Where the traveler was last put on the route, in meters along it.
  double? _along;

  /// Where they were last put on the way back, while there is one.
  double? _backAlong;

  /// The way back to the route the router gave on the press, until the route
  /// is reached again.
  NavRoute? _back;

  bool _asking = false;
  String? _backProblem;

  /// Whether the camera follows the traveler; a drag of the map ends it.
  bool _following = true;

  /// The cue the phone last vibrated for, by where it is.
  double? _alerted;

  /// The route as the last build laid it out, which a new fix is put on.
  NavRoute? _route;

  /// Where the last fix was put: on the route, or on the way back to it.
  NavFix? _onRoute;
  NavFix? _onBack;

  @override
  void initState() {
    super.initState();
    _awake.set(true);
    ref.listenManual(deviceLocationProvider, (_, next) {
      if (next.fix case final fix?) _place(fix);
    });
    // The press that opened navigation is a press for the position too.
    Future.microtask(() {
      if (mounted) ref.read(deviceLocationProvider.notifier).start();
    });
  }

  @override
  void dispose() {
    _awake.set(false);
    super.dispose();
  }

  static bool _byHand(MapEvent event) => switch (event.source) {
    MapEventSource.dragStart ||
    MapEventSource.onDrag ||
    MapEventSource.multiFingerGestureStart ||
    MapEventSource.onMultiFinger ||
    MapEventSource.doubleTap ||
    MapEventSource.flingAnimationController => true,
    _ => false,
  };

  /// Asks the router once for the way from [from] back to [route], to the
  /// point of it nearest ahead of where the traveler last was on it.
  Future<void> _askWayBack(
    NavRoute route,
    LatLng from,
    RouteProfile profile,
    AppLocalizations l10n,
  ) async {
    final to = _rejoinPoint(route, from, _along ?? 0);
    setState(() {
      _asking = true;
      _backProblem = null;
    });
    try {
      final path = await ref
          .read(routeEngineProvider)
          .route(waypoints: [from, to], profile: profile);
      if (!mounted) return;
      setState(() {
        _back = NavRoute([NavLeg(points: path.points, turns: path.turns)]);
        _backAlong = null;
      });
      // The traveler is on the way back from now, not at the next fix.
      if (ref.read(deviceLocationProvider).fix case final fix?) _place(fix);
    } on RouteEngineException catch (e) {
      if (!mounted) return;
      setState(() => _backProblem = routeFailureText(e.failure, l10n));
    } finally {
      if (mounted) setState(() => _asking = false);
    }
  }

  /// The point of [route] nearest to [from] at or after [after] meters along:
  /// where the way back joins it, never behind the traveler's last place.
  static LatLng _rejoinPoint(NavRoute route, LatLng from, double after) {
    var best = route.points.last;
    var bestMeters = double.infinity;
    const distance = Distance(calculator: Haversine());
    for (final (i, point) in route.points.indexed) {
      if (route.along[i] < after) continue;
      final meters = distance.distance(from, point);
      if (meters < bestMeters) {
        best = point;
        bestMeters = meters;
      }
    }
    return best;
  }

  /// Puts [fix] on the route, or on the way back while off it, and vibrates
  /// once as the next cue comes near.
  void _place(DeviceFix fix) {
    final route = _route;
    if (route == null || route.points.length < 2) return;
    final onRoute = trackOnRoute(
      route,
      fix.position,
      lastAlong: _along,
      accuracyMeters: fix.accuracyMeters,
    );
    NavFix? onBack;
    final back = _back;
    if (onRoute == null && back != null) {
      onBack = trackOnRoute(
        back,
        fix.position,
        lastAlong: _backAlong,
        accuracyMeters: fix.accuracyMeters,
      );
    }
    setState(() {
      _onRoute = onRoute;
      _onBack = onBack;
      if (onRoute != null) {
        _along = onRoute.along;
        // Back on the route: the way back has done its work.
        _back = null;
        _backAlong = null;
      } else if (onBack != null) {
        _backAlong = onBack.along;
      }
    });
    _alertFor(_next(route));
    if (_following) _controller.move(fix.position, kNavigationZoom);
  }

  /// The next cue: on the route, else on the way back while on it.
  ({NavCue cue, double meters})? _next(NavRoute route) =>
      switch ((_onRoute, _onBack, _back)) {
        (final NavFix fixed, _, _) => route.nextCue(fixed.along),
        (null, final NavFix fixed, final NavRoute back) => back.nextCue(
          fixed.along,
        ),
        _ => null,
      };

  void _alertFor(({NavCue cue, double meters})? next) {
    if (next == null || next.meters > kCueAlertMeters) return;
    if (_alerted == next.cue.along) return;
    _alerted = next.cue.along;
    HapticFeedback.vibrate();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final items = ref.watch(itineraryProvider(widget.tripId)).value;
    final tracks =
        ref.watch(tripTracksProvider(widget.tripId)).value ?? const {};
    final location = ref.watch(deviceLocationProvider);
    final now = ref.watch(secondClockProvider).value;
    final basemap = ref.watch(basemapProvider);
    final overlays = ref.watch(mapOverlaysProvider);
    final color = widget.color ?? theme.colorScheme.primary;

    final legs = [
      for (final id in widget.legIds)
        ?items?.where((item) => item.id == id).firstOrNull,
    ];
    final route = NavRoute(navLegsOf(legs, tracks));
    _route = route;
    final fix = location.fix;
    final onRoute = fix == null ? null : _onRoute;
    final onBack = fix == null ? null : _onBack;
    final next = fix == null ? null : _next(route);

    final profile = navigationProfileOf(legs);
    final stretches = plannedStretches(legs, tracks);
    final status = now == null
        ? null
        : planStatusText(
            l10n,
            stretches,
            now,
            fix?.position,
            accuracyMeters: fix?.accuracyMeters ?? 0,
          );
    final hasTurns = route.cues.any((cue) => cue is! ArriveCue);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.navigationTitle)),
      body: Column(
        children: [
          _CueBanner(
            fix: fix,
            next: next,
            offRoute: fix != null && onRoute == null && onBack == null,
            onBack: onBack != null,
            asking: _asking,
            problem: _backProblem,
            onWayBack: profile == null || fix == null
                ? null
                : () => _askWayBack(route, fix.position, profile, l10n),
          ),
          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _controller,
                  options: MapOptions(
                    minZoom: kMinMapZoom,
                    cameraConstraint: const FiniteCamera(),
                    initialCenter:
                        fix?.position ??
                        (route.points.isNotEmpty
                            ? route.points.first
                            : const LatLng(0, 0)),
                    initialZoom: kNavigationZoom,
                    maxZoom: maxZoomOf(basemap),
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.all & ~InteractiveFlag.rotate,
                    ),
                    onMapEvent: (event) {
                      if (_following && _byHand(event)) {
                        setState(() => _following = false);
                      }
                    },
                  ),
                  children: [
                    ...basemapTileLayers(
                      basemap,
                      overlays,
                      ref.watch(appVersionProvider),
                    ),
                    PolylineLayer(
                      polylines: [
                        // None while the route's entries are still read.
                        if (route.points.length > 1)
                          Polyline(
                            points: route.points,
                            strokeWidth: 6,
                            color: color,
                            borderStrokeWidth: 2,
                            borderColor: theme.colorScheme.surface,
                          ),
                        if (_back case final back?)
                          Polyline(
                            points: back.points,
                            strokeWidth: 5,
                            color: color,
                            pattern: StrokePattern.dashed(
                              segments: const [8, 6],
                            ),
                            borderStrokeWidth: 2,
                            borderColor: theme.colorScheme.surface,
                          ),
                      ],
                    ),
                    const DeviceLocationLayer(),
                  ],
                ),
                if (!_following && fix != null)
                  Positioned(
                    right: 12,
                    bottom: 12,
                    child: FloatingActionButton.small(
                      tooltip: l10n.navigationFollow,
                      onPressed: () {
                        setState(() => _following = true);
                        _controller.move(fix.position, kNavigationZoom);
                      },
                      child: const Icon(Icons.my_location),
                    ),
                  ),
              ],
            ),
          ),
          MapAttributionBar(basemap: basemap, overlays: overlays),
          _NavigationFooter(
            remaining: onRoute == null ? null : route.length - onRoute.along,
            status: status,
            noTurns: !hasTurns && profile != null,
          ),
        ],
      ),
    );
  }
}

/// The next cue, large, with how far it is; or off the route, with the way
/// back on a press; or waiting for a position.
class _CueBanner extends StatelessWidget {
  const _CueBanner({
    required this.fix,
    required this.next,
    required this.offRoute,
    required this.onBack,
    required this.asking,
    required this.problem,
    required this.onWayBack,
  });

  final DeviceFix? fix;
  final ({NavCue cue, double meters})? next;
  final bool offRoute;
  final bool onBack;
  final bool asking;
  final String? problem;
  final VoidCallback? onWayBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final Widget content;
    if (fix == null) {
      content = Text(
        l10n.navigationWaiting,
        style: theme.textTheme.titleMedium,
      );
    } else if (offRoute) {
      content = Row(
        children: [
          Icon(Icons.wrong_location_outlined, color: scheme.error, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.routeProgressOffRoute,
                  style: theme.textTheme.titleMedium,
                ),
                if (problem case final problem?)
                  Text(problem, style: TextStyle(color: scheme.error)),
              ],
            ),
          ),
          if (onWayBack case final wayBack?)
            asking
                ? const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : FilledButton.tonal(
                    onPressed: wayBack,
                    child: Text(l10n.navigationWayBack),
                  ),
        ],
      );
    } else if (next case (:final cue, :final meters)) {
      content = Row(
        children: [
          Icon(cueIcon(cue), size: 40, color: scheme.primary),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatDistance(meters),
                  style: theme.textTheme.headlineSmall,
                ),
                Text(cueText(cue, l10n), style: theme.textTheme.titleMedium),
                if (onBack)
                  Text(
                    l10n.navigationOnWayBack,
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ],
      );
    } else {
      content = const SizedBox.shrink();
    }
    return Material(
      color: scheme.surfaceContainerHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: SizedBox(width: double.infinity, child: content),
      ),
    );
  }
}

/// How much of the route is left, where the plan has the traveler, and why
/// there are no turns where a route was saved without them.
class _NavigationFooter extends StatelessWidget {
  const _NavigationFooter({
    required this.remaining,
    required this.status,
    required this.noTurns,
  });

  final double? remaining;
  final String? status;
  final bool noTurns;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final lines = [
      if (remaining case final meters?)
        l10n.navigationRemaining(formatDistance(meters)),
      ?status,
      if (noTurns) l10n.navigationNoTurns,
    ];
    if (lines.isEmpty) return const SizedBox.shrink();
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final line in lines)
              Text(line, style: theme.textTheme.bodyMedium),
          ],
        ),
      ),
    );
  }
}

/// What [cue] is said as.
String cueText(NavCue cue, AppLocalizations l10n) => switch (cue) {
  TurnCue(:final kind, :final exit) => switch (kind) {
    TurnKind.straight => l10n.navigationStraight,
    TurnKind.left => l10n.navigationLeft,
    TurnKind.slightLeft => l10n.navigationSlightLeft,
    TurnKind.sharpLeft => l10n.navigationSharpLeft,
    TurnKind.right => l10n.navigationRight,
    TurnKind.slightRight => l10n.navigationSlightRight,
    TurnKind.sharpRight => l10n.navigationSharpRight,
    TurnKind.keepLeft => l10n.navigationKeepLeft,
    TurnKind.keepRight => l10n.navigationKeepRight,
    TurnKind.uTurnLeft ||
    TurnKind.uTurnRight ||
    TurnKind.uTurn => l10n.navigationUTurn,
    TurnKind.roundabout || TurnKind.roundaboutLeft =>
      exit > 0
          ? l10n.navigationRoundaboutExit(exit)
          : l10n.navigationRoundabout,
    TurnKind.exitLeft => l10n.navigationExitLeft,
    TurnKind.exitRight => l10n.navigationExitRight,
  },
  RideCue(:final name) =>
    name == null || name.isEmpty
        ? l10n.navigationRideLift
        : l10n.navigationRide(name),
  DescentCue(:final name) =>
    name == null || name.isEmpty
        ? l10n.navigationDescend
        : l10n.navigationDescendNamed(name),
  ArriveCue() => l10n.navigationArrive,
};

/// The icon [cue] is shown with.
IconData cueIcon(NavCue cue) => switch (cue) {
  TurnCue(:final kind) => switch (kind) {
    TurnKind.straight => Icons.straight,
    TurnKind.left => Icons.turn_left,
    TurnKind.slightLeft => Icons.turn_slight_left,
    TurnKind.sharpLeft => Icons.turn_sharp_left,
    TurnKind.right => Icons.turn_right,
    TurnKind.slightRight => Icons.turn_slight_right,
    TurnKind.sharpRight => Icons.turn_sharp_right,
    TurnKind.keepLeft => Icons.fork_left,
    TurnKind.keepRight => Icons.fork_right,
    TurnKind.uTurnLeft || TurnKind.uTurn => Icons.u_turn_left,
    TurnKind.uTurnRight => Icons.u_turn_right,
    TurnKind.roundabout => Icons.roundabout_right,
    TurnKind.roundaboutLeft => Icons.roundabout_left,
    TurnKind.exitLeft => Icons.ramp_left,
    TurnKind.exitRight => Icons.ramp_right,
  },
  RideCue() => Icons.airline_seat_recline_normal,
  DescentCue() => Icons.downhill_skiing,
  ArriveCue() => Icons.flag,
};
