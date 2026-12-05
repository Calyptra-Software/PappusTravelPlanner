import 'app_database.dart';

/// One slot of a run (an [ItemGroup]): a member entry, or a decision that is a
/// stretch of the run (`AlternativeSets.groupId`). Both hold one place in the
/// day's ordering space, so a run reads as these in order.
sealed class RunSlot {
  const RunSlot();

  DateTime get date;
  int get sortOrder;
}

/// A member of the run, sitting directly in it.
final class RunItemSlot extends RunSlot {
  const RunItemSlot(this.item);

  final ItineraryItem item;

  @override
  DateTime get date => item.date;

  @override
  int get sortOrder => item.sortOrder;
}

/// A decision inside the run. Its options' entries are not members of the run:
/// they belong to their option, and the decision holds their slot.
final class RunSetSlot extends RunSlot {
  const RunSetSlot(this.set);

  final AlternativeSet set;

  @override
  DateTime get date => set.date;

  @override
  int get sortOrder => set.sortOrder;
}

/// [items] (a run's members, in order) and [sets] (its decisions) merged into
/// the order the run reads: by day, then by slot. Stable, so members keep the
/// order they came in when two share a slot.
List<RunSlot> mergeRunSlots(
  List<ItineraryItem> items,
  List<AlternativeSet> sets,
) {
  final slots = <RunSlot>[
    for (final item in items) RunItemSlot(item),
    for (final set in sets) RunSetSlot(set),
  ];
  final indexed = slots.indexed.toList()
    ..sort((a, b) {
      final byDate = a.$2.date.compareTo(b.$2.date);
      if (byDate != 0) return byDate;
      final bySlot = a.$2.sortOrder.compareTo(b.$2.sortOrder);
      if (bySlot != 0) return bySlot;
      return a.$1.compareTo(b.$1);
    });
  return [for (final (_, slot) in indexed) slot];
}
