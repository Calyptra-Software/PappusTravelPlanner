import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../../data/database/daos/trip_merge_dao.dart' show TripBeforeMerge;

/// What undoes the last merge, while the app runs.
///
/// Kept in memory only: it holds the photos the merge deleted, and it is for
/// noticing right afterwards that something went wrong, not for going back days
/// later. Another database empties it.
final lastMergeProvider = NotifierProvider<LastMerge, TripBeforeMerge?>(
  LastMerge.new,
);

class LastMerge extends Notifier<TripBeforeMerge?> {
  @override
  TripBeforeMerge? build() {
    ref.watch(repositoryProvider);
    return null;
  }

  void remember(TripBeforeMerge before) => state = before;

  void forget() => state = null;
}
