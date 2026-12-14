import 'dart:convert';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import '../../../../core/cache_files.dart';
import '../../../map/elevation.dart';
import '../../application/route_engine.dart';
import '../../application/ski_router.dart';
import '../../application/terrain_heights.dart';
import '../../domain/piste_difficulty.dart';
import '../../domain/routed_path.dart';
import '../../domain/terrain.dart';
import 'overpass_client.dart';
import 'ski_graph.dart';
import 'ski_network.dart';

/// How far around a ski run's waypoints the map data has to reach: a waypoint
/// is taken to mean pistes up to [kMaxSnapMeters] away, and a way may swing
/// out a little beyond its waypoints.
const double kSkiNeededMargin = 1000;

/// How far around the waypoints an area is loaded when it has to be: wider
/// than [kSkiNeededMargin], so the next waypoint, a few pistes on, is in the
/// area already rather than a reason to load another.
const double kSkiLoadMargin = 3000;

/// The longest side of an area loaded at once, in meters. A ski run reaching
/// farther is refused ([RouteEngineFailure.tooLarge]); naming a waypoint on the
/// way splits it into runs that are loaded each on its own.
const double kMaxSkiAreaMeters = 30000;

/// How long a loaded area is used before it is loaded again: pistes and lifts
/// change between seasons, not between weekends.
const Duration kSkiAreaMaxAge = Duration(days: 30);

const Distance _distance = Distance(calculator: Haversine());

/// A rectangle of the map, in degrees.
class SkiBox {
  const SkiBox(this.south, this.west, this.north, this.east);

  /// The box around [points], [margin] meters wider on every side.
  factory SkiBox.around(List<LatLng> points, double margin) {
    var south = 90.0, north = -90.0, west = 180.0, east = -180.0;
    for (final point in points) {
      south = math.min(south, point.latitude);
      north = math.max(north, point.latitude);
      west = math.min(west, point.longitude);
      east = math.max(east, point.longitude);
    }
    final dLat = margin / 111320;
    final middle = (south + north) / 2 * math.pi / 180;
    final dLon = margin / (111320 * math.max(math.cos(middle), 0.01));
    return SkiBox(
      math.max(south - dLat, -90),
      math.max(west - dLon, -180),
      math.min(north + dLat, 90),
      math.min(east + dLon, 180),
    );
  }

  final double south;
  final double west;
  final double north;
  final double east;

  /// The box grown outward to whole hundredths of a degree, so that boxes
  /// loaded for nearby runs come out the same and their file names stay short.
  SkiBox get rounded => SkiBox(
    (south * 100).floorToDouble() / 100,
    (west * 100).floorToDouble() / 100,
    (north * 100).ceilToDouble() / 100,
    (east * 100).ceilToDouble() / 100,
  );

  bool contains(SkiBox other) =>
      south <= other.south &&
      west <= other.west &&
      north >= other.north &&
      east >= other.east;

  bool overlaps(SkiBox other) =>
      south < other.north &&
      north > other.south &&
      west < other.east &&
      east > other.west;

  /// Whether [boxes] together leave no part of this box out.
  bool isCoveredBy(Iterable<SkiBox> boxes) {
    final parts = [
      for (final box in boxes)
        if (box.overlaps(this)) box,
    ];
    // Cut this box along every edge of a part that runs through it: each cell
    // then lies inside a part or outside all of them, and its middle says
    // which.
    List<double> cuts(double from, double to, Iterable<double> edges) => {
      from,
      to,
      for (final edge in edges)
        if (edge > from && edge < to) edge,
    }.toList()..sort();
    final lats = cuts(south, north, [
      for (final part in parts) ...[part.south, part.north],
    ]);
    final lons = cuts(west, east, [
      for (final part in parts) ...[part.west, part.east],
    ]);
    for (var i = 0; i + 1 < lats.length; i++) {
      final lat = (lats[i] + lats[i + 1]) / 2;
      for (var j = 0; j + 1 < lons.length; j++) {
        final lon = (lons[j] + lons[j + 1]) / 2;
        final inside = parts.any(
          (part) =>
              part.south <= lat &&
              lat <= part.north &&
              part.west <= lon &&
              lon <= part.east,
        );
        if (!inside) return false;
      }
    }
    return true;
  }

