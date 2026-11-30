import 'package:latlong2/latlong.dart';

import '../../map/elevation.dart';
import '../domain/route_turn.dart';
import '../domain/routed_path.dart';

/// Reads BRouter's `format=geojson` answer: one `LineString` feature whose
/// coordinates are `[lon, lat, elevation]` and whose properties carry the
/// totals as **strings** (`"track-length": "6396"`).
///
/// The climb is counted from the heights by [climbOf] and not read from the
/// router's own "filtered ascend": the line is stored with its heights and
/// counted again wherever it is shown, and one line must not have two figures.
///
/// Pure. Throws [FormatException] on anything that is not such an answer, or
/// that holds fewer than two usable points: a route of one point is no route.
RoutedPath parseBrouterResponse(dynamic json) {
  if (json is! Map) throw const FormatException('Not a BRouter answer');
  final features = json['features'];
  if (features is! List || features.isEmpty || features.first is! Map) {
    throw const FormatException('BRouter answer without a route');
  }
  final feature = features.first as Map;
  final geometry = feature['geometry'];
  final coordinates = geometry is Map ? geometry['coordinates'] : null;
  if (coordinates is! List) {
    throw const FormatException('BRouter answer without a line');
  }

  final points = <LatLng>[];
  final elevations = <double>[];
  // Where each of the answer's coordinates landed among [points]: a voice
  // hint names its point by the answer's count, which a skipped one shifts.
  final kept = <int, int>{};
  for (final (index, coordinate) in coordinates.indexed) {
    if (coordinate is! List || coordinate.length < 2) continue;
    final lon = coordinate[0];
    final lat = coordinate[1];
    if (lon is! num || lat is! num) continue;
    if (lat < -90 || lat > 90 || lon < -180 || lon > 180) continue;
    kept[index] = points.length;
    points.add(LatLng(lat.toDouble(), lon.toDouble()));
    final elevation = coordinate.length > 2 ? coordinate[2] : null;
    if (elevation is num) elevations.add(elevation.toDouble());
  }
  if (points.length < 2) {
    throw const FormatException('BRouter route with fewer than two points');
  }

  final properties = feature['properties'];
  final totals = properties is Map ? properties : const {};
  final length = _number(totals['track-length']);
  if (length == null) {
    throw const FormatException('BRouter route without a length');
  }
  final seconds = _number(totals['total-time']);

  return RoutedPath.measured(
    points: points,
    elevations: elevations.length == points.length ? elevations : null,
    lengthMeters: length,
    duration: seconds == null ? null : Duration(seconds: seconds.round()),
    turns: _turns(totals['voicehints'], kept),
  );
}

/// Reads BRouter's `voicehints`, asked for with `timode`: one
/// `[point, command, exit, distance, angle]` per turn, the point by the
/// answer's count of coordinates. A hint that is no turn (off route, a
/// straight line, the end), names a point that was not kept, or does not
/// read, is left out; the hints are a help, not the route.
List<RouteTurn> _turns(Object? hints, Map<int, int> kept) {
  if (hints is! List) return const [];
  return [
    for (final hint in hints)
      if (hint is List && hint.length >= 2)
        if ((hint[0], hint[1]) case (final int point, final int code))
          if ((kept[point], TurnKind.ofBrouterCode(code)) case (
            final int index,
            final TurnKind kind,
          ))
            RouteTurn(
              index,
              kind,
              exit: hint.length > 2 && hint[2] is int ? hint[2] as int : 0,
            ),
  ];
}

double? _number(Object? value) => switch (value) {
  num() => value.toDouble(),
  String() => double.tryParse(value),
  _ => null,
};
