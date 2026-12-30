import 'package:drift/drift.dart';

import '../../core/format/civil_date.dart';

/// Stores a calendar day as the number `yyyymmdd`: 20 February 2027 is
/// `20270220`.
///
/// A day is not an instant. Until v49 the database held the instant of its
/// local midnight, which is another hour, and westwards another day, once the
/// device has changed its time zone. In Dart a day stays what it always was, a
/// [DateTime] at local midnight, made in the zone the device is in when the row
/// is read. The time of day of a value written is dropped.
///
/// The number sorts like the day, so SQL can order and compare it.
class CivilDayConverter extends TypeConverter<DateTime, int> {
  const CivilDayConverter();

  @override
  DateTime fromSql(int fromDb) =>
      DateTime(fromDb ~/ 10000, fromDb ~/ 100 % 100, fromDb % 100);

  @override
  int toSql(DateTime value) =>
      value.year * 10000 + value.month * 100 + value.day;
}

/// The day meant by [seconds], a midnight stored as a unix instant in whatever
/// zone the device was in when it was written.
///
/// The zone was not recorded, but a midnight gives it away: its time of day in
/// UTC is the offset. Only -11 and +13 read alike, and -10 and +14. Up to 10:00
/// UTC is therefore taken as a midnight west of Greenwich, and later as one
/// east of it, which is right for every zone but those at -11 (Niue, American
/// Samoa) and +14 (Kiritimati). A device in one of them is recognized by the
/// value being midnight on its own clock, which is therefore asked first.
DateTime dayOfStoredMidnight(int seconds) {
  final local = DateTime.fromMillisecondsSinceEpoch(seconds * 1000);
  final day = normalizeDay(local);
  // Compared with the day's first instant and not with 0:00, which a zone
  // changing its clocks at midnight skips once a year.
  if (day.isAtSameMomentAs(local)) return day;
  const tenHours = 10 * 60 * 60;
  const secondsPerDay = 24 * 60 * 60;
  final utc = DateTime.fromMillisecondsSinceEpoch(
    (seconds + secondsPerDay - tenHours - 1) * 1000,
    isUtc: true,
  );
  return DateTime(utc.year, utc.month, utc.day);
}

/// Whether [value] is already a day as [CivilDayConverter] writes it.
///
/// A stored midnight never is: every zone's offset is a multiple of 15 minutes,
/// so its seconds are a multiple of 100, which reads as a day 0. The migration
/// can therefore run over the same rows twice, after having been interrupted.
bool isStoredDay(int value) {
  final month = value ~/ 100 % 100;
  final day = value % 100;
  return value >= 10000101 &&
      value <= 99991231 &&
      month >= 1 &&
      month <= 12 &&
      day >= 1 &&
      day <= 31;
}
