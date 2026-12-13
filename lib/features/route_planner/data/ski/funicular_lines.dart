import 'package:latlong2/latlong.dart';

import 'ski_network.dart';

const Distance _distance = Distance(calculator: Haversine());

/// A funicular as one ride, from one end of its track to the other.
class FunicularLine {
  const FunicularLine(this.way, {required this.drawnUp});

  /// The line as one [SkiWayKind.funicular] way, under the id and name of
  /// the longest of the ways it was joined from.
  final SkiWay way;

  /// Whether [way] is known to run uphill: true when two of its stations
  /// have an `ele` that says which end is the top (the line is then drawn
  /// from the bottom), false when none say so and the ground has to.
  final bool drawnUp;
}

/// Joins the funicular ways among [tracks] into lines, one for each set of
/// ways that share nodes.
///
/// A funicular is mapped as a track more often than as one way: split at a
/// bridge or a tunnel, a stub to its station, a passing loop in the middle.
/// Its line runs between the two ends of the track that lie farthest apart
/// along it, the shorter way round a passing loop, so a spur to a depot is
/// left aside. A track with no ends, a ring, is no ride and left out.
///
/// The line is turned to run uphill where two of its [stations] with an
/// `ele` tell the top from the bottom ([FunicularLine.drawnUp]).
List<FunicularLine> funicularLines(
  Iterable<SkiWay> tracks,
  Map<int, SkiStation> stations,
) {
  final ways = [
    for (final way in tracks)
      if (way.kind == SkiWayKind.funicular) way,
  ];
  final positions = <int, LatLng>{};
  // Each node's neighbors along the track, with the way the step is on.
  final neighbors = <int, Map<int, int>>{};
  for (final (wayIndex, way) in ways.indexed) {
    for (var i = 0; i < way.nodes.length; i++) {
      positions[way.nodes[i]] = way.points[i];
      neighbors.putIfAbsent(way.nodes[i], () => {});
      if (i > 0 && way.nodes[i] != way.nodes[i - 1]) {
        neighbors[way.nodes[i - 1]]![way.nodes[i]] = wayIndex;
        neighbors[way.nodes[i]]![way.nodes[i - 1]] = wayIndex;
      }
    }
  }
  double meters(int a, int b) =>
      _distance.as(LengthUnit.Meter, positions[a]!, positions[b]!);

  final lines = <FunicularLine>[];
  final seen = <int>{};
  for (final start in neighbors.keys) {
    if (seen.contains(start)) continue;
    final component = <int>[];
    final queue = [start];
    seen.add(start);
    while (queue.isNotEmpty) {
      final node = queue.removeLast();
      component.add(node);
      for (final next in neighbors[node]!.keys) {
        if (seen.add(next)) queue.add(next);
      }
    }
    final ends = [
      for (final node in component)
        if (neighbors[node]!.length == 1) node,
    ];
    if (ends.length < 2) continue;

    // The two ends farthest apart along the track, and the way between them.
    ({double length, List<int> nodes})? longest;
    for (final from in ends) {
      final reached = _shortestFrom(from, neighbors, meters);
      for (final to in ends) {
        final length = reached.length[to];
        if (to == from || length == null) continue;
        if (longest == null || length > longest.length) {
          longest = (length: length, nodes: reached.pathTo(to));
        }
      }
    }
    if (longest == null) continue;
    var nodes = longest.nodes;

    // Name and id from the way the line runs along farthest.
    final along = <int, double>{};
    for (var i = 1; i < nodes.length; i++) {
      final wayIndex = neighbors[nodes[i - 1]]![nodes[i]]!;
      along[wayIndex] = (along[wayIndex] ?? 0) + meters(nodes[i - 1], nodes[i]);
    }
    final byLength = along.keys.toList()
      ..sort((a, b) => along[b]!.compareTo(along[a]!));
    final main = ways[byLength.first];
    final name = byLength
        .map((wayIndex) => ways[wayIndex].name)
        .firstWhere((name) => name != null, orElse: () => null);

    // The first and last station along the line that know their height.
    final heights = [for (final node in nodes) ?stations[node]?.elevation];
    final drawnUp = heights.length > 1 && heights.first != heights.last;
    if (drawnUp && heights.first > heights.last) {
      nodes = nodes.reversed.toList();
    }
    lines.add(
      FunicularLine(
        SkiWay(
          id: main.id,
          kind: SkiWayKind.funicular,
          nodes: nodes,
          points: [for (final node in nodes) positions[node]!],
          name: name,
        ),
        drawnUp: drawnUp,
      ),
    );
  }
  return lines;
}

/// Dijkstra over a track from [from]: how far each node is along it, and the
/// way there.
({Map<int, double> length, List<int> Function(int to) pathTo}) _shortestFrom(
  int from,
  Map<int, Map<int, int>> neighbors,
  double Function(int a, int b) meters,
) {
  final length = <int, double>{from: 0};
  final via = <int, int>{};
  final done = <int>{};
  // A track has a few hundred nodes at most: a linear scan for the nearest
  // open node is quick enough and needs no heap.
  final open = <int>{from};
  while (open.isNotEmpty) {
    final node = open.reduce((a, b) => length[a]! <= length[b]! ? a : b);
    open.remove(node);
    done.add(node);
    for (final next in neighbors[node]!.keys) {
      if (done.contains(next)) continue;
      final through = length[node]! + meters(node, next);
      if (through < (length[next] ?? double.infinity)) {
        length[next] = through;
        via[next] = node;
        open.add(next);
      }
    }
  }
  List<int> pathTo(int to) {
    final path = [to];
    for (var node = via[to]; node != null; node = via[node]) {
      path.add(node);
    }
    return path.reversed.toList();
  }

  return (length: length, pathTo: pathTo);
}