  /// The longer of the box's two sides, in meters.
  double get longestSideMeters {
    final middle = (south + north) / 2;
    final height = _distance.as(
      LengthUnit.Meter,
      LatLng(south, west),
      LatLng(north, west),
    );
    final width = _distance.as(
      LengthUnit.Meter,
      LatLng(middle, west),
      LatLng(middle, east),
    );
    return math.max(height, width);
  }

  /// What the box is filed under: its corners at the precision of [rounded].
  String get key => [
    south,
    west,
    north,
    east,
  ].map((value) => value.toStringAsFixed(2)).join('_');

  @override
  bool operator ==(Object other) =>
      other is SkiBox &&
      other.south == south &&
      other.west == west &&
      other.north == north &&
      other.east == east;

  @override
  int get hashCode => Object.hash(south, west, north, east);
}

/// Reads the Overpass answers for one area, or for overlapping areas that
/// together hold one ([SkiNetwork.merged]: give the freshest first), into a
/// graph. Throws [RouteEngineException] for an answer that is not one, and
/// for one the server cut short: Overpass answers 200 and a `remark` when a
/// query ran out of time or memory, with whatever it had found until then,
/// which would route over half a ski area.
SkiGraph buildSkiGraph(List<String> answers) => SkiGraph.build(
  answers.length == 1
      ? _readSkiNetwork(answers.single)
      : SkiNetwork.merged([
          for (final answer in answers) _readSkiNetwork(answer),
        ]),
);

SkiNetwork _readSkiNetwork(String answer) {
  final Object? json;
  try {
    json = jsonDecode(answer);
  } on FormatException catch (e) {
    throw RouteEngineException.local(
      'Unreadable Overpass answer: ${e.message}',
      RouteEngineFailure.failed,
    );
  }
  final remark = json is Map ? json['remark'] : null;
  if (remark is String && remark.contains('error')) {
    throw RouteEngineException.local(
      'Overpass cut the answer short: $remark',
      RouteEngineFailure.busy,
    );
  }
  try {
    return parseSkiNetwork(json);
  } on FormatException catch (e) {
    throw RouteEngineException.local(
      'Unreadable Overpass answer: ${e.message}',
      RouteEngineFailure.failed,
    );
  }
}

/// A [SkiRouter] over map data loaded from an Overpass server.
///
/// An area is loaded the first time a ski run within it is routed, never
/// before, and kept: for the session in memory, and on a platform with a
/// cache directory ([CacheFiles]) for [kSkiAreaMaxAge] on disk, so a ski day
/// planned at home is routed again on the mountain without a connection.
/// Routing itself never leaves the device.
///
/// A run no area kept holds on its own is routed over the areas that hold it
/// together, before anything is loaded, so a run moved across the areas of
/// the runs it replaces loads nothing. The server is asked once at a time:
/// a run waits for the area loading before it, which may hold it, and gives
/// up with it when the server refused an area that would have held it.
///
/// The map data has no heights; a path gets them from [TerrainHeights], each
/// ride straight from station to station ([levelAloft]). Without them, from a
/// server that cannot be reached, the path comes without heights: they are
/// worth less than the way.
///
/// The ground also says which way a funicular climbs where its stations do
/// not ([SkiGraph.unsettledClimbs]): the heights of its two ends are asked
/// for before a run is routed over the area, and again before the next run
/// as long as they could not be had.
class OverpassSkiRouter implements SkiRouter {
  OverpassSkiRouter(
    this._client, {
    this._heights,
    Future<CacheFiles?>? files,
    DateTime Function()? now,
    Future<SkiGraph> Function(List<String> answers)? build,
  }) : _files = (files ?? Future.value()).then(
         // Without a cache directory the answers are kept in memory, so that
         // areas can be put together there too.
         (files) => files ?? MemoryCacheFiles(),
       ),
       _now = now ?? DateTime.now,
       _build = build ?? ((answers) async => buildSkiGraph(answers));

