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
/// A way over a ferry comes back in [RoutedPath.segments], the ferry apart
/// from the roads ([_ferrySegments]), and without a duration: the router's own
/// total takes a guess at the crossing.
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
  final segments = _ferrySegments(totals['messages'], points);

  final path = RoutedPath.measured(
    points: points,
    elevations: elevations.length == points.length ? elevations : null,
    lengthMeters: length,
    duration: seconds == null || segments != null
        ? null
        : Duration(seconds: seconds.round()),
    turns: _turns(totals['voicehints'], kept),
  );
  return segments == null ? path : path.inSegments(segments);
}

/// The ferries along [points] and the roads between them, or null when the way
/// takes none.
///
/// Read from BRouter's `messages`: a header row, then a row per stretch of way
/// with the same tags, with the point it **ends** at in millionths of a degree,
/// its length, and the time up to there. A ferry is a way tagged
/// `route=ferry`. Two ferries that meet are one segment, since a row says
/// nothing that would tell them apart.
///
/// Null too where a row's point is not on the line: a way that cannot be
/// divided for sure stays the one leg it was.
List<PathSegment>? _ferrySegments(Object? messages, List<LatLng> points) {
  if (messages is! List || messages.length < 2) return null;
  final header = messages.first;
  if (header is! List) return null;
  final lonAt = header.indexOf('Longitude');
  final latAt = header.indexOf('Latitude');
  final metersAt = header.indexOf('Distance');
  final tagsAt = header.indexOf('WayTags');
  final timeAt = header.indexOf('Time');
  if (lonAt < 0 || latAt < 0 || metersAt < 0 || tagsAt < 0) return null;

  final segments = <PathSegment>[];
  var start = 0;
  var end = 0;
  var meters = 0.0;
  // The time at the start of the segment and at the end of the last row.
  double? startTime = 0;
  double? time = 0;
  bool? onFerry;
  void close() {
    final ferry = onFerry;
    if (ferry == null || end == start) return;
    segments.add(
      PathSegment(
        start: start,
        end: end,
        kind: ferry ? SegmentKind.ferry : SegmentKind.routed,
        lengthMeters: meters,
        duration: switch ((startTime, time)) {
          (final from?, final to?) when !ferry => Duration(
            seconds: (to - from).round(),
          ),
          _ => null,
        },
      ),
    );
    start = end;
    meters = 0;
    startTime = time;
  }

  for (final row in messages.skip(1)) {
    if (row is! List || row.length != header.length) return null;
    final lon = _number(row[lonAt]);
    final lat = _number(row[latAt]);
    final length = _number(row[metersAt]);
    if (lon == null || lat == null || length == null) return null;
    final ferry = '${row[tagsAt]}'.split(' ').contains('route=ferry');
    if (ferry != onFerry) close();
    onFerry = ferry;
    final at = points.indexWhere(
      (point) =>
          (point.longitude - lon / 1e6).abs() < 5e-7 &&
          (point.latitude - lat / 1e6).abs() < 5e-7,
      end,
    );
    if (at < 0) return null;
    end = at;
    meters += length;
    time = timeAt < 0 ? null : _number(row[timeAt]);
  }
  if (end != points.length - 1) return null;
  close();
  return segments.any((segment) => segment.kind == SegmentKind.ferry)
      ? segments
      : null;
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
