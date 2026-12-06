/// Distances and heights summed for the statistics.
///
/// Unlike `distance_format.dart`, which names one line's length to tell it from
/// another, these are totals that run into the thousands, so they are grouped
/// the locale's way: "1.234 km" in German, "1,234 km" in English.
library;

import 'package:intl/intl.dart';

/// Formats a summed distance, e.g. `820 m`, `4.2 km`, `1,234 km`: meters below
/// one kilometer, one decimal below ten, none from there on.
String formatDistanceTotal(double meters, String localeName) {
  final format = NumberFormat.decimalPattern(localeName);
  if (meters < 1000) return '${format.format(meters.round())} m';
  final km = meters / 1000;
  format
    ..minimumFractionDigits = 0
    ..maximumFractionDigits = km < 10 ? 1 : 0;
  return '${format.format(km)} km';
}

/// Formats a summed height difference in whole meters, e.g. `1,230 m`.
String formatHeightTotal(double meters, String localeName) =>
    '${NumberFormat.decimalPattern(localeName).format(meters.round())} m';
