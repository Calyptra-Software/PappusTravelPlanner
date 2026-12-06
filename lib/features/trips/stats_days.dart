/// Narrowing one trip's statistics to some of its days.
///
/// Pure, like `trip_filter.dart`, so the rule for what a day owns is testable
/// without a database. An entry belongs to the day it starts on, the day it is
/// planned, dragged and counted on (`entry_times.dart`), so a night train counts
/// on the evening it leaves. A cost belongs to the day of what it hangs on: its
/// entry, or its group, which is always one run inside one day. A cost on the
/// trip itself has no day, and dividing it among the days would be invented, so
/// it is left out and counted ([DayCosts.leftOut]) for the screen to say so.
library;

import '../../core/format/civil_date.dart';
import '../../data/database/app_database.dart';

/// The days [items] start on, earliest first: what the statistics can be
/// narrowed to. A day with no entry has nothing to count.
List<DateTime> statDays(Iterable<ItineraryItem> items) =>
    {for (final item in items) normalizeDay(item.date)}.toList()..sort();

/// The entries of [items] that start on one of [days].
List<ItineraryItem> itemsOnDays(
  Iterable<ItineraryItem> items,
  Set<DateTime> days,
) => [
  for (final item in items)
    if (days.contains(normalizeDay(item.date))) item,
];

/// What [costsOnDays] keeps, and how many expenses it had to leave out for
/// having no day.
typedef DayCosts = ({List<Cost> costs, int leftOut});

/// The [costs] that fall on one of [days], placed through [items], every entry
/// of the trip (chosen or not, so a cost on any of them finds its day).
///
/// [DayCosts.leftOut] counts the **expenses** without a day: those on the trip
/// itself. Transfers are trip-level by construction and are left out as well,
/// but not counted, since they are not spending: a settlement squares debts and
/// a reimbursement brings money in, and neither belongs to a day either.
DayCosts costsOnDays(
  Iterable<Cost> costs,
  Iterable<ItineraryItem> items,
  Set<DateTime> days,
) {
  final itemDay = <int, DateTime>{};
  final groupDay = <int, DateTime>{};
  for (final item in items) {
    final day = normalizeDay(item.date);
    itemDay[item.id] = day;
    final group = item.groupId;
    if (group != null) groupDay[group] = day;
  }
  final kept = <Cost>[];
  var leftOut = 0;
  for (final cost in costs) {
    final itemId = cost.itemId;
    final groupId = cost.groupId;
    final day = itemId != null
        ? itemDay[itemId]
        : groupId != null
        ? groupDay[groupId]
        : null;
    if (day == null) {
      if (!cost.isTransfer) leftOut++;
    } else if (days.contains(day)) {
      kept.add(cost);
    }
  }
  return (costs: kept, leftOut: leftOut);
}
