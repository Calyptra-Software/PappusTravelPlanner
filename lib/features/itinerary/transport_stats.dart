import 'package:latlong2/latlong.dart';

import '../../data/database/app_database.dart';
import '../../data/database/tables.dart';
import '../map/elevation.dart';
import '../map/map_features.dart';
import 'entry_times.dart';
import 'leg_clocks.dart';

/// Statistics derived from a trip's transport legs, split out as pure functions
/// (like `trip_stats.dart`) so the aggregation is unit-testable without a
/// database. Legs are bucketed by their transport-mode row id
/// ([ItineraryItem.mode]); each mode carries how many legs used it and how much
/// time they add up to — kept both as **planned** and as **actual**, the app's
/// two time axes, so the two can be compared. The id is resolved to an icon and
/// label at render time (the mode rows are global). Only the trip's *live* legs
/// should be passed in — see `live_items.dart` — so an unchosen alternative
/// never counts, exactly as it doesn't for the money.
///
/// Beside the time, each mode carries how far its legs went and how much they
/// climbed, read off the lines they carry ([legDistance]). Distance is not on
/// the planned/actual axis: a leg has one best answer, and where that answer is
/// only the straight line between its ends the mode says how much of it is.

/// One transport mode's slice of a trip, holding the planned and actual figures
/// side by side.
class TransportModeStat {
  const TransportModeStat({
    required this.mode,
    required this.legs,
    required this.plannedMinutes,
    required this.actualCount,
    required this.actualMinutes,
    this.meters = 0,
    this.chordMeters = 0,
    this.unmeasuredLegs = 0,
    this.climbedMeters = 0,
    this.ascent = 0,
    this.descent = 0,
  });

  /// The mode's row id (`TransportModes.id`), resolved to icon/label by the UI.
  final int mode;

  /// Number of legs using this mode. Every leg is part of the plan, so this is
  /// also the *planned* leg count.
  final int legs;

  /// Summed planned duration of the mode's legs, in minutes — balanced across
  /// the whole trip so a journey split around an unplanned stop (a start-only
  /// leg and an end-only leg) still counts, and so a leg that runs past midnight
  /// counts its real span. See [computeTransportStats].
  final int plannedMinutes;

  /// How many of the legs have anything recorded on the *actual* axis (a real
  /// departure or arrival) — the ones that actually happened, as far as the trip
  /// has logged. May be fewer than [legs] while a trip is still under way.
  final int actualCount;

  /// Summed actual duration, in minutes — the counterpart to [plannedMinutes],
  /// measured the same way over the recorded times.
  final int actualMinutes;

  /// How far the mode's legs went, in meters, each leg measured by
  /// [legDistance].
  final double meters;

  /// The part of [meters] that is only the straight line between a leg's ends,
  /// for legs that carry no line of their own. Right for a flight, short for
  /// anything on the ground.
  final double chordMeters;

  /// Legs that could not be measured at all: no line, and not both ends placed.
  /// They count toward [legs] and add nothing to [meters].
  final int unmeasuredLegs;

  /// The part of [meters] measured along lines that carry heights, which is
  /// what [ascent] and [descent] cover. Less than [meters] whenever a leg has no
  /// heights, and the climb is then that much less than complete.
  final double climbedMeters;

  /// Meters climbed and descended, by `climbOf`, summed over the lines that
  /// carry heights.
  final double ascent;
  final double descent;
}

/// Per-mode transport statistics for a whole trip, most-used mode first.
class TransportStats {
  const TransportStats(this.byMode);

  /// Modes that actually occur, sorted by leg count (then planned time) desc.
  final List<TransportModeStat> byMode;

  bool get isEmpty => byMode.isEmpty;

  int get totalLegs => byMode.fold(0, (sum, m) => sum + m.legs);
  int get totalPlannedMinutes =>
      byMode.fold(0, (sum, m) => sum + m.plannedMinutes);
  int get totalActualCount => byMode.fold(0, (sum, m) => sum + m.actualCount);
  int get totalActualMinutes =>
      byMode.fold(0, (sum, m) => sum + m.actualMinutes);
  double get totalMeters => byMode.fold(0, (sum, m) => sum + m.meters);
  double get totalChordMeters =>
      byMode.fold(0, (sum, m) => sum + m.chordMeters);
  int get totalUnmeasuredLegs =>
      byMode.fold(0, (sum, m) => sum + m.unmeasuredLegs);
}

/// How far one leg went, as the statistics count it: [meters] in all, whether
/// that is only the straight line between its ends ([chord]), and the climb
/// along the part of it that carries heights ([climbedMeters]).
typedef LegDistance = ({
  double meters,
  bool chord,
  double climbedMeters,
  double ascent,
  double descent,
});

