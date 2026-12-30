import '../../core/format/civil_date.dart';
import '../../data/database/app_database.dart';
import 'day_blocks.dart';
import 'entry_times.dart';
import 'leg_clocks.dart';

/// Where the current time falls in a day — the "you are here" mark on the
/// timeline.
///
/// A day is an ordered *list*, not a time-scaled axis: times are optional, so
/// there is no vertical scale to offset a now-line into. What can be said is
/// which entry is under way, and, failing that, which entries are already behind
/// us. Pure (like `day_blocks.dart` and `live_items.dart`), so the placement is
/// unit-testable without a widget tree or a clock.

/// The stretch of a day an entry covers, as minutes since midnight. [end] is
/// never before [start]; the two are equal for an entry that is a moment (only a
/// start time, or a start and end alike) rather than a span.
typedef TimeSpan = ({int start, int end});

/// Where "now" sits among a list of blocks (or of items).
final class NowMarker {
  const NowMarker({required this.index, required this.happening});

  /// When [happening], the entry at [index] is under way. Otherwise this is the
  /// boundary between what is behind us and what is still ahead: the now-line is
  /// drawn *above* the entry at [index], and [index] == the list's length means
  /// everything is behind us and the line goes at the bottom.
  final int index;
  final bool happening;

  @override
  bool operator ==(Object other) =>
      other is NowMarker &&
      other.index == index &&
      other.happening == happening;

  @override
  int get hashCode => Object.hash(index, happening);

  @override
  String toString() => 'NowMarker(index: $index, happening: $happening)';
}

/// The span [item] covers, or null when it carries no time at all. An entry with
/// only one of the two times is a moment at that time.
///
/// An actual time outranks the planned one it was recorded against: it is what
/// happened, and "you are here" is a claim about the day as it is going, not as
/// it was meant to go. Each end is taken on its own — a leg that left late but
/// has not arrived yet is running from its actual departure to its planned
/// arrival.
///
/// The span is measured on the entry's minute line (`entry_times.dart`), which
/// counts from midnight of the day it starts on. An entry that ends on a later
/// day therefore runs past 1439 rather than backwards: without that, a night
/// train departing 21:38 and arriving 02:25 had `end` below `start`, the guard
/// below flattened it to a *moment* at 21:38, and the traveller sitting on that
/// train was told the journey was behind them. It is also why a day *after* the
/// start has to shift its own clock onto that line before asking
/// ([continuationHappening] does).
///
/// "Now" is the device's clock, so a leg that says which time zones its ends are
/// in is read on that clock too. Every other entry is taken to be where the
/// device is.
TimeSpan? itemSpan(ItineraryItem item) {
  final times = item.times;
  var from = times.actualStart ?? times.plannedStart;
  var to = times.actualEnd ?? times.plannedEnd;
  if (item.clocks case final clocks?) {
    int? onDevice(DateTime? instant) {
      if (instant == null) return null;
      final local = instant.toLocal();
      return daysBetween(item.date, local) * kMinutesPerDay +
          local.hour * 60 +
          local.minute;
    }

    from = onDevice(from == null ? null : clocks.departure(from));
    to = onDevice(to == null ? null : clocks.arrival(to));
  }
  final start = from ?? to;
  if (start == null) return null;
  final end = to ?? start;
  // A degenerate pair (an end before its start) is still read as a moment:
  // that is bad data, not a journey running backwards.
  return (start: start, end: end < start ? start : end);
}

/// Whether [item], seen from a day [daysAfter] days after the one it starts on,
/// is under way at [nowMinutes] of that day — the question a continuation row
/// asks on the morning after a night train left.
///
/// The clock is moved onto the entry's own minute line, where the span is
/// measured; an entry with no end there cannot reach into a later day at all.
bool continuationHappening(
  ItineraryItem item, {
  required int daysAfter,
  required int nowMinutes,
}) {
  final span = itemSpan(item);
  if (span == null) return false;
  final now = daysAfter * kMinutesPerDay + nowMinutes;
  return span.end > span.start && now >= span.start && now < span.end;
}

/// The span a whole block covers: for a run, its members' hull — a journey of
/// several legs is under way from the first departure to the last arrival, the
/// changes in between included; for a decision, the span of its **chosen**
/// option — the plan as it stands is what the trip is actually doing, so an
/// option not taken can never be what is happening now.
TimeSpan? blockSpan(DayBlock block) {
  final items = switch (block) {
    ItemBlock(:final item) => [item],
    GroupBlock(:final liveItems) => liveItems,
    DecisionBlock(:final chosen, :final itemsByBranch) =>
      itemsByBranch[chosen.id] ?? const <ItineraryItem>[],
  };
  return _union(items);
}

/// Where now sits among a day's blocks. Null when the day carries no times at
/// all — there is then nothing to anchor a mark to, and the day header's clock
/// says all that can be said.
NowMarker? nowMarker(List<DayBlock> blocks, int nowMinutes) =>
    _marker([for (final block in blocks) blockSpan(block)], nowMinutes);

/// Where now sits among a plain list of items — one option's contents.
NowMarker? nowMarkerForItems(List<ItineraryItem> items, int nowMinutes) =>
    _marker([for (final item in items) itemSpan(item)], nowMinutes);

/// The spans' hull: from the earliest start to the latest end.
TimeSpan? _union(List<ItineraryItem> items) {
  int? start;
  int? end;
  for (final item in items) {
    final span = itemSpan(item);
    if (span == null) continue;
    if (start == null || span.start < start) start = span.start;
    if (end == null || span.end > end) end = span.end;
  }
  if (start == null || end == null) return null;
  return (start: start, end: end);
}

/// The placement rule, over the spans of a list whose entries may be untimed
/// (null spans).
///
/// An entry is *under way* when now falls inside a real span — a moment (start
/// == end) can be passed but never inhabited. Otherwise the line goes after the
/// last entry that is behind us, which leaves an untimed entry ahead of the line
/// unless something timed after it has already been passed: we cannot know when
/// an untimed entry happens, and claiming it is done is the guess that would
/// make the mark lie.
NowMarker? _marker(List<TimeSpan?> spans, int nowMinutes) {
  var lastPast = -1;
  var anyTimed = false;
  for (var i = 0; i < spans.length; i++) {
    final span = spans[i];
    if (span == null) continue;
    anyTimed = true;
    if (span.end > span.start &&
        nowMinutes >= span.start &&
        nowMinutes < span.end) {
      return NowMarker(index: i, happening: true);
    }
    if (span.end <= nowMinutes) lastPast = i;
  }
  if (!anyTimed) return null;
  return NowMarker(index: lastPast + 1, happening: false);
}

/// Which of [live] is under way at [now], by the rule the timeline uses, for a
/// map: its id, or null when nothing is (or there is no [now], as on a
/// routine, which has no today).
///
/// `nowMarkerForItems` reads a single day, so it is asked about the entries of
/// [now]'s day only; on any other day nothing is under way. A marker that is a
/// *line* rather than a happening entry has no place on a map, which has slots
/// but no gaps between them, so only [NowMarker.happening] is used.
int? happeningItemIdAt(List<ItineraryItem> live, DateTime? now) {
  if (now == null) return null;
  final today = DateTime(now.year, now.month, now.day);
  final todays = [
    for (final i in live)
      if (i.date == today) i,
  ];
  if (todays.isEmpty) return null;
  final marker = nowMarkerForItems(todays, now.hour * 60 + now.minute);
  if (marker == null || !marker.happening) return null;
  return todays[marker.index].id;
}
