import '../../core/format/date_format.dart';
import '../../data/database/app_database.dart';

/// A day of the itinerary reads as a list of **blocks**: either a single item
/// sitting directly on the day, or a whole decision — a set of competing
/// alternatives, of which one is chosen — occupying one slot. Both share the
/// day's ordering space, so dragging reorders blocks, not the items hidden
/// inside a branch.
///
/// Pure (like `trip_stats.dart` and `live_items.dart`), so the assembly is
/// unit-testable without a database or a widget tree.
sealed class DayBlock {
  const DayBlock();

  /// The block's slot within its day.
  int get sortOrder;
}

/// One itinerary item sitting directly on the day (not inside any branch).
final class ItemBlock extends DayBlock {
  const ItemBlock(this.item);

  final ItineraryItem item;

  @override
  int get sortOrder => item.sortOrder;
}

/// A whole group — a run of entries sharing one ticket — occupying **one** slot.
///
/// A group is a single thing to the plan ("the train to Rome"), so it is a
/// single thing to the list: it drags as one, and no drag can take a leg out of
/// the middle of it. Its members are still reorderable among themselves, in the
/// run's own list, exactly as a decision's options are reordered inside their
/// card. That is the same rule as everywhere here — a drag reorders *within* a
/// list, and crossing between lists is the explicit move/copy.
///
/// The run takes as many sort orders as it has members (they are ordinary items
/// in the day's ordering space); [sortOrder] is the first one, which is the slot
/// the run occupies.
///
/// A decision can be a stretch of the run (`AlternativeSets.groupId`): it is a
/// member too, holding one slot among the entries ([members]), and its options'
/// entries are not in [items].
final class GroupBlock extends DayBlock {
  GroupBlock({
    required this.groupId,
    required this.items,
    this.decisions = const [],
  });

  final int groupId;

  /// The run's member entries, in order. Never empty — a block is built only
  /// from entries that are there, and a run holding a decision keeps one.
  final List<ItineraryItem> items;

  /// The decisions inside the run, in order.
  final List<DecisionBlock> decisions;

  /// The run as it reads: its entries and its decisions in one order, each an
  /// [ItemBlock] or a [DecisionBlock]. What the band draws and reorders.
  late final List<DayBlock> members = items.isEmpty || decisions.isEmpty
      ? [for (final item in items) ItemBlock(item)]
      : ([for (final item in items) ItemBlock(item), ...decisions]
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)));

  /// The entries the run stands for as the plan has it: its own, with each
  /// decision's chosen option in its place.
  List<ItineraryItem> get liveItems => itemsInDayOrder(members);

  @override
  int get sortOrder => members.first.sortOrder;
}

/// A decision on the day: its branches in swipe order, each with its items.
final class DecisionBlock extends DayBlock {
  const DecisionBlock({
    required this.set,
    required this.branches,
    required this.itemsByBranch,
  });

  final AlternativeSet set;

  /// The competing options, in the order they are swiped through.
  final List<Alternative> branches;

  /// Each branch's items, in branch order. A branch with nothing planned yet is
  /// present with an empty list.
  final Map<int, List<ItineraryItem>> itemsByBranch;

  /// The branch the plan currently follows. `AlternativeDao` keeps exactly one
  /// chosen, but fall back to the first so a malformed set still renders.
  Alternative get chosen =>
      branches.firstWhere((b) => b.chosen, orElse: () => branches.first);

  @override
  int get sortOrder => set.sortOrder;
}

