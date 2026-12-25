import 'dart:math' as math;

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' hide Path;
import 'package:material_ui/material_ui.dart';

import '../../../core/clock.dart';
import '../../../core/format/distance_format.dart';
import '../../../core/platform/screen_awake.dart';
import '../../../core/platform/speech.dart';
import '../../../core/providers.dart';
import '../../../data/database/app_database.dart';
import '../../../data/database/route_plan.dart';
import '../../../data/database/tables.dart';
import '../../../l10n/app_localizations.dart';
import '../../itinerary/application/itinerary_providers.dart';
import '../../map/basemap_provider.dart';
import '../../map/finite_camera.dart';
import '../../map/location/device_location.dart';
import '../../map/location/position_feed.dart';
import '../../map/map_features.dart';
import '../../map/widgets/device_location_overlay.dart';
import '../../map/widgets/map_overlays.dart';
import '../../transport_search/presentation/journey_formats.dart';
import '../../transport_search/vehicle_progress.dart' show routeShifts;
import '../application/navigation_voice_provider.dart';
import '../application/route_engine.dart';
import '../application/route_planner_providers.dart';
import '../domain/navigation.dart';
import '../domain/navigation_announcer.dart';
import '../domain/route_profile.dart';
import '../domain/route_turn.dart';
import 'plan_status.dart';
import 'route_planner_screen.dart' show routeFailureText;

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
) {
  final shifts = routeShifts(legs);
  return [
    for (final leg in legs)
      if (leg.kind == ItemKind.transport)
        if (decodeRoutePlan(leg.routePlan) case final plan? when plan.isLeg)
          if (_lineOf(leg, tracks[leg.id] ?? const [])
              case (:final points, :final elevations)?)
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
              mode: _navModeOf(plan),
              ride: switch (plan.part) {
                null || 'descent' || 'walk' || 'routed' => null,
                final lift => (
                  name: leg.title,
                  mode: TransportMode.values.asNameMap()[lift],
                ),
              },
              descent: plan.part == 'descent' ? (name: leg.title) : null,
              plan: plannedStretchOf(
                leg,
                points,
                elevations,
                shift: shifts[leg.id] ?? 0,
              ),
            ),
  ];
}

/// How a planned leg is traveled: by its routing profile, a ski run's leg
/// and a ferry by its part, a line drawn by hand by the mode it was given; on foot where
/// nothing says otherwise.
NavMode _navModeOf(RoutePlan plan) {
  if (plan.ski != null) return plan.part == 'walk' ? NavMode.foot : NavMode.ski;
  if (plan.ferry != null) return NavMode.ferry;
  final mode = plan.straight
      ? TransportMode.values.asNameMap()[plan.straightMode]
      : RouteProfile.byName(plan.profile)?.transportMode;
  return switch (mode) {
    TransportMode.bike => NavMode.bike,
    TransportMode.car || TransportMode.taxi || TransportMode.bus => NavMode.car,
    TransportMode.ski ||
    TransportMode.gondola ||
    TransportMode.chairLift ||
    TransportMode.dragLift => NavMode.ski,
    _ => NavMode.foot,
  };
}