  final OverpassClient _client;
  final TerrainHeights? _heights;
  final Future<CacheFiles> _files;
  final DateTime Function() _now;
  final Future<SkiGraph> Function(List<String> answers) _build;

  /// The graphs built this session, each under a box it holds: a loaded
  /// area's, or the run's for areas put together.
  final _areas = <SkiBox, SkiGraph>{};

  /// What every run that has to look further than [_areas] waits for: the
  /// look of the run before it.
  Future<void> _turn = Future.value();

  /// The loads the server refused this session, in turn.
  final _refusals = <({SkiBox box, RouteEngineException error})>[];

  @override
  Future<RoutedPath> route({
    required List<LatLng> waypoints,
    required PisteDifficulty maxDifficulty,
  }) async {
    final graph = await _graphFor(waypoints);
    await _settleClimbs(graph);
    final found = graph.find(waypoints, maxDifficulty: maxDifficulty);
    final path = found.path;
    final heights = await _heights?.at(path.points);
    if (heights == null) return path;
    final elevations = levelAloft(path.points, heights, found.aloft);
    final climb = climbOf(elevations);
    return RoutedPath(
      points: path.points,
      lengthMeters: path.lengthMeters,
      elevations: elevations,
      ascentMeters: climb.ascent,
      descentMeters: climb.descent,
      duration: path.duration,
      segments: path.segments,
      waypointIndices: path.waypointIndices,
    );
  }

  /// Settles which way each funicular of [graph] climbs that its stations
  /// left open, from the heights of its ends. Without them it stays open.
  Future<void> _settleClimbs(SkiGraph graph) async {
    final heights = _heights;
    final climbs = graph.unsettledClimbs.toList();
    if (heights == null || climbs.isEmpty) return;
    final found = await heights.at([
      for (final climb in climbs) ...[climb.start, climb.end],
    ]);
    if (found == null) return;
    for (final (i, climb) in climbs.indexed) {
      climb.settle(found[2 * i], found[2 * i + 1]);
    }
  }

  @override
  Future<void> forget() async {
    _areas.clear();
    final files = await _files;
    for (final key in await files.keys()) {
      await files.delete(key);
    }
  }

  Future<SkiGraph> _graphFor(List<LatLng> waypoints) async {
    final needed = SkiBox.around(waypoints, kSkiNeededMargin);
    // Rounded, as it would be loaded: rounding adds up to a kilometer.
    if (needed.rounded.longestSideMeters > kMaxSkiAreaMeters) {
      throw const RouteEngineException.local(
        'Ski run spans too large an area',
        RouteEngineFailure.tooLarge,
      );
    }
    if (_inMemory(needed) case final graph?) return graph;
    final refused = _refusals.length;
    final look = _turn.then((_) => _look(waypoints, needed, refused));
    _turn = look.then((_) {}, onError: (Object _) {});
    return look;
  }

  SkiGraph? _inMemory(SkiBox needed) {
    for (final MapEntry(key: box, value: graph) in _areas.entries) {
      if (box.contains(needed)) return graph;
    }
    return null;
  }