/// [items] (one list, already in order) as blocks: a loose entry is one block,
/// and each group is one block holding its whole run, with the decisions
/// [decisionsByGroup] names for it among its members.
///
/// Used for both lists a run can sit in — a day's loose entries, and one option
/// of a decision — so a group reads and drags the same way in either.
///
/// A group's members are collected by their `groupId` rather than by being
/// neighbours in the list. They *are* neighbours (a group is one contiguous run,
/// which is what `GroupDao.groupItems` builds and what this model then keeps
/// true), but a database written by an older version could hold a run some drag
/// had split; drawing that as two bands with one id — and the shared ticket
/// printed under each of them — is worse than closing the gap.
List<DayBlock> buildItemBlocks(
  List<ItineraryItem> items, {
  Map<int, List<DecisionBlock>> decisionsByGroup = const {},
}) {
  // Where each block goes, as a loose entry or the run's first member: a run is
  // built only once all its members are known.
  final order = <Object>[];
  final runs = <int, List<ItineraryItem>>{};
  for (final item in items) {
    final groupId = item.groupId;
    if (groupId == null) {
      order.add(ItemBlock(item));
      continue;
    }
    final run = runs[groupId];
    if (run != null) {
      run.add(item);
      continue;
    }
    runs[groupId] = [item];
    order.add(groupId);
  }
  final blocks = <DayBlock>[
    for (final entry in order)
      switch (entry) {
        final DayBlock block => block,
        final int groupId => GroupBlock(
          groupId: groupId,
          items: runs[groupId]!,
          decisions: decisionsByGroup[groupId] ?? const [],
        ),
        _ => throw StateError('unreachable'),
      },
  ];
  blocks.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  return blocks;
}

/// Assembles [day]'s blocks, in the order they are shown.
///
/// [items] is a trip's whole itinerary (loose items *and* branch items, as
/// `itineraryProvider` yields it), already ordered by day / sort / time; [sets]
/// and [branchesBySet] are the trip's decisions. A set's branch items are found
/// through their branch, not their date, so they follow the decision they belong
/// to.
List<DayBlock> buildDayBlocks({
  required DateTime day,
  required List<ItineraryItem> items,
  required Map<int, AlternativeSet> sets,
  required Map<int, List<Alternative>> branchesBySet,
}) {
  final itemsByBranch = <int, List<ItineraryItem>>{};
  final loose = <ItineraryItem>[];

  for (final item in items) {
    final branchId = item.alternativeId;
    if (branchId != null) {
      itemsByBranch.putIfAbsent(branchId, () => []).add(item);
    } else if (normalizeDay(item.date) == day) {
      loose.add(item);
    }
  }

  final decisions = <DecisionBlock>[];
  for (final set in sets.values) {
    if (normalizeDay(set.date) != day) continue;
    final branches = branchesBySet[set.id] ?? const [];
    // A set with no branches is transient at most (the DAO dissolves one that
    // loses its last branch); skip it rather than render an empty card.
    if (branches.isEmpty) continue;
    decisions.add(
      DecisionBlock(
        set: set,
        branches: branches,
        itemsByBranch: {
          for (final branch in branches)
            branch.id: itemsByBranch[branch.id] ?? const [],
        },
      ),
    );
  }
  decisions.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  // A decision inside a run is drawn in it, when the run has a member on this
  // day; one whose run has none here (which `GroupDao` does not leave behind)
  // stands on the day rather than vanishing.
  final runsToday = {
    for (final item in loose)
      if (item.groupId != null) item.groupId!,
  };
  final decisionsByGroup = <int, List<DecisionBlock>>{};
  final onDay = <DecisionBlock>[];
  for (final decision in decisions) {
    final groupId = decision.set.groupId;
    if (groupId != null && runsToday.contains(groupId)) {
      decisionsByGroup.putIfAbsent(groupId, () => []).add(decision);
    } else {
      onDay.add(decision);
    }
  }

  final blocks = [
    ...buildItemBlocks(loose, decisionsByGroup: decisionsByGroup),
    ...onDay,
  ];
  blocks.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  return blocks;
}

/// [blocks]' items as one flat list, in the order the day reads them: a loose
/// item in its slot, a whole run in the slot its group occupies, and a
/// decision's *chosen* option's items in the slot the decision occupies, inside
/// a run as on the day.
///
/// This is the only correct way to walk a day's live items in order. Filtering
/// the trip's items with `liveItems` keeps them sorted by `sortOrder`, but a
/// branch item's `sortOrder` orders it *within its branch* — it shares no
/// ordering space with the day's loose items, so a branch's first item would
/// jump ahead of the loose items it comes after.
List<ItineraryItem> itemsInDayOrder(List<DayBlock> blocks) => [
  for (final block in blocks)
    ...switch (block) {
      ItemBlock(:final item) => [item],
      GroupBlock(:final members) => itemsInDayOrder(members),
      DecisionBlock(:final chosen, :final itemsByBranch) =>
        itemsByBranch[chosen.id] ?? const <ItineraryItem>[],
    },
];