/// The line a planned leg is navigated along: its stored routed or drawn
/// line with its heights, else the chord between its ends. Null without either.
({List<LatLng> points, List<double>? elevations})? _lineOf(
  ItineraryItem leg,
  List<TrackLine> tracks,
) {
  for (final source in [TrackSource.routed, TrackSource.drawn]) {
    for (final track in tracks) {
      if (track.source == source && track.points.length > 1) {
        return (points: track.points, elevations: track.elevations);
      }
    }
  }
  if (leg.fromLat == null ||
      leg.fromLon == null ||
      leg.toLat == null ||
      leg.toLon == null) {
    return null;
  }
  return (
    points: [
      LatLng(leg.fromLat!, leg.fromLon!),
      LatLng(leg.toLat!, leg.toLon!),
    ],
    elevations: null,
  );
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

/// Whether [leg] is a leg the router laid out and saved before its turns were
/// asked for: navigated without cues until the tour is opened in the planner
/// and saved again, which asks for its line anew.
bool savedWithoutTurns(ItineraryItem leg) =>
    switch (decodeRoutePlan(leg.routePlan)) {
      final plan? =>
        plan.isLeg && !plan.straight && plan.ski == null && !plan.turnsAsked,
      null => false,
    };

/// The next cue: how far it is, how the traveler goes there, and the [line] it
/// is on, the route or the way back to it.
typedef _NextCue = ({NavCue cue, double meters, NavMode mode, NavRoute line});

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
  final Speech _speech = const Speech();

  /// Picks what is said out loud, and the language it is said in; null while
  /// the voice is off or not ready yet.
  ({NavAnnouncer announcer, AppLocalizations l10n})? _voice;

  /// The traveler on the route, and on the way back to it while there is one.
  final NavFollower _onRoute = NavFollower();
  NavFollower _onBack = NavFollower();

  /// The way back to the route the router gave on the press, until the route
  /// is reached again.
  NavRoute? _back;

  /// A reading every second while navigating, asked once the map's mark has
  /// its first, so the permission is settled by then.
  PositionListening? _often;

  bool _asking = false;
  String? _backProblem;

  /// Whether the camera follows the traveler; a drag of the map ends it.
  bool _following = true;

  /// The route as the last build laid it out, which a new fix is put on.
  NavRoute? _route;

  @override
  void initState() {
    super.initState();
    _awake.set(true);
    ref.listenManual(deviceLocationProvider, (_, next) {
      if (next.fix case final fix?) _place(fix);
    });
    // The press that opened navigation is a press for the position too.
    Future.microtask(() {
      if (!mounted) return;
      ref.read(deviceLocationProvider.notifier).start();
      if (Speech.supported && ref.read(navigationVoiceProvider)) _startVoice();
    });
  }

  @override
  void dispose() {
    _awake.set(false);
    _speech.close();
    _often?.cancel();
    super.dispose();
  }

  /// Starts the device's text-to-speech app; where it cannot say the cues, the
  /// voice is switched off again and the reason shown.
  Future<void> _startVoice() async {
    final l10n = AppLocalizations.of(context);
    // Not the app's language where the spoken texts are not translated.
    final language = l10n.navigationVoiceLanguage;
    final status = await _speech.open(language);
    if (!mounted || !ref.read(navigationVoiceProvider)) return;
    switch (status) {
      case SpeechStatus.closed:
        return;
      case SpeechStatus.ready:
        _voice = (
          announcer: NavAnnouncer(),
          l10n: lookupAppLocalizations(Locale(language)),
        );
      case SpeechStatus.noEngine || SpeechStatus.noVoice:
        ref.read(navigationVoiceProvider.notifier).set(false);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(
                status == SpeechStatus.noEngine
                    ? l10n.navigationVoiceNoEngine
                    : l10n.navigationVoiceNoVoice,
              ),
              duration: const Duration(seconds: 10),
              persist: false,
              action: SnackBarAction(
                label: l10n.mapLocationOpenSettings,
                onPressed: _speech.openSettings,
              ),
            ),
          );
    }
  }

  void _setVoice(bool on) {
    ref.read(navigationVoiceProvider.notifier).set(on);
    if (on) {
      _startVoice();
    } else {
      _voice = null;
      _speech.close();
    }
  }

  /// Says what the reading just placed on [route] calls for, if anything.
  Future<void> _announce(NavRoute route) async {
    final voice = _voice;
    // A reading too poor to place says nothing.
    if (voice == null || _onRoute.poor) return;
    final wayBack = _onRoute.off && _back != null && !_onBack.off;
    final announcement = voice.announcer.update(
      place: wayBack
          ? NavPlace.wayBack
          : _onRoute.off
          ? NavPlace.off
          : NavPlace.route,
      wrongWay: wayBack ? _onBack.wrongWay : _onRoute.wrongWay,
      next: _next(route),
      now: DateTime.now(),
    );
    if (announcement == null) return;
    final said = await _speech.speak(
      announcementText(announcement, voice.l10n),
    );
    if (said || !mounted || _voice != voice) return;
    // The text-to-speech app is gone, as after its update.
    _voice = null;
    _startVoice();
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
    final to = _rejoinPoint(route, from, _onRoute.along ?? 0);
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
        _back = NavRoute([
          NavLeg(
            points: path.points,
            turns: path.turns,
            mode: route.modeAt(_onRoute.along ?? 0),
          ),
        ]);
        _onBack = NavFollower();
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

  /// Puts [fix] on the route, or on the way back while off it.
  void _place(DeviceFix fix) {
    _often ??= ref
        .read(positionFeedProvider)
        .listen(PositionDemand.navigation, onData: (_) {});
    final route = _route;
    if (route == null || route.points.length < 2) return;
    setState(() {
      _onRoute.update(route, fix.position, fix.accuracyMeters);
      final back = _back;
      if (!_onRoute.off && !_onRoute.poor) {
        // Back on the route: the way back has done its work.
        _back = null;
      } else if (back != null) {
        _onBack.update(back, fix.position, fix.accuracyMeters);
      }
    });
    if (_following) _controller.move(fix.position, kNavigationZoom);
    _announce(route);
  }

  /// The next cue on the route, else on the way back while on it.
  _NextCue? _next(NavRoute route) {
    final (follower, line) = switch ((_onRoute, _back)) {
      (NavFollower(off: false), _) => (_onRoute, route),
      (_, final back?) when !_onBack.off => (_onBack, back),
      _ => (null, null),
    };
    if (follower?.along case final along?) {
      if (line!.nextCue(along) case (:final cue, :final meters)) {
        return (cue: cue, meters: meters, mode: line.modeAt(along), line: line);
      }
    }
    return null;
  }

  /// Where the traveler stands at [now] against the plan of [route], which has
  /// them where they are at [planned] and [left] to go from there: nothing
  /// before it is set off on or once arrived, as on the journey screen
  /// (`planStatusText`), but by the place they were followed to rather than the
  /// one that fits the time best, so that the arrival agrees with the way and
  /// the time left.
  static String? _standing(
    AppLocalizations l10n,
    NavRoute route,
    DateTime planned,
    Duration? left,
    DateTime now,
  ) {
    if (route.leaves case final start? when now.isBefore(start)) {
      return null;
    }
    if (left == Duration.zero) return null;
    return standingText(
      l10n,
      now.difference(planned),
      left == null ? null : now.add(left),
    );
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
    final voice = ref.watch(navigationVoiceProvider);

    final legs = [
      for (final id in widget.legIds)
        ?items?.where((item) => item.id == id).firstOrNull,
    ];
    final route = NavRoute(navLegsOf(legs, tracks));
    _route = route;
    final fix = location.fix;
    final placed = fix != null && !_onRoute.poor;
    final offRoute = placed && _onRoute.off;
    final onBack = offRoute && _back != null && !_onBack.off;
    final next = placed ? _next(route) : null;

    final profile = navigationProfileOf(legs);
    // Where the traveler is followed to, while on the route.
    final along = placed && !offRoute ? _onRoute.along : null;
    final planned = along == null || now == null
        ? null
        : route.plannedAt(along, now);
    final left = along == null || now == null
        ? null
        : route.timeLeft(along, now);
    final status = now == null
        ? null
        : planned != null
        ? _standing(l10n, route, planned, left, now)
        : planStatusText(
            l10n,
            plannedStretches(legs, tracks),
            now,
            fix?.position,
            accuracyMeters: fix?.accuracyMeters ?? 0,
          );

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.navigationTitle),
        actions: [
          if (Speech.supported)
            IconButton(
              icon: Icon(voice ? Icons.volume_up : Icons.volume_off),
              tooltip: voice ? l10n.navigationVoiceOff : l10n.navigationVoiceOn,
              onPressed: () => _setVoice(!voice),
            ),
        ],
      ),
      body: Column(
        children: [
          _CueBanner(
            fix: fix,
            poor: fix != null && _onRoute.poor,
            next: next,
            offRoute: offRoute && !onBack,
            wrongWay: onBack ? _onBack.wrongWay : _onRoute.wrongWay,
            onBack: onBack,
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
                    if (next case (:final cue, :final line, meters: _, mode: _))
                      NavCueLayer(cue: cue, line: line),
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
            remaining: along == null ? null : route.length - along,
            timeLeft: left,
            status: status,
            noTurns: legs.any(savedWithoutTurns),
          ),
        ],
      ),
    );
  }
}