  /// The graph for a run through [waypoints] that no graph in memory held
  /// when it was asked for, [refused] refusals into the session: from memory,
  /// from the areas kept, or loaded.
  Future<SkiGraph> _look(
    List<LatLng> waypoints,
    SkiBox needed,
    int refused,
  ) async {
    // The area loaded while this run waited may hold it, or the server may
    // have refused one that would have, as it would refuse this run now.
    if (_inMemory(needed) case final graph?) return graph;
    for (final refusal in _refusals.skip(refused)) {
      if (refusal.box.contains(needed)) throw refusal.error;
    }
    final files = await _files;
    if (await _kept(files, needed) case final graph?) return graph;
    final box = _loadBox(waypoints);
    final String answer;
    final SkiGraph graph;
    try {
      answer = await _client.run(
        skiNetworkQuery(
          south: box.south,
          west: box.west,
          north: box.north,
          east: box.east,
        ),
      );
      graph = await _build([answer]);
    } on RouteEngineException catch (error) {
      _refusals.add((box: box, error: error));
      rethrow;
    }
    _areas[box] = graph;
    await files.write('${box.key}_${_dayKey(_now())}', answer);
    return graph;
  }

  /// The area loaded for a run through [waypoints]: [kSkiLoadMargin] around
  /// them, less where that would pass [kMaxSkiAreaMeters].
  SkiBox _loadBox(List<LatLng> waypoints) {
    var margin = kSkiLoadMargin;
    var box = SkiBox.around(waypoints, margin).rounded;
    while (box.longestSideMeters > kMaxSkiAreaMeters &&
        margin > kSkiNeededMargin) {
      margin = math.max(margin - 500, kSkiNeededMargin);
      box = SkiBox.around(waypoints, margin).rounded;
    }
    return box;
  }

  /// The graph over the areas kept in [files] that hold [needed] together,
  /// if they do: as few as will, the fresher where there is a choice. Every
  /// file on the way that is no area young enough is dropped.
  Future<SkiGraph?> _kept(CacheFiles files, SkiBox needed) async {
    final oldest = _now().subtract(kSkiAreaMaxAge);
    final areas = <({String key, SkiBox box, DateTime day})>[];
    for (final key in await files.keys()) {
      final entry = _parseKey(key);
      if (entry == null || entry.day.isBefore(oldest)) {
        await files.delete(key);
      } else if (entry.box.overlaps(needed)) {
        areas.add((key: key, box: entry.box, day: entry.day));
      }
    }
    areas.sort((a, b) => b.day.compareTo(a.day));
    List<SkiBox> boxes() => [for (final area in areas) area.box];
    if (!needed.isCoveredBy(boxes())) return null;
    // Leave out each area the others do without, the stalest first.
    for (var i = areas.length - 1; i >= 0; i--) {
      final area = areas.removeAt(i);
      if (!needed.isCoveredBy(boxes())) areas.insert(i, area);
    }
    final answers = <String>[];
    for (final area in areas) {
      final answer = await files.read(area.key);
      if (answer == null) return null;
      answers.add(answer);
    }
    try {
      final graph = await _build(answers);
      return _areas[areas.length == 1 ? areas.single.box : needed] = graph;
    } on RouteEngineException {
      // A file that does not read is no cache, and which one it was is not
      // told: drop them all and load the run's area.
      for (final area in areas) {
        await files.delete(area.key);
      }
      return null;
    }
  }

  static String _dayKey(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}'
      '${day.month.toString().padLeft(2, '0')}'
      '${day.day.toString().padLeft(2, '0')}';

  /// Reads `south_west_north_east_yyyymmdd` back.
  static ({SkiBox box, DateTime day})? _parseKey(String key) {
    final parts = key.split('_');
    if (parts.length != 5) return null;
    final corners = [for (final part in parts.take(4)) double.tryParse(part)];
    final day = parts[4];
    if (corners.contains(null) || day.length != 8) return null;
    final year = int.tryParse(day.substring(0, 4));
    final month = int.tryParse(day.substring(4, 6));
    final date = int.tryParse(day.substring(6));
    if (year == null || month == null || date == null) return null;
    return (
      box: SkiBox(corners[0]!, corners[1]!, corners[2]!, corners[3]!),
      day: DateTime(year, month, date),
    );
  }
}
