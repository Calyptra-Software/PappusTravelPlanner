import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Loads the time zones of the IANA database, which turn the UTC times of a
/// connection into the local time at each stop.
///
/// All of them, not the package's default selection: that one leaves out every
/// name that is only a link to another zone, such as `Europe/Stockholm` or
/// `Europe/Amsterdam`. The place search answers with those. The connections of
/// Transitous name the zone linked to instead (`Europe/Berlin` for Stockholm),
/// but a stop in a zone the app does not know would be read in the device's.
void loadTimeZones() => tzdata.initializeTimeZones();

/// The time zone of the IANA name [name], or null where there is none or this
/// build does not know it.
tz.Location? timeZoneNamed(String? name) {
  if (name == null) return null;
  try {
    return tz.getLocation(name);
  } on tz.LocationNotFoundException {
    return null;
  }
}

/// Tells whether the device has changed its time zone.
class TimeZoneWatch {
  Object _seen = _zone();

  /// Whether the zone is another one than at the last call, or than when this
  /// was made.
  bool changed() {
    final now = _zone();
    if (now == _seen) return false;
    _seen = now;
    return true;
  }

  /// What tells one zone from another. The offset of today alone would not:
  /// two zones may agree in winter and differ in summer.
  static Object _zone() {
    final now = DateTime.now();
    return (
      now.timeZoneName,
      DateTime(now.year).timeZoneOffset,
      DateTime(now.year, 7).timeZoneOffset,
    );
  }
}