/// The next cue at its place on the map: a turn as an arrow along [line], the
/// way the route goes there, anything else by its icon.
///
/// A turn is not shown by its icon, since the map is north up: a left turn's
/// arrow would point the wrong way for everyone not heading north. The colors
/// are fixed, as the route's is the user's choice and the tiles under it are
/// the same in light and dark.
class NavCueLayer extends StatelessWidget {
  const NavCueLayer({super.key, required this.cue, required this.line});

  final NavCue cue;
  final NavRoute line;

  static const _fill = Colors.white;
  static const _edge = Color(0xFF202124);
  static const double _shaft = 6;

  @override
  Widget build(BuildContext context) {
    final arrow = turnArrowOf(line, cue);
    if (arrow == null) {
      return MarkerLayer(
        markers: [
          Marker(
            point: line.pointAt(cue.along),
            width: 32,
            height: 32,
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: _fill,
                  shape: BoxShape.circle,
                  border: Border.all(color: _edge, width: 2),
                ),
                child: Icon(cueIcon(cue), size: 20, color: _edge),
              ),
            ),
          ),
        ],
      );
    }
    return Stack(
      children: [
        PolylineLayer(
          polylines: [
            Polyline(
              points: arrow,
              strokeWidth: _shaft,
              color: _fill,
              borderStrokeWidth: 4,
              borderColor: _edge,
            ),
          ],
        ),
        MarkerLayer(
          markers: [
            Marker(
              point: arrow.last,
              width: 32,
              height: 32,
              child: IgnorePointer(
                child: Transform.rotate(
                  angle: headingOf(arrow),
                  child: const CustomPaint(
                    painter: _ArrowHeadPainter(
                      fill: _fill,
                      edge: _edge,
                      shaft: _shaft,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// The direction [line] ends in, in radians clockwise from north, read over its
/// last few meters: the last segment alone may be a centimeter long.
double headingOf(List<LatLng> line) {
  const distance = Distance(calculator: Haversine());
  final end = line.last;
  final from = line.lastWhere(
    (point) => distance.distance(point, end) >= 5,
    orElse: () => line.first,
  );
  return degToRadian(distance.bearing(from, end));
}

/// An arrow's head pointing up, its base in the middle, where the shaft ends.
class _ArrowHeadPainter extends CustomPainter {
  const _ArrowHeadPainter({
    required this.fill,
    required this.edge,
    required this.shaft,
  });

  final Color fill;
  final Color edge;
  final double shaft;

  @override
  void paint(Canvas canvas, Size size) {
    final base = size.center(Offset.zero);
    final head = Path()
      ..moveTo(base.dx - 10, base.dy)
      ..lineTo(base.dx, base.dy - 13)
      ..lineTo(base.dx + 10, base.dy)
      ..close();
    final filled = Paint()..color = fill;
    canvas
      ..drawPath(
        head,
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4
          ..strokeJoin = StrokeJoin.round,
      )
      ..drawPath(head, filled)
      // The shaft runs into the head: no edge between the two.
      ..drawRect(
        Rect.fromCenter(center: base, width: shaft, height: 8),
        filled,
      );
  }

  @override
  bool shouldRepaint(_ArrowHeadPainter old) =>
      old.fill != fill || old.edge != edge || old.shaft != shaft;
}

/// The next cue, large, with how far it is; or off the route, with the way
/// back on a press; or waiting for a position.
class _CueBanner extends StatelessWidget {
  const _CueBanner({
    required this.fix,
    required this.poor,
    required this.next,
    required this.offRoute,
    required this.wrongWay,
    required this.onBack,
    required this.asking,
    required this.problem,
    required this.onWayBack,
  });

  final DeviceFix? fix;
  final bool poor;
  final _NextCue? next;
  final bool offRoute;
  final bool wrongWay;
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
    } else if (poor) {
      content = Row(
        children: [
          Icon(Icons.location_searching, color: scheme.error, size: 32),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              l10n.navigationInaccurate,
              style: theme.textTheme.titleMedium,
            ),
          ),
        ],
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
    } else if (wrongWay) {
      content = Row(
        children: [
          Icon(Icons.u_turn_left, size: 40, color: scheme.error),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.navigationWrongWay,
                  style: theme.textTheme.headlineSmall,
                ),
                Text(l10n.navigationUTurn, style: theme.textTheme.titleMedium),
              ],
            ),
          ),
        ],
      );
    } else if (next case (:final cue, :final meters, :final mode, line: _)) {
      content = Row(
        children: [
          Icon(cueIcon(cue), size: 40, color: scheme.primary),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  // Within a few seconds of it, and past it by a few meters.
                  meters <= mode.nowMeters
                      ? l10n.navigationNow
                      : formatDistance(meters),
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

/// How much of the route is left and how long it takes, where the plan has the
/// traveler, and why there are no turns where a route was saved without them.
class _NavigationFooter extends StatelessWidget {
  const _NavigationFooter({
    required this.remaining,
    required this.timeLeft,
    required this.status,
    required this.noTurns,
  });

  final double? remaining;

  /// Null where the plan has no times to tell it by.
  final Duration? timeLeft;
  final String? status;
  final bool noTurns;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final lines = [
      if (remaining case final meters?)
        l10n.navigationRemaining(
          [
            formatDistance(meters),
            if (timeLeft case final left? when left > Duration.zero)
              // Not "0 min" in the last half minute.
              formatStayDuration(
                l10n,
                math.max(1, (left.inSeconds / 60).round()),
              ),
          ].join(' · '),
        ),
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
  RideCue(:final name, :final mode) =>
    name == null || name.isEmpty
        ? mode == TransportMode.ferry
              ? l10n.navigationRideFerry
              : l10n.navigationRideLift
        : l10n.navigationRide(name),
  DescentCue(:final name) =>
    name == null || name.isEmpty
        ? l10n.navigationDescend
        : l10n.navigationDescendNamed(name),
  ArriveCue() => l10n.navigationArrive,
};

/// What [announcement] is said as out loud.
String announcementText(NavAnnouncement announcement, AppLocalizations l10n) =>
    switch (announcement) {
      CueAnnouncement(cue: ArriveCue(), :final ahead) =>
        ahead == null
            ? l10n.navigationSpokenArrive
            : l10n.navigationSpokenArriveAhead(ahead),
      CueAnnouncement(:final cue, :final ahead?) => l10n.navigationSpokenAhead(
        ahead,
        cueText(cue, l10n),
      ),
      CueAnnouncement(:final cue, :final then?) => l10n.navigationSpokenThen(
        cueText(cue, l10n),
        cueText(then, l10n),
      ),
      CueAnnouncement(:final cue) => cueText(cue, l10n),
      OffRouteAnnouncement() => l10n.routeProgressOffRoute,
      WrongWayAnnouncement() =>
        '${l10n.navigationWrongWay}. ${l10n.navigationUTurn}.',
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
  RideCue(mode: TransportMode.ferry) => Icons.directions_boat,
  RideCue() => Icons.airline_seat_recline_normal,
  DescentCue() => Icons.downhill_skiing,
  ArriveCue() => Icons.flag,
};
