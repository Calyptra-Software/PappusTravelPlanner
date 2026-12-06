import 'package:flutter_riverpod/flutter_riverpod.dart';

/// The days one trip's statistics are narrowed to, or null for the whole trip.
///
/// Set on the trip's statistics screen and read by its three tabs only, through
/// the `shown…` providers, never by the per-trip figures the all-trips
/// statistics merge: a selection made on one trip must not move a total about
/// all of them.
///
/// **Not remembered**, for the reason `statsTripQueryProvider` is not: a
/// statistic is one question, and a selection left standing from last time
/// would be read as the whole trip.
final statsDaysProvider = NotifierProvider.autoDispose
    .family<StatsDaysController, Set<DateTime>?, int>(StatsDaysController.new);

class StatsDaysController extends Notifier<Set<DateTime>?> {
  StatsDaysController(this.tripId);

  final int tripId;

  @override
  Set<DateTime>? build() => null;

  void setDays(Set<DateTime>? days) => state = days;
}
