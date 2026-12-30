import 'package:drift/drift.dart';

import '../app_database.dart';
import '../civil_day.dart';
import '../item_copy.dart';
import '../run_slots.dart';
import '../tables.dart';

part 'alternative_dao.g.dart';

/// Manages [AlternativeSets] and [Alternatives]: competing versions of one
/// stretch of a day, of which exactly one is chosen (and, once the day is over,
/// marked as the one actually done).
///
/// Two invariants are maintained here rather than in the schema:
///
/// - **At most one branch per set is chosen**, and exactly one is whenever the
///   set has any branches at all — mirroring how [CostDao.setMePerson] keeps a
///   single [People.isMe]. A set without a chosen branch would leave the day with
///   nothing to show and its costs counting toward nothing.
/// - **A set always holds at least two branches.** One left with a single branch
///   is no longer a decision, so it is flattened: that branch's items are
///   promoted back to loose items in the day and the set disappears — the mirror
///   image of [GroupDao]'s dissolving of a degenerate group.
///
/// Also owns [ItineraryItems] so moving items into and out of branches, and
/// re-numbering the day around them, runs in one transaction.
@DriftAccessor(
  tables: [AlternativeSets, Alternatives, ItineraryItems, ItemGroups],
)
class AlternativeDao extends DatabaseAccessor<AppDatabase>
    with _$AlternativeDaoMixin {
  AlternativeDao(super.db);

  /// All of a trip's decision points, keyed by id, so the timeline can place
  /// each one in its day without a stream per set.
  Stream<Map<int, AlternativeSet>> watchSetsForTrip(int tripId) =>
      _setsForTrip(tripId).watch().map(_setsById);

  /// The same, as a question asked at a moment. The counterpart of
  /// [ItineraryDao.itemsFor], and there for the same two reasons: a caller
  /// assembling a plan to *choose* from wants it to hold still, and a drift
  /// `.watch()` never resolves under `flutter_test`'s clock.
  Future<Map<int, AlternativeSet>> setsForTrip(int tripId) =>
      _setsForTrip(tripId).get().then(_setsById);

  /// The branches of every set in a trip, keyed by set id and in swipe order.
  /// Sets with no branches (transient at most) are absent from the map.
  Stream<Map<int, List<Alternative>>> watchBranchesForTrip(int tripId) =>
      _branchesForTrip(tripId).watch().map(_branchesBySet);

  /// The same, read once. See [setsForTrip].
  Future<Map<int, List<Alternative>>> branchesForTrip(int tripId) =>
      _branchesForTrip(tripId).get().then(_branchesBySet);

  SimpleSelectStatement<$AlternativeSetsTable, AlternativeSet> _setsForTrip(
    int tripId,
  ) => select(alternativeSets)..where((s) => s.tripId.equals(tripId));

  JoinedSelectStatement _branchesForTrip(int tripId) =>
      select(alternatives).join([
          innerJoin(
            alternativeSets,
            alternativeSets.id.equalsExp(alternatives.setId),
          ),
        ])
        ..where(alternativeSets.tripId.equals(tripId))
        ..orderBy([OrderingTerm(expression: alternatives.sortOrder)]);

  Map<int, AlternativeSet> _setsById(List<AlternativeSet> rows) => {
    for (final s in rows) s.id: s,
  };

  Map<int, List<Alternative>> _branchesBySet(List<TypedResult> rows) {
    final bySet = <int, List<Alternative>>{};
    for (final row in rows) {
      final branch = row.readTable(alternatives);
      bySet.putIfAbsent(branch.setId, () => []).add(branch);
    }
    return bySet;
  }

  /// Turns an existing item into a decision point: the item — together with its
  /// whole group, if it is grouped, since a group never straddles two branches —
  /// moves into a first branch, which is chosen, and an empty second branch is
  /// added for the alternative the user is about to plan. Returns the new set's
  /// id.
  ///
  /// The set takes over the item's slot in the day, so the surrounding entries
  /// keep their order. Throws if the item is already inside a branch, or if it
  /// belongs to a group spanning several days — branches are day-scoped, so such
  /// a group has no single day to sit on.
  Future<int> createSetFromItem(int itemId, {String? label}) {
    return transaction(() async {
      final item = await _item(itemId);
      if (item.alternativeId != null) {
        throw ArgumentError.value(
          itemId,
          'itemId',
          'Item is already inside a branch.',
        );
      }
      final members = item.groupId == null
          ? [item]
          : await _groupMembers(item.groupId!);
      if (item.groupId != null &&
          (await attachedDatabase.groupDao.setsInRun(
            item.groupId!,
          )).isNotEmpty) {
        throw ArgumentError.value(
          itemId,
          'itemId',
          'A run holding a decision cannot become an option: decisions nest '
              'one level deep.',
        );
      }
      if (members.map((m) => m.date).toSet().length > 1) {
        throw ArgumentError.value(
          itemId,
          'itemId',
          'A group spanning several days cannot become an alternative.',
        );
      }

      final anchor = members.first;
      final setId = await into(alternativeSets).insert(
        AlternativeSetsCompanion.insert(
          tripId: item.tripId,
          date: anchor.date,
          sortOrder: Value(anchor.sortOrder),
          label: Value(_clean(label)),
        ),
      );
      final chosen = await into(alternatives).insert(
        AlternativesCompanion.insert(
          setId: setId,
          sortOrder: const Value(0),
          chosen: const Value(true),
        ),
      );
      await into(alternatives).insert(
        AlternativesCompanion.insert(setId: setId, sortOrder: const Value(1)),
      );
      // Inside a branch, sortOrder orders the items within that branch.
      for (var i = 0; i < members.length; i++) {
        await (update(
          itineraryItems,
        )..where((it) => it.id.equals(members[i].id))).write(
          ItineraryItemsCompanion(
            alternativeId: Value(chosen),
            sortOrder: Value(i),
          ),
        );
      }
      return setId;
    });
  }

  /// Turns a stretch of a run into a decision that stays **inside** the run:
  /// [itemIds] move into a first option, which is chosen, an empty second one
  /// is added, and the decision takes the stretch's slot among the run's
  /// members. The run keeps its shared cost and files, so a ski day keeps one
  /// pass while one descent gets a variant. Returns the new set's id.
  ///
  /// The entries leave the group as they enter the option: an option inside a
  /// run holds no groups, the run's ticket already covering it.
  ///
  /// Throws unless [itemIds] are members of one run that sits loose on its day,
  /// are on one day, follow each other in the run with no decision between
  /// them, and leave at least one member of the run outside the stretch. That
  /// last rule keeps every reader that asks a run's members whether its ticket
  /// counts right, an older app reading a shared trip included. A whole run
  /// becomes an option through [createSetFromItem].
  Future<int> createSetInRun(List<int> itemIds, {String? label}) {
    return transaction(() async {
      if (itemIds.isEmpty) {
        throw ArgumentError.value(itemIds, 'itemIds', 'No entries given.');
      }
      final first = await _item(itemIds.first);
      final groupId = first.groupId;
      if (groupId == null || first.alternativeId != null) {
        throw ArgumentError.value(
          itemIds,
          'itemIds',
          'Only a stretch of a run on its day can become a decision in it.',
        );
      }
      final slots = await attachedDatabase.groupDao.runSlots(groupId);
      final chosenIds = itemIds.toSet();
      final indices = [
        for (final (i, slot) in slots.indexed)
          if (slot case RunItemSlot(
            :final item,
          ) when chosenIds.contains(item.id))
            i,
      ];
      final members = slots.whereType<RunItemSlot>().length;
      if (indices.length != chosenIds.length ||
          indices.last - indices.first + 1 != indices.length) {
        throw ArgumentError.value(
          itemIds,
          'itemIds',
          'The entries are not one unbroken stretch of the run.',
        );
      }
      if (indices.length >= members) {
        throw ArgumentError.value(
          itemIds,
          'itemIds',
          'At least one entry of the run has to stay outside the decision.',
        );
      }
      final stretch = [for (final i in indices) (slots[i] as RunItemSlot).item];
      if (stretch.map((m) => m.date).toSet().length > 1) {
        throw ArgumentError.value(
          itemIds,
          'itemIds',
          'A stretch spanning several days cannot become a decision.',
        );
      }

      final anchor = stretch.first;
      final setId = await into(alternativeSets).insert(
        AlternativeSetsCompanion.insert(
          tripId: anchor.tripId,
          date: anchor.date,
          sortOrder: Value(anchor.sortOrder),
          label: Value(_clean(label)),
          groupId: Value(groupId),
        ),
      );
      final chosen = await into(alternatives).insert(
        AlternativesCompanion.insert(
          setId: setId,
          sortOrder: const Value(0),
          chosen: const Value(true),
        ),
      );
      await into(alternatives).insert(
        AlternativesCompanion.insert(setId: setId, sortOrder: const Value(1)),
      );
      for (final (i, member) in stretch.indexed) {
        await (update(
          itineraryItems,
        )..where((it) => it.id.equals(member.id))).write(
          ItineraryItemsCompanion(
            alternativeId: Value(chosen),
            groupId: const Value(null),
            sortOrder: Value(i),
          ),
        );
      }
      return setId;
    });
  }

  /// Whether [alternativeId] is an option of a decision inside a run. Such an
  /// option holds no groups: the run's ticket already covers it, and a group in
  /// it would be a ticket inside a ticket. Null (no option) answers false.
  Future<bool> isOptionInRun(int? alternativeId) async {
    if (alternativeId == null) return false;
    final query = select(alternatives).join([
      innerJoin(
        alternativeSets,
        alternativeSets.id.equalsExp(alternatives.setId),
      ),
    ])..where(alternatives.id.equals(alternativeId));
    final row = await query.getSingleOrNull();
    return row?.readTable(alternativeSets).groupId != null;
  }

  /// Adds a further, empty branch at the end of a set. Returns its id.
  Future<int> addAlternative(int setId, {String? label}) {
    return transaction(() async {
      final maxExpr = alternatives.sortOrder.max();
      final query = selectOnly(alternatives)
        ..addColumns([maxExpr])
        ..where(alternatives.setId.equals(setId));
      final row = await query.getSingleOrNull();
      final next = (row?.read(maxExpr) ?? -1) + 1;
      return into(alternatives).insert(
        AlternativesCompanion.insert(
          setId: setId,
          sortOrder: Value(next),
          label: Value(_clean(label)),
        ),
      );
    });
  }

  /// Adds a new option to a decision that is a **copy** of an existing one — the
  /// usual way a third option is planned: "same as B, but…". The copy is *not*
  /// chosen (it is a fresh candidate to weigh, and the set already has its one
  /// chosen), and returns its id so the card can swipe to it.
  ///
  /// Grouping inside the option is kept — a shared-ticket run is part of what
  /// the option *is* — by cloning each source group into a fresh one. Costs are
  /// not copied ([copyItemPlan]); a duplicated option is a plan to price afresh.
  Future<int> duplicateAlternative(int alternativeId) {
    return transaction(() async {
      final source = await _alternative(alternativeId);
      final newBranchId = await addAlternative(source.setId);
      final items = await _branchItems(alternativeId);
      // A branch item's group is internal to the branch; remap each to a new
      // one so the copy's bundling is its own, not shared with the original.
      final groupMap = <int, int>{};
      for (var i = 0; i < items.length; i++) {
        final item = items[i];
        int? newGroup;
        final sourceGroup = item.groupId;
        if (sourceGroup != null) {
          newGroup = groupMap[sourceGroup];
          if (newGroup == null) {
            final group = await (select(
              itemGroups,
            )..where((g) => g.id.equals(sourceGroup))).getSingle();
            newGroup = await into(itemGroups).insert(
              ItemGroupsCompanion.insert(
                tripId: group.tripId,
                label: Value(group.label),
                collapsed: Value(group.collapsed),
              ),
            );
            groupMap[sourceGroup] = newGroup;
          }
        }
        final copy = await into(itineraryItems).insert(
          copyItemPlan(
            item,
            date: item.date,
            alternativeId: newBranchId,
            groupId: newGroup,
            sortOrder: i,
          ),
        );
        // Part of what the option *is*, like its grouping — and unlike its
        // costs.
        await attachedDatabase.trackDao.copyItemTracks(item.id, copy);
      }
      return newBranchId;
    });
  }

  /// Copies a decision inside a run into the run [groupId] (a copy of that run)
  /// at [date] and [sortOrder]: every option, in order, with which one is
  /// chosen, and each option's entries through [copyItemPlan], so neither
  /// their costs nor their ticks come along. Returns the new set's id.
  ///
  /// For `GroupDao.copyGroup`. An option inside a run holds no groups, so its
  /// entries are copied loose.
  Future<int> copySet(
    int setId, {
    required DateTime date,
    required int sortOrder,
    required int groupId,
  }) {
    return transaction(() async {
      final source = await _set(setId);
      final newSetId = await into(alternativeSets).insert(
        AlternativeSetsCompanion.insert(
          tripId: source.tripId,
          date: date,
          sortOrder: Value(sortOrder),
          label: Value(source.label),
          groupId: Value(groupId),
        ),
      );
      for (final branch in await _branches(setId)) {
        final newBranchId = await into(alternatives).insert(
          AlternativesCompanion.insert(
            setId: newSetId,
            label: Value(branch.label),
            sortOrder: Value(branch.sortOrder),
            chosen: Value(branch.chosen),
          ),
        );
        for (final item in await _branchItems(branch.id)) {
          final copy = await into(itineraryItems).insert(
            copyItemPlan(
              item,
              date: date,
              alternativeId: newBranchId,
              sortOrder: item.sortOrder,
            ),
          );
          await attachedDatabase.trackDao.copyItemTracks(item.id, copy);
        }
      }
      return newSetId;
    });
  }

  /// Selects the branch the plan follows, clearing the set's previous choice.
  /// This is what moves the trip's totals: only the chosen branch's costs count.
  Future<void> chooseAlternative(int alternativeId) {
    return transaction(() async {
      final branch = await _alternative(alternativeId);
      await (update(alternatives)..where((a) => a.setId.equals(branch.setId)))
          .write(const AlternativesCompanion(chosen: Value(false)));
      await (update(alternatives)..where((a) => a.id.equals(alternativeId)))
          .write(const AlternativesCompanion(chosen: Value(true)));
    });
  }

  /// Deletes a branch **and every item in it** (a branch's items exist only as
  /// part of it), then tidies the set: one left with a single branch is
  /// flattened back into the day, and one that just lost its chosen branch
  /// falls back to its first.
  Future<void> deleteAlternative(int alternativeId) {
    return transaction(() async {
      final branch = await _alternative(alternativeId);
      // Items (and, through them, their costs) cascade with the branch.
      await (delete(
        alternatives,
      )..where((a) => a.id.equals(alternativeId))).go();
      await _tidySet(branch.setId);
    });
  }

  /// Resolves a decision by keeping one branch and discarding the rest: its
  /// items become ordinary items of the day again, in the set's old slot, and
  /// the set — with every other branch and their items — is deleted.
  ///
  /// The destructive way to settle a decision: use it once an option is not just
  /// chosen but the others are no longer worth keeping. Simply leaving the set in
  /// place, with the option that happened chosen, keeps the roads not taken.
  Future<void> keepOnly(int alternativeId) {
    return transaction(() async => _flatten(await _alternative(alternativeId)));
  }

  /// Discards a whole decision: the set, all its branches and all their items
  /// (and those items' costs). Nothing is promoted back into the day. A run the
  /// decision was a stretch of is tidied as after deleting a member of it.
  Future<int> deleteSet(int setId) {
    return transaction(() async {
      final set = await (select(
        alternativeSets,
      )..where((s) => s.id.equals(setId))).getSingleOrNull();
      final deleted = await (delete(
        alternativeSets,
      )..where((s) => s.id.equals(setId))).go();
      if (set?.groupId case final groupId?) {
        await attachedDatabase.groupDao.tidyRun(groupId);
      }
      return deleted;
    });
  }

  /// Moves a set to another slot in its day, when the timeline's blocks — that
  /// day's loose items and decisions alike — are dragged into a new order.
  Future<void> setSortOrder(int setId, int sortOrder) {
    return (update(alternativeSets)..where((s) => s.id.equals(setId))).write(
      AlternativeSetsCompanion(sortOrder: Value(sortOrder)),
    );
  }

  /// Sets a set's display name (null/empty clears it, falling back to the
  /// default label in the UI).
  Future<void> setSetLabel(int setId, String? label) {
    return (update(alternativeSets)..where((s) => s.id.equals(setId))).write(
      AlternativeSetsCompanion(label: Value(_clean(label))),
    );
  }

  /// Sets a branch's display name (null/empty falls back to "Option A/B/C").
  Future<void> setAlternativeLabel(int alternativeId, String? label) {
    return (update(alternatives)..where((a) => a.id.equals(alternativeId)))
        .write(AlternativesCompanion(label: Value(_clean(label))));
  }

  // --- internals ---

  /// Promotes [branch]'s items back into the day as loose items, then deletes
  /// the set (cascading every other branch and its items). A decision inside a
  /// run hands them back to the run, where the stretch they were came from.
  ///
  /// The set held one slot in the day's ordering space but its items need one
  /// each, so the day's later entries — loose items and other sets alike — are
  /// shifted up to make room, keeping the day's order intact.
  Future<void> _flatten(Alternative branch) async {
    final set = await _set(branch.setId);
    final members = await _branchItems(branch.id);

    final shift = members.length - 1;
    if (shift > 0) {
      await customUpdate(
        'UPDATE itinerary_items SET sort_order = sort_order + ? '
        'WHERE trip_id = ? AND date = ? AND alternative_id IS NULL '
        'AND sort_order > ?',
        variables: [
          Variable.withInt(shift),
          Variable.withInt(set.tripId),
          Variable.withInt(const CivilDayConverter().toSql(set.date)),
          Variable.withInt(set.sortOrder),
        ],
        updates: {itineraryItems},
      );
      await customUpdate(
        'UPDATE alternative_sets SET sort_order = sort_order + ? '
        'WHERE trip_id = ? AND date = ? AND sort_order > ?',
        variables: [
          Variable.withInt(shift),
          Variable.withInt(set.tripId),
          Variable.withInt(const CivilDayConverter().toSql(set.date)),
          Variable.withInt(set.sortOrder),
        ],
        updates: {alternativeSets},
      );
    }

    // Detach the items *before* dropping the set, or they would cascade with it.
    for (var i = 0; i < members.length; i++) {
      await (update(
        itineraryItems,
      )..where((it) => it.id.equals(members[i].id))).write(
        ItineraryItemsCompanion(
          alternativeId: const Value(null),
          sortOrder: Value(set.sortOrder + i),
          // An option inside a run holds no groups, so nothing is overwritten.
          groupId: set.groupId == null
              ? const Value.absent()
              : Value(set.groupId),
        ),
      );
    }
    await (delete(alternativeSets)..where((s) => s.id.equals(set.id))).go();
  }

  /// Restores the set's invariants after a branch was removed: no branches left
  /// means the set goes; a single branch left means it is no longer a decision
  /// and is flattened back into the day; and a set whose chosen branch is gone
  /// falls back to its first, so there is always exactly one chosen.
  Future<void> _tidySet(int setId) async {
    final branches = await _branches(setId);
    if (branches.isEmpty) {
      await deleteSet(setId);
      return;
    }
    if (branches.length == 1) {
      await _flatten(branches.single);
      return;
    }
    if (!branches.any((b) => b.chosen)) {
      await (update(alternatives)..where((a) => a.id.equals(branches.first.id)))
          .write(const AlternativesCompanion(chosen: Value(true)));
    }
  }

  Future<ItineraryItem> _item(int id) =>
      (select(itineraryItems)..where((i) => i.id.equals(id))).getSingle();

  Future<Alternative> _alternative(int id) =>
      (select(alternatives)..where((a) => a.id.equals(id))).getSingle();

  Future<AlternativeSet> _set(int id) =>
      (select(alternativeSets)..where((s) => s.id.equals(id))).getSingle();

  /// A set's branches in swipe order.
  Future<List<Alternative>> _branches(int setId) {
    return (select(alternatives)
          ..where((a) => a.setId.equals(setId))
          ..orderBy([(a) => OrderingTerm(expression: a.sortOrder)]))
        .get();
  }

  /// A branch's items in timeline order.
  Future<List<ItineraryItem>> _branchItems(int alternativeId) {
    return (select(itineraryItems)
          ..where((i) => i.alternativeId.equals(alternativeId))
          ..orderBy([
            (i) => OrderingTerm(expression: i.sortOrder),
            (i) => OrderingTerm(
              expression: i.startMinutes,
              nulls: NullsOrder.last,
            ),
          ]))
        .get();
  }

  /// A group's members in itinerary order (day, then manual sort, then time).
  Future<List<ItineraryItem>> _groupMembers(int groupId) {
    return (select(itineraryItems)
          ..where((i) => i.groupId.equals(groupId))
          ..orderBy([
            (i) => OrderingTerm(expression: i.date),
            (i) => OrderingTerm(expression: i.sortOrder),
            (i) => OrderingTerm(
              expression: i.startMinutes,
              nulls: NullsOrder.last,
            ),
          ]))
        .get();
  }

  String? _clean(String? label) {
    final trimmed = label?.trim();
    return trimmed == null || trimmed.isEmpty ? null : trimmed;
  }
}
