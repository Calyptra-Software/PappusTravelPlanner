import 'package:timezone/timezone.dart' as tz;

import '../../core/format/civil_date.dart';
import '../../core/time_zone.dart';
import '../../data/database/app_database.dart';
import '../../data/database/tables.dart';
import 'entry_times.dart';

/// The two clocks of a leg that says which time zones its ends are in.
///
/// An entry's times are printed as they are stored, by the local clock at each
/// end. Whatever **measures** a leg needs them on one clock instead: a flight
/// from Helsinki at 08:00 to Stockholm at 07:55 takes 55 minutes and does not
/// run backwards. This file is where the one is turned into the other. Minutes
/// are those of the entry's minute line (`entry_times.dart`).
class LegClocks {
  const LegClocks._(this._date, this._from, this._to);

  /// The clocks of a leg on [date] between [fromTimeZone] and [toTimeZone], or
  /// null where either is missing or unknown to this build: one clock alone
  /// says nothing about the difference between two.
  ///
  /// A routine's days are no dates, so its clocks are read as they stand
  /// around [today] (default: now).
  static LegClocks? of({
    required DateTime date,
    required String? fromTimeZone,
    required String? toTimeZone,
    DateTime? today,
  }) {
    final from = timeZoneNamed(fromTimeZone);
    final to = timeZoneNamed(toTimeZone);
    if (from == null || to == null) return null;
    // A routine's days are counted on from the anchor, never for years.
    final onRoutine = date.year == kRoutineAnchorDay.year;
    return LegClocks._(
      onRoutine
          ? addDays(
              today ?? DateTime.now(),
              daysBetween(kRoutineAnchorDay, date),
            )
          : date,
      from,
      to,
    );
  }

  final DateTime _date;
  final tz.Location _from;
  final tz.Location _to;

  /// The instant the departure clock shows [minutes].
  DateTime departure(int minutes) => _instant(_at(_from, minutes));

  /// The instant the arrival clock shows [minutes].
  DateTime arrival(int minutes) => _instant(_at(_to, minutes));

  /// [time] as a plain [DateTime]: `toLocal` of a [tz.TZDateTime] gives the
  /// zone that package was told is local, not the device's.
  static DateTime _instant(tz.TZDateTime time) =>
      DateTime.fromMicrosecondsSinceEpoch(
        time.microsecondsSinceEpoch,
        isUtc: true,
      );

  tz.TZDateTime _at(tz.Location zone, int minutes) =>
      tz.TZDateTime(zone, _date.year, _date.month, _date.day, 0, minutes);

  /// What has to be added to an arrival at [end] to read it on the departure
  /// clock: 60 from Helsinki to Stockholm, −60 back. A night train through a
  /// change of clocks has one too, between two ends in the same zone.
  ///
  /// Where one of the two times is missing, the other's instant stands in for
  /// it, and noon where both are.
  int shift({int? start, int? end}) {
    final departs = start == null ? null : _at(_from, start);
    final arrives = end == null ? null : _at(_to, end);
    final instant = departs ?? arrives ?? _at(_from, kMinutesPerDay ~/ 2);
    final from = departs ?? tz.TZDateTime.from(instant, _from);
    final to = arrives ?? tz.TZDateTime.from(instant, _to);
    return (from.timeZoneOffset - to.timeZoneOffset).inMinutes;
  }

  /// Whether the two clocks show different times at the instant the departure
  /// clock shows [minutes].
  bool differAt(int minutes) {
    final departs = _at(_from, minutes);
    return departs.timeZoneOffset !=
        tz.TZDateTime.from(departs, _to).timeZoneOffset;
  }
}

/// [times] with the ends moved onto the clock of the start, so that
/// differences between them are the time that passes. Unchanged without
/// [clocks].
EntryTimes elapsedTimes(EntryTimes times, LegClocks? clocks) {
  if (clocks == null) return times;
  final (:plannedStart, :plannedEnd, :actualStart, :actualEnd) = times;
  final shift = clocks.shift(
    start: plannedStart ?? actualStart,
    end: plannedEnd ?? actualEnd,
  );
  return (
    plannedStart: plannedStart,
    plannedEnd: plannedEnd == null ? null : plannedEnd + shift,
    actualStart: actualStart,
    actualEnd: actualEnd == null ? null : actualEnd + shift,
  );
}

extension ItemLegClocks on ItineraryItem {
  /// The clocks of this leg's ends, or null for an entry without time zones.
  LegClocks? get clocks => LegClocks.of(
    date: date,
    fromTimeZone: fromTimeZone,
    toTimeZone: toTimeZone,
  );

  /// How far this leg's arrival clock is behind its departure clock, in
  /// minutes ([LegClocks.shift]); 0 without time zones.
  int get clockShift {
    final (:plannedStart, :plannedEnd, :actualStart, :actualEnd) = times;
    return clocks?.shift(
          start: plannedStart ?? actualStart,
          end: plannedEnd ?? actualEnd,
        ) ??
        0;
  }

  /// This entry's times for measuring, all on the clock of its start
  /// ([elapsedTimes]). To print them, use [ItemEntryTimes.times].
  EntryTimes get elapsed => elapsedTimes(times, clocks);
}
