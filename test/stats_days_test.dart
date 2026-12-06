import 'package:flutter_test/flutter_test.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/features/trips/stats_days.dart';

/// Covers what a day of a trip owns when its statistics are narrowed to some
/// days: the entries starting on it, and the costs on those entries and their
/// groups, never the trip's own.
void main() {
  final monday = DateTime(2026, 7, 6);
  final tuesday = DateTime(2026, 7, 7);
  final wednesday = DateTime(2026, 7, 8);

  ItineraryItem item(int id, DateTime date, {int? groupId}) => ItineraryItem(
    id: id,
    tripId: 1,
    date: date,
    sortOrder: id,
    kind: ItemKind.place,
    endDayOffset: 0,
    chordDisplay: TrackDisplay.auto,
    groupId: groupId,
  );

  Cost cost(int id, {int? itemId, int? groupId, bool isTransfer = false}) =>
      Cost(
        id: id,
        itemId: itemId,
        groupId: groupId,
        tripId: itemId == null && groupId == null ? 1 : null,
        amountMinor: 1000,
        currency: 1,
        reason: isTransfer ? '' : 'Dinner',
        paid: false,
        isTransfer: isTransfer,
        isReimbursement: false,
        createdAt: DateTime(2026),
      );

  test('offers each day with an entry once, earliest first', () {
    expect(
      statDays([item(1, wednesday), item(2, monday), item(3, wednesday)]),
      [monday, wednesday],
    );
    expect(statDays(const []), isEmpty);
  });

  test('keeps the entries starting on a picked day', () {
    final items = [item(1, monday), item(2, tuesday), item(3, wednesday)];
    expect(itemsOnDays(items, {monday, wednesday}).map((i) => i.id), [1, 3]);
  });

  test('places a cost by its entry or its group', () {
    final items = [
      item(1, monday),
      item(2, tuesday, groupId: 7),
      item(3, tuesday, groupId: 7),
    ];
    final onTuesday = costsOnDays(
      [cost(1, itemId: 1), cost(2, itemId: 2), cost(3, groupId: 7)],
      items,
      {tuesday},
    );
    expect(onTuesday.costs.map((c) => c.id), [2, 3]);
    expect(onTuesday.leftOut, 0);
  });

  test('leaves the trip\'s own expenses out, and counts them', () {
    final onMonday = costsOnDays(
      [cost(1, itemId: 1), cost(2), cost(3)],
      [item(1, monday)],
      {monday},
    );
    expect(onMonday.costs.map((c) => c.id), [1]);
    expect(onMonday.leftOut, 2);
  });

  test('leaves a transfer out without counting it as an expense', () {
    final onMonday = costsOnDays(
      [cost(1, itemId: 1), cost(2, isTransfer: true)],
      [item(1, monday)],
      {monday},
    );
    expect(onMonday.costs.map((c) => c.id), [1]);
    expect(onMonday.leftOut, 0);
  });
}