/// Measures [leg] along [lines], the lines stored on it, or null when it cannot
/// be measured.
///
/// One kind of line is counted, never two, so a recording and the route drawn
/// beside it (both `shown` to bridge a tunnel) are not added up:
///
/// 1. the lines that were **followed** (`!isProposal`), if any;
/// 2. otherwise the **proposed** ones (routed or drawn);
/// 3. otherwise the **straight line** between the leg's ends, when both are
///    placed. Hiding that segment on the map (`chordDisplay`) does not change
///    how far the leg went, so it is not read here.
///
/// A line the user has hidden is not counted, being one they have said is the
/// wrong picture of this leg (a trace that jumped a block). That is why this is
/// not `drawnTrackIds`, which decides the picture and draws both kinds where the
/// user asked for both. The cost of counting one kind: a recording with a gap
/// bridged by a route comes out short by the gap.
///
/// Climb is `climbOf` per line and summed, never across two lines, whose ends
/// need not meet.
LegDistance? legDistance(ItineraryItem leg, List<TrackLine> lines) {
  final visible = [
    for (final line in lines)
      if (line.display != TrackDisplay.hidden) line,
  ];
  final followed = [
    for (final line in visible)
      if (!line.source.isProposal) line,
  ];
  final measured = followed.isNotEmpty ? followed : visible;
  if (measured.isNotEmpty) {
    var meters = 0.0;
    var climbed = 0.0;
    var ascent = 0.0;
    var descent = 0.0;
    for (final line in measured) {
      final length = lineLength(line.points);
      meters += length;
      final heights = line.elevations;
      if (heights == null) continue;
      final climb = climbOf(heights);
      climbed += length;
      ascent += climb.ascent;
      descent += climb.descent;
    }
    return (
      meters: meters,
      chord: false,
      climbedMeters: climbed,
      ascent: ascent,
      descent: descent,
    );
  }
  final fromLat = leg.fromLat;
  final fromLon = leg.fromLon;
  final toLat = leg.toLat;
  final toLon = leg.toLon;
  if (fromLat == null || fromLon == null || toLat == null || toLon == null) {
    return null;
  }
  return (
    meters: lineLength([LatLng(fromLat, fromLon), LatLng(toLat, toLon)]),
    chord: true,
    climbedMeters: 0,
    ascent: 0,
    descent: 0,
  );
}

/// One mode's running distance totals while [computeTransportStats] walks the
/// legs.
class _Distance {
  double meters = 0;
  double chordMeters = 0;
  int unmeasured = 0;
  double climbedMeters = 0;
  double ascent = 0;
  double descent = 0;

  void add(LegDistance? leg) {
    if (leg == null) {
      unmeasured++;
      return;
    }
    meters += leg.meters;
    if (leg.chord) chordMeters += leg.meters;
    climbedMeters += leg.climbedMeters;
    ascent += leg.ascent;
    descent += leg.descent;
  }
}

/// Computes [TransportStats] from a trip's [items]. Non-transport entries and
/// transport legs with no [ItineraryItem.mode] set are ignored (an unassigned
/// mode can't be attributed to any bucket). [tracks] are the trip's decoded
/// lines by item id, which [legDistance] measures each leg along.
///
/// Each axis (planned, actual) is measured independently and balanced per mode
/// across the **whole trip**: see [_axisMinutes]. This makes two otherwise
/// awkward shapes come out right — a journey split around an unplanned stop into
/// a start-only leg and an end-only leg, and a single leg that departs one
/// evening and arrives the next morning.
TransportStats computeTransportStats(
  List<ItineraryItem> items, {
  Map<int, List<TrackLine>> tracks = const {},
}) {
  final legs = <int, int>{};
  final distance = <int, _Distance>{};
  final actualCount = <int, int>{};
  final planned = <int, List<_Span>>{};
  final actual = <int, List<_Span>>{};

  for (final item in items) {
    if (item.kind != ItemKind.transport) continue;
    final mode = item.mode;
    if (mode == null) continue;
    legs.update(mode, (v) => v + 1, ifAbsent: () => 1);
    actualCount.putIfAbsent(mode, () => 0);
    final day = _dayIndex(item.date);

    // Both axes on the entry's own minute line, which is what dates an end
    // on a later day — and an actual time a few minutes over midnight from its
    // plan — rather than a guess made from the order of the two numbers.
    // The ends are on the clock of the start, so that the difference is the
    // time the leg takes between two time zones as well.
    final times = item.times;
    final shift = item.clockShift;
    planned
        .putIfAbsent(mode, () => [])
        .add(_Span.of(day, times.plannedStart, times.plannedEnd, shift));

    if (item.actualStartMinutes != null || item.actualEndMinutes != null) {
      actualCount.update(mode, (v) => v + 1);
    }
    actual
        .putIfAbsent(mode, () => [])
        .add(_Span.of(day, times.actualStart, times.actualEnd, shift));

    distance
        .putIfAbsent(mode, _Distance.new)
        .add(legDistance(item, tracks[item.id] ?? const []));
  }

  final byMode = legs.entries.map((e) {
    final d = distance[e.key]!;
    return TransportModeStat(
      mode: e.key,
      legs: e.value,
      plannedMinutes: _axisMinutes(planned[e.key]!),
      actualCount: actualCount[e.key]!,
      actualMinutes: _axisMinutes(actual[e.key]!),
      meters: d.meters,
      chordMeters: d.chordMeters,
      unmeasuredLegs: d.unmeasured,
      climbedMeters: d.climbedMeters,
      ascent: d.ascent,
      descent: d.descent,
    );
  }).toList()..sort(_byUsage);
  return TransportStats(byMode);
}

