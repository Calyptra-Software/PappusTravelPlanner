import 'dart:async';
import 'dart:math' as math;

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart' show Position;
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelplanner/core/clock.dart';
import 'package:travelplanner/core/providers.dart';
import 'package:travelplanner/core/settings/locale_provider.dart'
    show sharedPreferencesProvider;
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/route_plan.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/features/itinerary/application/itinerary_providers.dart';
import 'package:travelplanner/features/map/location/device_location.dart';
import 'package:travelplanner/features/map/location/position_feed.dart';
import 'package:travelplanner/features/map/map_features.dart';
import 'package:travelplanner/features/route_planner/application/route_engine.dart';
import 'package:travelplanner/features/route_planner/application/route_planner_providers.dart';
import 'package:travelplanner/features/route_planner/domain/navigation.dart';
import 'package:travelplanner/features/route_planner/domain/navigation_announcer.dart';
import 'package:travelplanner/features/route_planner/domain/route_profile.dart';
import 'package:travelplanner/features/route_planner/domain/route_turn.dart';
import 'package:travelplanner/features/route_planner/domain/routed_path.dart';
import 'package:travelplanner/features/route_planner/presentation/navigation_screen.dart';
import 'package:travelplanner/l10n/app_localizations.dart';

import 'support/journey_screen_overrides.dart' show settleTiles;

/// A point [meters] north and [east] meters east of 47° N, 11° E.
LatLng _at(double meters, [double east = 0]) =>
    LatLng(47 + meters / 110574, 11 + east / (111320 * 0.6819983600624985));

final _day = DateTime(2026, 7, 27);

/// The position a test says the device is at; it asks for nothing.
class _Location extends DeviceLocationController {
  @override
  DeviceLocationState build() => const DeviceLocationState();

  @override
  Future<void> start() async {}

  void at(LatLng position, {double accuracy = 5}) =>
      state = DeviceLocationState(
        on: true,
        fix: DeviceFix(position: position, accuracyMeters: accuracy),
      );
}

/// A router that answers with a straight line and counts the questions.
class _Router implements RouteEngine {
  final asked = <List<LatLng>>[];

  @override
  Future<RoutedPath> route({
    required List<LatLng> waypoints,
    required RouteProfile profile,
  }) async {
    asked.add(waypoints);
    return RoutedPath(points: waypoints, lengthMeters: 100);
  }
}

String _plan({
  List<RoutePlanTurn> turns = const [],
  String? part,
  bool asked = false,
}) => encodeRoutePlan(
  RoutePlan(
    tour: 't1',
    profile: part == null ? 'foot' : null,
    ski: part == null ? null : 'standard',
    part: part,
    waypoints: const [
      RoutePlanPoint(lat: 47, lon: 11),
      RoutePlanPoint(lat: 47.01, lon: 11),
    ],
    turns: turns,
    turnsAsked: asked,
  ),
);

ItineraryItem _leg({
  int id = 1,
  String? routePlan,
  String? title,
  bool ends = true,
  int? startMinutes,
  int? endMinutes,
  int? actualStartMinutes,
}) => ItineraryItem(
  id: id,
  tripId: 7,
  date: _day,
  sortOrder: id,
  kind: ItemKind.transport,
  endDayOffset: 0,
  chordDisplay: TrackDisplay.auto,
  title: title,
  startMinutes: startMinutes,
  endMinutes: endMinutes,
  actualStartMinutes: actualStartMinutes,
  routePlan: routePlan,
  fromLat: ends ? _at(0).latitude : null,
  fromLon: ends ? 11 : null,
  toLat: ends ? _at(1000).latitude : null,
  toLon: ends ? 11 : null,
);

TrackLine _line(List<LatLng> points) =>
    TrackLine(id: 1, points: points, source: TrackSource.routed);

