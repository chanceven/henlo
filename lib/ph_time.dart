/// Philippine time helpers (UTC+8, no daylight saving).
///
/// All "Philippine" DateTimes returned here hold Philippine wall-clock
/// values, regardless of the phone's timezone.
class PhTime {
  static const Duration _offset = Duration(hours: 8);

  /// Current Philippine date and time.
  static DateTime now() => fromUtc(DateTime.now());

  /// Today's Philippine date (time set to 00:00).
  static DateTime today() {
    final n = now();
    return DateTime(n.year, n.month, n.day);
  }

  /// Converts a Philippine date and time to the UTC moment to save.
  static DateTime toUtc(DateTime ph) => DateTime.utc(
        ph.year,
        ph.month,
        ph.day,
        ph.hour,
        ph.minute,
        ph.second,
      ).subtract(_offset);

  /// Converts a saved timestamp to Philippine date and time for display.
  static DateTime fromUtc(DateTime value) {
    final p = value.toUtc().add(_offset);
    return DateTime(
      p.year,
      p.month,
      p.day,
      p.hour,
      p.minute,
      p.second,
    );
  }
}