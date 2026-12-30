import '../../data/database/app_database.dart';
import 'entry_times.dart';
import 'leg_clocks.dart';

/// When a run of entries (a group) is planned to take place: from the earliest
/// planned start to the latest planned end, on the run's own minute line.
typedef RunSpan = ({int? start, int? end, int endDayOffset});

/// The planned span of [items], the members of one run, in order.
///
/// Each member is placed through [entryTimes], so an end after midnight counts
/// as later than one before it and comes back with its day ([endDayOffset]).
///
/// Which time is first and which last is decided by the time that passes, a leg
/// between two time zones moving the clock for those after it; what comes back
/// is the local time there.
///
/// A member without a planned time adds nothing, and a run with no planned time
/// at all has none to say (null). Actual times are not read: a collapsed run
/// says what is planned, the way its members' rows lead with the plan.
RunSpan? runSpan(List<ItineraryItem> items) {
  // On the clock the run starts on, with the local time beside it.
  ({int at, int local})? start;
  ({int at, int local})? end;
  var behind = 0;
  for (final item in items) {
    final times = entryTimes(
      startMinutes: item.startMinutes,
      endMinutes: item.endMinutes,
      endDayOffset: item.endDayOffset,
    );
    final arrivesBehind = behind + item.clockShift;
    for (final (local, offset) in [
      (times.plannedStart, behind),
      (times.plannedEnd, arrivesBehind),
    ]) {
      if (local == null) continue;
      final at = local + offset;
      if (start == null || at < start.at) start = (at: at, local: local);
      if (end == null || at > end.at) end = (at: at, local: local);
    }
    behind = arrivesBehind;
  }
  if (start == null || end == null) return null;
  // A run of one timed moment has a start and no span.
  if (start.at == end.at) {
    return (start: minuteOfLine(start.local), end: null, endDayOffset: 0);
  }
  return (
    start: minuteOfLine(start.local),
    end: minuteOfLine(end.local),
    endDayOffset: dayOfLine(end.local),
  );
}