void main() {
  group('navLegsOf', () {
    test('takes a planned leg\'s line and the turns its plan keeps', () {
      final legs = navLegsOf(
        [
          _leg(
            routePlan: _plan(
              turns: const [
                (index: 1, kind: 'left', exit: 0),
                (index: 9, kind: 'right', exit: 0), // No such point.
                (index: 2, kind: 'warp', exit: 0), // No such kind.
              ],
            ),
          ),
        ],
        {
          1: [
            _line([_at(0), _at(500), _at(1000)]),
          ],
        },
      );

      expect(legs.single.points, [_at(0), _at(500), _at(1000)]);
      expect(legs.single.turns, const [RouteTurn(1, TurnKind.left)]);
    });

    test('falls back to the chord, and leaves out what is not planned', () {
      final legs = navLegsOf([
        _leg(routePlan: _plan()),
        _leg(id: 2),
        _leg(id: 3, routePlan: _plan(), ends: false),
      ], const {});

      expect(legs.single.points, [_at(0), _at(1000)]);
    });

    test('a ski run\'s legs say what they are', () {
      final legs = navLegsOf([
        _leg(
          routePlan: _plan(part: 'chairLift'),
          title: 'Sonnenbahn',
        ),
        _leg(
          id: 2,
          routePlan: _plan(part: 'descent'),
          title: 'Piste 1',
        ),
        _leg(id: 3, routePlan: _plan(part: 'walk')),
      ], const {});

      expect(legs[0].ride, (name: 'Sonnenbahn', mode: TransportMode.chairLift));
      expect(legs[0].descent, isNull);
      expect(legs[1].descent, (name: 'Piste 1'));
      expect(legs[2].ride, isNull);
      expect(legs[2].descent, isNull);
    });
  });

  test('the way back is asked as the route\'s first routed leg was', () {
    expect(navigationProfileOf([_leg(routePlan: _plan())]), RouteProfile.foot);
    expect(
      navigationProfileOf([_leg(routePlan: _plan(part: 'descent'))]),
      isNull,
    );
    expect(navigationProfileOf([_leg()]), isNull);
  });

  test('every cue has words and an icon', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final cues = <NavCue>[
      for (final kind in TurnKind.values) TurnCue(0, kind),
      const TurnCue(0, TurnKind.roundabout, exit: 2),
      const RideCue(0, name: 'Sonnenbahn'),
      const RideCue(0),
      const DescentCue(0, name: 'Piste 1'),
      const DescentCue(0),
      const ArriveCue(0),
    ];

    for (final cue in cues) {
      expect(cueText(cue, l10n), isNotEmpty);
      expect(cueIcon(cue), isNotNull);
    }
    expect(
      cueText(const TurnCue(0, TurnKind.roundabout, exit: 2), l10n),
      'Take exit 2 at the roundabout',
    );
    expect(
      cueText(const RideCue(0, mode: TransportMode.ferry), l10n),
      'Take the ferry',
    );
    expect(
      cueText(const RideCue(0, name: 'Sonnenbahn'), l10n),
      'Take Sonnenbahn',
    );
  });

  test('what is said out loud, in both languages', () {
    final en = lookupAppLocalizations(const Locale('en'));
    final de = lookupAppLocalizations(const Locale('de'));
    const left = TurnCue(0, TurnKind.left);
    const right = TurnCue(0, TurnKind.right);
    for (final (announcement, english, german) in [
      (
        const CueAnnouncement(left, ahead: 300),
        'In 300 meters, Turn left',
        'In 300 Metern Links abbiegen',
      ),
      (const CueAnnouncement(left), 'Turn left', 'Links abbiegen'),
      (
        const CueAnnouncement(left, then: right),
        'Turn left, then Turn right',
        'Links abbiegen, dann Rechts abbiegen',
      ),
      (
        const CueAnnouncement(ArriveCue(0), ahead: 50),
        'In 50 meters, you will reach your destination',
        'In 50 Metern erreichst du dein Ziel',
      ),
      (
        const CueAnnouncement(ArriveCue(0)),
        'You have reached your destination',
        'Du hast dein Ziel erreicht',
      ),
      (
        const OffRouteAnnouncement(),
        'Not on the planned route',
        de.routeProgressOffRoute,
      ),
      (
        const WrongWayAnnouncement(),
        'Wrong way. Turn around.',
        'Falsche Richtung. Wenden.',
      ),
    ]) {
      expect(announcementText(announcement, en), english);
      expect(announcementText(announcement, de), german);
    }
  });

  test('a language without the spoken texts is spoken to in English', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      final spoken = lookupAppLocalizations(
        Locale(l10n.navigationVoiceLanguage),
      );
      expect(spoken.navigationVoiceLanguage, l10n.navigationVoiceLanguage);
      if (l10n.navigationVoiceLanguage == locale.languageCode) continue;
      expect(l10n.navigationVoiceLanguage, 'en');
    }
  });

  test('an arrow points where its line ends, whatever its last segment', () {
    expect(headingOf([_at(0), _at(20)]), closeTo(0, 0.01));
    expect(headingOf([_at(20), _at(0)]).abs(), closeTo(math.pi, 0.01));
    expect(headingOf([_at(0), _at(0, 20)]), closeTo(math.pi / 2, 0.01));
    expect(
      headingOf([_at(0), _at(0, 20), _at(0.01, 20)]),
      closeTo(math.pi / 2, 0.01),
    );
    expect(headingOf([_at(0), _at(0)]).isFinite, isTrue);
  });

  group('the screen', () {
    late _Location location;
    late _Router router;
    late PositionFeed feed;

    Future<void> pump(
      WidgetTester tester,
      List<ItineraryItem> legs, {
      bool voice = false,
    }) async {
      SharedPreferences.setMockInitialValues({
        if (voice) 'navigation_voice': true,
      });
      final prefs = await SharedPreferences.getInstance();
      location = _Location();
      router = _Router();
      final readings = StreamController<Position>();
      addTearDown(readings.close);
      feed = PositionFeed(open: (_) => readings.stream);
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            appVersionProvider.overrideWithValue('0.0.0-test'),
            itineraryProvider(7).overrideWith((ref) => Stream.value(legs)),
            tripTracksProvider(7).overrideWith(
              (ref) => Stream.value({
                1: [
                  _line([_at(0), _at(500), _at(1000)]),
                ],
              }),
            ),
            secondClockProvider.overrideWith(
              (ref) => Stream.value(DateTime(2026, 7, 27, 9, 30)),
            ),
            deviceLocationProvider.overrideWith(() => location),
            routeEngineProvider.overrideWithValue(router),
            positionFeedProvider.overrideWithValue(feed),
          ],
          child: MaterialApp(
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            supportedLocales: AppLocalizations.supportedLocales,
            home: NavigationScreen(
              tripId: 7,
              legIds: [for (final leg in legs) leg.id],
            ),
          ),
        ),
      );
      await tester.pump();
    }

    final turning = _leg(
      routePlan: _plan(turns: const [(index: 1, kind: 'left', exit: 0)]),
    );

    testWidgets('waits for a position, then says the next turn and how far', (
      tester,
    ) async {
      await pump(tester, [turning]);
      expect(find.text('Waiting for your position…'), findsOneWidget);
      expect(feed.openFor, isNull);

      location.at(_at(200));
      await tester.pump();

      expect(find.text('Turn left'), findsOneWidget);
      expect(find.text('300 m'), findsOneWidget);
      expect(find.text('800 m to go'), findsOneWidget);
      expect(router.asked, isEmpty);
      // A reading every second from the first on.
      expect(feed.openFor, PositionDemand.navigation);

      // At the turn: now, and still for a few meters past it.
      location.at(_at(495));
      await tester.pump();
      expect(find.text('Now'), findsOneWidget);
      location.at(_at(503));
      await tester.pump();
      expect(find.text('Turn left'), findsOneWidget);
      location.at(_at(520));
      await tester.pump();
      expect(find.text('Destination'), findsOneWidget);
      await settleTiles(tester);
    });

    testWidgets('says how long is left by the plan, and the arrival with it', (
      tester,
    ) async {
      // A kilometer planned from 9:00 to 10:00; it is 9:30.
      await pump(tester, [
        _leg(
          routePlan: _plan(asked: true),
          startMinutes: 9 * 60,
          endMinutes: 10 * 60,
        ),
      ]);
      location.at(_at(250));
      await tester.pump();

      expect(find.text('750 m · 45 min to go'), findsOneWidget);
      expect(
        find.text('15 min behind the plan · arriving about 10:15'),
        findsOneWidget,
      );

      // The last meters are a minute, not none.
      location.at(_at(995));
      await tester.pump();
      expect(find.textContaining('· 1 min to go'), findsOneWidget);
      await settleTiles(tester);
    });

    testWidgets(
      'begun early, says the arrival that makes at the plan\'s pace',
      (tester) async {
        // Planned from 10:00 to 11:00, begun at 9:15; it is 9:30.
        await pump(tester, [
          _leg(
            routePlan: _plan(asked: true),
            startMinutes: 10 * 60,
            endMinutes: 11 * 60,
            actualStartMinutes: 9 * 60 + 15,
          ),
        ]);
        location.at(_at(250));
        await tester.pump();

        expect(find.text('750 m · 45 min to go'), findsOneWidget);
        expect(
          find.text('45 min ahead of the plan · arriving about 10:15'),
          findsOneWidget,
        );
        await settleTiles(tester);
      },
    );

    testWidgets('before the planned start says how long, but no arrival', (
      tester,
    ) async {
      await pump(tester, [
        _leg(
          routePlan: _plan(asked: true),
          startMinutes: 12 * 60,
          endMinutes: 13 * 60,
        ),
      ]);
      location.at(_at(0));
      await tester.pump();

      expect(find.textContaining(' · 1 h to go'), findsOneWidget);
      expect(find.textContaining('arriving'), findsNothing);
      await settleTiles(tester);
    });

    testWidgets('shows the next cue, and only that, at its place on the map', (
      tester,
    ) async {
      await pump(tester, [turning]);
      expect(find.byType(NavCueLayer), findsNothing);

      location.at(_at(400));
      await tester.pump();
      var layer = tester.widget<NavCueLayer>(find.byType(NavCueLayer));
      expect((layer.cue as TurnCue).kind, TurnKind.left);
      // An arrow along the line, as the icon is right only heading north.
      expect(
        find.descendant(
          of: find.byType(NavCueLayer),
          matching: find.byType(Icon),
        ),
        findsNothing,
      );

      // Past the turn, the destination by its icon.
      location.at(_at(950));
      await tester.pump();
      layer = tester.widget<NavCueLayer>(find.byType(NavCueLayer));
      expect(layer.cue, isA<ArriveCue>());
      expect(
        find.descendant(
          of: find.byType(NavCueLayer),
          matching: find.byIcon(Icons.flag),
        ),
        findsOneWidget,
      );

      // Off the route there is none, as none is said.
      for (var i = 0; i < 3; i++) {
        location.at(_at(950, 400));
        await tester.pump();
      }
      expect(find.byType(NavCueLayer), findsNothing);
      await settleTiles(tester);
    });

    testWidgets('going back along the route it says to turn around', (
      tester,
    ) async {
      await pump(tester, [turning]);
      for (final meters in <double>[200, 230, 260, 240, 220]) {
        location.at(_at(meters));
        await tester.pump();
      }

      expect(find.text('Wrong way'), findsOneWidget);
      expect(find.text('Turn around'), findsOneWidget);

      location.at(_at(240));
      await tester.pump();
      expect(find.text('Turn left'), findsOneWidget);
      await settleTiles(tester);
    });

    testWidgets('a poor reading is not put on the route', (tester) async {
      await pump(tester, [turning]);
      location.at(_at(200));
      await tester.pump();

      location.at(_at(495), accuracy: 80);
      await tester.pump();

      expect(find.text('Position too inaccurate'), findsOneWidget);
      expect(find.text('Now'), findsNothing);
      await settleTiles(tester);
    });

    testWidgets('off the route it says so, and asks the way back on a press', (
      tester,
    ) async {
      await pump(tester, [turning]);
      location.at(_at(200));
      await tester.pump();

      // One reading off is a reading's jitter; three in a row are not.
      location.at(_at(300, 400));
      await tester.pump();
      expect(find.text('Not on the planned route'), findsNothing);
      location.at(_at(305, 400));
      await tester.pump();
      location.at(_at(310, 400));
      await tester.pump();

      expect(find.text('Not on the planned route'), findsOneWidget);
      expect(router.asked, isEmpty, reason: 'nothing without the press');

      await tester.tap(find.text('Way back'));
      await tester.pump();
      await tester.pump();

      // From where the traveler is to the route, never behind them.
      expect(router.asked.single.first, _at(310, 400));
      final rejoin = router.asked.single.last;
      expect(rejoin.latitude, greaterThanOrEqualTo(_at(200).latitude));
      expect(find.text('On the way back to the route'), findsOneWidget);

      // On the route again: the way back has done its work.
      location.at(_at(600));
      await tester.pump();
      expect(find.text('On the way back to the route'), findsNothing);
      expect(find.text('Destination'), findsOneWidget);
      await settleTiles(tester);
    });

    group('the voice', () {
      const channel = MethodChannel('dev.calyptra.pappus/speech');
      late List<String> calls;

      void answer(WidgetTester tester, String Function() status) {
        calls = [];
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          channel,
          (call) async {
            calls.add([call.method, ?call.arguments].join(' '));
            return switch (call.method) {
              'open' => status(),
              'speak' => true,
              _ => null,
            };
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            channel,
            null,
          ),
        );
      }

      testWidgets('is off until switched on, and says the cues from then', (
        tester,
      ) async {
        answer(tester, () => 'ready');
        await pump(tester, [turning]);
        location.at(_at(455));
        await tester.pump();
        expect(calls, isEmpty);

        await tester.tap(find.byTooltip('Turn voice on'));
        await tester.pump();
        expect(calls, ['open en']);
        location.at(_at(456));
        await tester.pump();
        location.at(_at(490));
        await tester.pump();
        location.at(_at(491));
        await tester.pump();
        expect(calls.skip(1), [
          'speak In 40 meters, Turn left',
          'speak Turn left',
        ]);

        await tester.tap(find.byTooltip('Turn voice off'));
        await tester.pump();
        location.at(_at(960));
        await tester.pump();
        expect(calls.skip(3), ['close']);
        await settleTiles(tester);
      });

      testWidgets('once on, it is on the next time, and ends with the screen', (
        tester,
      ) async {
        answer(tester, () => 'ready');
        await pump(tester, [turning], voice: true);
        await tester.pump();
        expect(calls, ['open en']);

        // Too poor to place: nothing is said.
        location.at(_at(490), accuracy: 80);
        await tester.pump();
        expect(calls, ['open en']);
        await settleTiles(tester);

        await tester.pumpWidget(const SizedBox());
        expect(calls, ['open en', 'close']);
      });

      testWidgets('says why it cannot speak, and is off again', (tester) async {
        answer(tester, () => 'noEngine');
        await pump(tester, [turning]);
        location.at(_at(200));
        await tester.pump();

        await tester.tap(find.byTooltip('Turn voice on'));
        await tester.pump();
        await tester.pump();

        expect(
          find.textContaining('No text-to-speech app available'),
          findsOneWidget,
        );
        expect(find.byTooltip('Turn voice on'), findsOneWidget);
        await tester.pump(const Duration(seconds: 1));
        await tester.tap(find.text('Settings'));
        await tester.pump();
        expect(calls, ['open en', 'openSettings']);
        await settleTiles(tester);
      });
    });

    testWidgets('a leg saved without turns says how to get them', (
      tester,
    ) async {
      const note =
          'Part of this route was saved without turns. Open it with Edit '
          'route and save it again to get them.';
      // One leg with its turns, one saved before they were asked for.
      await pump(tester, [turning, _leg(id: 2, routePlan: _plan())]);
      location.at(_at(200));
      await tester.pump();

      expect(find.text(note), findsOneWidget);
      expect(find.text('Turn left'), findsOneWidget);
      await settleTiles(tester);
    });

    testWidgets('a leg the router named no turn on says nothing of it', (
      tester,
    ) async {
      await pump(tester, [_leg(routePlan: _plan(asked: true))]);
      location.at(_at(200));
      await tester.pump();

      expect(find.textContaining('saved without turns'), findsNothing);
      expect(find.text('Destination'), findsOneWidget);
      await settleTiles(tester);
    });
  });
}