/// The live entries of the run [groupId] in the order its band reads them:
/// its own entries, and for each decision inside it the chosen option's
/// entries where the decision stands. Day by day, for a run that reaches past
/// midnight. What a journey or a navigation along the run follows.
List<ItineraryItem> runInDayOrder({
  required int groupId,
  required List<ItineraryItem> items,
  required Map<int, AlternativeSet> sets,
  required Map<int, List<Alternative>> branchesBySet,
}) {
  final days = {
    for (final item in items)
      if (item.groupId == groupId) normalizeDay(item.date),
  }.toList()..sort();
  return [
    for (final day in days)
      for (final block in buildDayBlocks(
        day: day,
        items: items,
        sets: sets,
        branchesBySet: branchesBySet,
      ))
        if (block case GroupBlock(
          groupId: final id,
          :final liveItems,
        ) when id == groupId)
          ...liveItems,
  ];
}

/// The live entries of [run] before and after its decision [decision], each
/// in day order: what a route planned into one of the decision's options fits
/// between. Both empty when [decision] is not one of [run]'s members.
({List<ItineraryItem> before, List<ItineraryItem> after}) aroundInRun(
  GroupBlock run,
  DecisionBlock decision,
) {
  final members = run.members;
  final index = members.indexWhere(
    (m) => m is DecisionBlock && m.set.id == decision.set.id,
  );
  if (index < 0) return (before: const [], after: const []);
  return (
    before: itemsInDayOrder(members.sublist(0, index)),
    after: itemsInDayOrder(members.sublist(index + 1)),
  );
}

/// An entry that began on an earlier day and is still running on this one — a
/// night train on the morning it arrives, a festival on its second day.
///
/// Not a [DayBlock]: the entry belongs to the day it starts on, where it is
/// planned, dragged and counted, and a day's blocks are what its reorderable
/// list is indexed by. So the day it runs into only *refers* to it, above its
/// own blocks, the way a timetable prints "arr. 07:12" under the next day's
/// heading. Nothing about it is counted again: its costs stay in the day it
/// left on, and an export reads the entry once.
final class Continuation {
  const Continuation({required this.item, required this.daysAfter});

  final ItineraryItem item;

  /// How many days after the day it started this is: 1 on the morning after.
  final int daysAfter;

  /// Whether the entry ends on this day, rather than running through it.
  bool get arrives => daysAfter == item.endDayOffset;
}

/// The entries running into [day] from an earlier one, earliest start first.
///
/// Only the plan as it stands: a loose entry, or one in the **chosen** option of
/// its decision — an option not taken is not travelling through anyone's
/// morning. A branch entry starts on its decision's day, not on its own date,
/// the rule [buildDayBlocks] follows for where it is drawn.
List<Continuation> continuationsOn({
  required DateTime day,
  required List<ItineraryItem> items,
  required Map<int, AlternativeSet> sets,
  required Map<int, List<Alternative>> branchesBySet,
}) {
  final chosenSetOf = <int, int>{
    for (final entry in branchesBySet.entries)
      for (final branch in entry.value)
        if (branch.chosen) branch.id: entry.key,
  };
  final continuations = <Continuation>[];
  for (final item in items) {
    if (item.endDayOffset == 0) continue;
    final branchId = item.alternativeId;
    final start = branchId == null
        ? item.date
        : sets[chosenSetOf[branchId]]?.date;
    // An entry of an option not chosen has no set to look up here.
    if (start == null) continue;
    final daysAfter = daysBetween(normalizeDay(start), day);
    if (daysAfter < 1 || daysAfter > item.endDayOffset) continue;
    continuations.add(Continuation(item: item, daysAfter: daysAfter));
  }
  // Earliest start first; entries that left on the same day keep the order
  // the itinerary gave them (List.sort is not stable, hence the index).
  final order = {for (final (i, c) in continuations.indexed) c: i};
  continuations.sort((a, b) {
    final byStart = b.daysAfter.compareTo(a.daysAfter);
    return byStart != 0 ? byStart : order[a]!.compareTo(order[b]!);
  });
  return continuations;
}
