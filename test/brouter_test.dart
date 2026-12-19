import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';
import 'package:travelplanner/core/app_info.dart';
import 'package:travelplanner/features/route_planner/application/route_engine.dart';
import 'package:travelplanner/features/route_planner/data/brouter_client.dart';
import 'package:travelplanner/features/route_planner/data/brouter_parser.dart';
import 'package:travelplanner/features/route_planner/domain/route_profile.dart';
import 'package:travelplanner/features/route_planner/domain/route_turn.dart';
import 'package:travelplanner/features/route_planner/domain/routed_path.dart';

String _fixture(String name) => File('test/fixtures/$name').readAsStringSync();

const _jsonUtf8 = {'content-type': 'application/json; charset=utf-8'};

void main() {
  group('parseBrouterResponse', () {
    // Recorded from brouter.de on 2026-11-16: a mountain hike of 6.4 km.
    final path = parseBrouterResponse(
      jsonDecode(_fixture('brouter_hiking_mountain.json')),
    );

    test('reads the line in travel order, latitude first', () {
      expect(path.points, hasLength(276));
      expect(path.points.first, const LatLng(47.424079, 11.081568));
      expect(path.points.last, const LatLng(47.410394, 11.069267));
    });

    test('keeps a height for every point', () {
      expect(path.elevations, hasLength(276));
      expect(path.elevations!.first, 1848.5);
      expect(path.elevations!.last, 1171.5);
    });

    test('reads the totals, which arrive as strings', () {
      expect(path.lengthMeters, 6396);
      // Counted from the heights; the router's own figures are 123 and 799.
      expect(path.ascentMeters, closeTo(123, 5));
      expect(path.descentMeters, closeTo(799, 5));
      expect(path.duration, const Duration(seconds: 6204));
    });

    test('drops the heights when one point has none', () {
      final json = _route([
        [11.0, 47.0, 500],
        [11.1, 47.1],
      ]);
      final parsed = parseBrouterResponse(json);
      expect(parsed.points, hasLength(2));
      expect(parsed.elevations, isNull);
    });

    test('leaves the totals it was not given as null', () {
      final parsed = parseBrouterResponse(
        _route([
          [11.0, 47.0],
          [11.1, 47.1],
        ]),
      );
      expect(parsed.ascentMeters, isNull);
      expect(parsed.descentMeters, isNull);
      expect(parsed.duration, isNull);
    });

    test('refuses an answer that is not a route', () {
      expect(() => parseBrouterResponse('nope'), throwsFormatException);
      expect(
        () => parseBrouterResponse({'features': <Object>[]}),
        throwsFormatException,
      );
      expect(
        () => parseBrouterResponse(
          _route([
            [11.0, 47.0],
          ]),
        ),
        throwsFormatException,
      );
    });
  });

  group('a way over a ferry', () {
    // Recorded from brouter.de on 2026-12-19, by car across the Elbe from
    // Wischhafen to Glückstadt.
    Map<String, dynamic> answer() =>
        jsonDecode(_fixture('brouter_ferry_elbe.json')) as Map<String, dynamic>;
    List<dynamic> messages(Map<String, dynamic> json) =>
        ((json['features'] as List).first as Map)['properties']['messages']
            as List;

    test('comes back with the ferry apart from the roads', () {
      final path = parseBrouterResponse(answer());

      final segments = path.segments!;
      expect(segments.map((s) => s.kind), [
        SegmentKind.routed,
        SegmentKind.ferry,
        SegmentKind.routed,
      ]);
      expect(segments.map((s) => (s.start, s.end)), [
        (0, 70),
        (70, 103),
        (103, 224),
      ]);
      expect(segments[1].lengthMeters, 5225);
      expect(
        segments.fold(0.0, (sum, s) => sum + s.lengthMeters),
        path.lengthMeters,
      );
    });

    test('is timed on the roads and not on the ferry', () {
      final path = parseBrouterResponse(answer());

      expect(path.duration, isNull);
      expect(path.segments!.map((s) => s.duration?.inSeconds), [
        286,
        null,
        2673 - 2180,
      ]);
    });

    test('has one ferry where the map data has it in two pieces', () {
      // By car from Puttgarden to Rødby, recorded the same day.
      final path = parseBrouterResponse(
        jsonDecode(_fixture('brouter_ferry_puttgarden.json')),
      );

      expect(path.segments!.map((s) => s.kind), [
        SegmentKind.routed,
        SegmentKind.ferry,
        SegmentKind.routed,
      ]);
      expect(path.segments![1].lengthMeters, 32 + 18943);
    });

    test('stays one leg where the ferry cannot be placed on the line', () {
      final json = answer();
      final ferry = messages(
        json,
      ).firstWhere((row) => '${(row as List)[9]}'.contains('route=ferry'));
      (ferry as List)[0] = '9000000';

      final path = parseBrouterResponse(json);

      expect(path.segments, isNull);
      expect(path.duration, const Duration(seconds: 2674));
    });

    test('has no times on the roads where the router gave none', () {
      final json = answer();
      for (final row in messages(json)) {
        (row as List).removeAt(11);
      }

      final path = parseBrouterResponse(json);

      expect(path.segments, hasLength(3));
      expect(path.segments!.map((s) => s.duration), everyElement(isNull));
    });

    test('a way without a ferry is one leg', () {
      final path = parseBrouterResponse(
        jsonDecode(_fixture('brouter_hiking_mountain.json')),
      );

      expect(path.segments, isNull);
    });
  });

  group('voice hints', () {
    Map<String, Object?> answer(List<Object?> coordinates, Object? hints) => {
      'type': 'FeatureCollection',
      'features': [
        {
          'type': 'Feature',
          'properties': {'track-length': '300', 'voicehints': hints},
          'geometry': {'type': 'LineString', 'coordinates': coordinates},
        },
      ],
    };

    test('are read as turns at their points', () {
      final path = parseBrouterResponse(
        answer(
          [
            [11.0, 47.0, 500],
            [11.001, 47.0, 500],
            [11.002, 47.001, 500],
            [11.003, 47.002, 500],
          ],
          [
            [1, 5, 0, 120.0, 95],
            [2, 3, 0, 40.0, -30],
            [3, 13, 2, 10.0, 0],
          ],
        ),
      );

      expect(path.turns, const [
        RouteTurn(1, TurnKind.right),
        RouteTurn(2, TurnKind.slightLeft),
        RouteTurn(3, TurnKind.roundabout, exit: 2),
      ]);
    });

    test('keep their point when a coordinate before it is left out', () {
      final path = parseBrouterResponse(
        answer(
          [
            [11.0, 47.0],
            ['bad', 47.0],
            [11.002, 47.001],
            [11.003, 47.002],
          ],
          [
            [2, 2, 0, 0, -90],
            [1, 5, 0, 0, 90],
          ],
        ),
      );

      // The answer's third coordinate is the line's second point; the hint
      // on the coordinate left out goes with it.
      expect(path.turns, const [RouteTurn(1, TurnKind.left)]);
    });

    test('that are no turns, or do not read, are left out', () {
      final path = parseBrouterResponse(
        answer(
          [
            [11.0, 47.0],
            [11.001, 47.0],
            [11.002, 47.001],
          ],
          [
            [1, 12, 0, 0, 0], // Off route.
            [1, 16, 0, 0, 0], // A straight line.
            [2, 100, 0, 0, 0], // The end.
            [1, 99, 0, 0, 0], // A command this version does not know.
            [7, 5, 0, 0, 0], // A point the line does not have.
            'nonsense',
            [1],
          ],
        ),
      );

      expect(path.turns, isEmpty);
      expect(
        parseBrouterResponse(
          answer(const [
            [11.0, 47.0],
            [11.1, 47.0],
          ], null),
        ).turns,
        isEmpty,
      );
    });
  });

  group('BrouterRouteEngine', () {
    const waypoints = [LatLng(47.422, 11.085), LatLng(47.405, 11.07)];

    test(
      'asks with longitude first, the profile and the app\'s name',
      () async {
        late http.Request sent;
        final engine = BrouterRouteEngine(
          userAgent: buildUserAgent('1.2.3'),
          httpClient: MockClient((request) async {
            sent = request;
            return http.Response(
              _fixture('brouter_hiking_mountain.json'),
              200,
              headers: _jsonUtf8,
            );
          }),
        );

        final path = await engine.route(
          waypoints: waypoints,
          profile: RouteProfile.foot,
        );

        expect(path.points, hasLength(276));
        expect(sent.url.host, 'brouter.de');
        expect(sent.url.path, '/brouter');
        expect(
          sent.url.queryParameters['lonlats'],
          '11.085000,47.422000|11.070000,47.405000',
        );
        expect(sent.url.queryParameters['profile'], 'hiking-mountain');
        expect(sent.url.queryParameters['format'], 'geojson');
        // The turns come in the same answer, asked for here.
        expect(sent.url.queryParameters['timode'], '3');
        // Without it, brouter.de gives up on long sections.
        expect(sent.url.queryParameters['profile:pass2coefficient'], '1.0');
        expect(sent.headers['User-Agent'], buildUserAgent('1.2.3'));
      },
    );

    test('from a browser, asks without naming itself', () async {
      late http.Request sent;
      final engine = BrouterRouteEngine(
        sendUserAgent: false,
        httpClient: MockClient((request) async {
          sent = request;
          return http.Response(
            _fixture('brouter_hiking_mountain.json'),
            200,
            headers: _jsonUtf8,
          );
        }),
      );

      await engine.route(waypoints: waypoints, profile: RouteProfile.foot);

      expect(
        sent.headers.keys.map((k) => k.toLowerCase()),
        isNot(contains('user-agent')),
      );
    });

    test('names every profile a stock BRouter profile', () {
      // Running takes the walker's paths; every other profile has its own.
      final asked = {
        for (final profile in RouteProfile.values) brouterProfileFor(profile),
      };
      expect(asked, hasLength(RouteProfile.values.length - 1));
      expect(
        brouterProfileFor(RouteProfile.run),
        brouterProfileFor(RouteProfile.foot),
      );
    });

    test('reports a point the router has no way to as no route', () async {
      final engine = BrouterRouteEngine(
        httpClient: MockClient(
          (_) async => http.Response('datafile W30_N45.rd5 not found\n', 400),
        ),
      );

      await expectLater(
        engine.route(waypoints: waypoints, profile: RouteProfile.bike),
        throwsA(
          isA<RouteEngineException>()
              .having((e) => e.failure, 'failure', RouteEngineFailure.noRoute)
              .having(
                (e) => e.serverMessage,
                'serverMessage',
                'datafile W30_N45.rd5 not found',
              ),
        ),
      );
    });

    for (final said in [
      'operation killed by thread-priority-watchdog after 1 seconds',
      'pass1 timeout after 60 seconds',
      'memory limit reached',
    ]) {
      test('reports "$said" as given up, not as no route', () async {
        final engine = BrouterRouteEngine(
          httpClient: MockClient((_) async => http.Response(said, 400)),
        );

        await expectLater(
          engine.route(waypoints: waypoints, profile: RouteProfile.car),
          throwsA(
            isA<RouteEngineException>().having(
              (e) => e.failure,
              'failure',
              RouteEngineFailure.gaveUp,
            ),
          ),
        );
      });
    }

    test('reports any other refusal as failed', () async {
      final engine = BrouterRouteEngine(
        httpClient: MockClient((_) async => http.Response('', 500)),
      );

      await expectLater(
        engine.route(waypoints: waypoints, profile: RouteProfile.bike),
        throwsA(
          isA<RouteEngineException>()
              .having((e) => e.failure, 'failure', RouteEngineFailure.failed)
              .having((e) => e.serverMessage, 'serverMessage', isNull),
        ),
      );
    });

    test('reports no answer as unreachable', () async {
      final engine = BrouterRouteEngine(
        httpClient: MockClient(
          (_) async => throw http.ClientException('no network'),
        ),
      );

      await expectLater(
        engine.route(waypoints: waypoints, profile: RouteProfile.car),
        throwsA(
          isA<RouteEngineException>().having(
            (e) => e.failure,
            'failure',
            RouteEngineFailure.unreachable,
          ),
        ),
      );
    });

    test('reports an unreadable answer as failed', () async {
      final engine = BrouterRouteEngine(
        httpClient: MockClient(
          (_) async => http.Response('{"features": []}', 200),
        ),
      );

      await expectLater(
        engine.route(waypoints: waypoints, profile: RouteProfile.car),
        throwsA(
          isA<RouteEngineException>().having(
            (e) => e.failure,
            'failure',
            RouteEngineFailure.failed,
          ),
        ),
      );
    });

    test('a refusal names itself when printed', () {
      expect(
        const RouteEngineException('Routing timed out').toString(),
        'RouteEngineException: Routing timed out',
      );
    });

    test('refuses a single waypoint without asking', () {
      final engine = BrouterRouteEngine(
        httpClient: MockClient((_) async => fail('must not ask')),
      );

      expect(
        () => engine.route(
          waypoints: const [LatLng(47, 11)],
          profile: RouteProfile.foot,
        ),
        throwsArgumentError,
      );
    });
  });
}

Map<String, Object> _route(List<List<num>> coordinates) => {
  'type': 'FeatureCollection',
  'features': [
    {
      'type': 'Feature',
      'properties': {'track-length': '100'},
      'geometry': {'type': 'LineString', 'coordinates': coordinates},
    },
  ],
};
