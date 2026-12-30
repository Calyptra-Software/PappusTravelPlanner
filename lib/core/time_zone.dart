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