/// Merges several trips' [TransportStats] into one by summing each mode's legs,
/// time, distance and climb — the all-trips overview. Each trip is aggregated (and its time
/// balanced) on its own first via [computeTransportStats], so a journey split
/// within a trip stays balanced there and can't pair across trips; this only
/// adds the per-mode totals up.
TransportStats mergeTransportStats(Iterable<TransportStats> perTrip) {
  final legs = <int, int>{};
  final planned = <int, int>{};
  final actualCount = <int, int>{};
  final actual = <int, int>{};
  final distance = <int, _Distance>{};
  for (final stats in perTrip) {
    for (final m in stats.byMode) {
      legs.update(m.mode, (v) => v + m.legs, ifAbsent: () => m.legs);
      distance.putIfAbsent(m.mode, _Distance.new)
        ..meters += m.meters
        ..chordMeters += m.chordMeters
        ..unmeasured += m.unmeasuredLegs
        ..climbedMeters += m.climbedMeters
        ..ascent += m.ascent
        ..descent += m.descent;
      planned.update(
        m.mode,
        (v) => v + m.plannedMinutes,
        ifAbsent: () => m.plannedMinutes,
      );
      actualCount.update(
        m.mode,
        (v) => v + m.actualCount,
        ifAbsent: () => m.actualCount,
      );
      actual.update(
        m.mode,
        (v) => v + m.actualMinutes,
        ifAbsent: () => m.actualMinutes,
      );
    }
  }

  final byMode = legs.entries.map((e) {
    final d = distance[e.key]!;
    return TransportModeStat(
      mode: e.key,
      legs: e.value,
      plannedMinutes: planned[e.key]!,
      actualCount: actualCount[e.key]!,
      actualMinutes: actual[e.key]!,
      meters: d.meters,
      chordMeters: d.chordMeters,
      unmeasuredLegs: d.unmeasured,
      climbedMeters: d.climbedMeters,
      ascent: d.ascent,
      descent: d.descent,
    );
  }).toList()..sort(_byUsage);
  return TransportStats(byMode);
}

/// Orders modes by leg count, then planned time, then stable mode-id order.
int _byUsage(TransportModeStat a, TransportModeStat b) {
  final byLegs = b.legs.compareTo(a.legs);
  if (byLegs != 0) return byLegs;
  final byTime = b.plannedMinutes.compareTo(a.plannedMinutes);
  if (byTime != 0) return byTime;
  return a.mode.compareTo(b.mode);
}

/// One leg's span on a single axis: its [day] (an absolute day index) plus the
/// [start] and [end] on that axis, as minutes on the leg's own minute line
/// (`entry_times.dart`) — so an end on a later day is past 1439. Either may be
/// null.
class _Span {
  const _Span(this.day, this.start, this.end);

  /// The span of a leg whose arrival clock is [shift] minutes behind its
  /// departure clock. A leg without an end is read on the arrival clock
  /// instead, the one the leg that completes it goes on with.
  factory _Span.of(int day, int? start, int? end, int shift) => end == null
      ? _Span(day, start == null ? null : start - shift, null)
      : _Span(day, start, end + shift);

  final int day;
  final int? start;
  final int? end;
}

/// Total minutes a mode spent in transit on one axis, given each leg's [spans].
///
/// Every endpoint is placed on an absolute minute line (`day * 1440 + minute`,
/// where `minute` is already on the entry's own line and so may run past 1439
/// for an end on a later day). A leg whose end still falls before its start is
/// broken data and counts nothing. When starts and ends balance — the usual
/// case, and the case a stop-split produces, where a start-only leg's departure
/// pairs with an end-only leg's arrival — the total is simply Σ(ends) − Σ(starts)
/// across the mode, so the missing middle drops out. When they don't balance
/// (a genuinely open leg with no counterpart), only fully-timed legs are summed,
/// so an unfinished leg contributes nothing rather than a bogus span.
int _axisMinutes(List<_Span> spans) {
  final starts = <int>[];
  final ends = <int>[];
  var closedSum = 0;
  for (final s in spans) {
    final absStart = s.start == null ? null : s.day * 1440 + s.start!;
    final absEnd = s.end == null ? null : s.day * 1440 + s.end!;
    if (absStart != null && absEnd != null && absEnd < absStart) continue;
    if (absStart != null) starts.add(absStart);
    if (absEnd != null) ends.add(absEnd);
    if (absStart != null && absEnd != null) closedSum += absEnd - absStart;
  }

  final total = starts.length == ends.length
      ? ends.fold<int>(0, (a, b) => a + b) -
            starts.fold<int>(0, (a, b) => a + b)
      : closedSum;
  return total < 0 ? 0 : total;
}

/// An absolute day index for [date] (already midnight-normalized). Uses a UTC
/// midnight so the count is unaffected by daylight-saving shifts.
int _dayIndex(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch ~/
    Duration.millisecondsPerDay;
