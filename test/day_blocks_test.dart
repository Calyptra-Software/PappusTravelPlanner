import 'package:flutter_test/flutter_test.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/features/itinerary/day_blocks.dart';

/// Covers [buildDayBlocks]: a day reads as an ordered list of blocks — its loose
/// items and its decisions, which share one ordering space.
void main() {
  final day = DateTime(2026, 7, 5);
  final otherDay = DateTime(2026, 7, 6);

  ItineraryItem item(
    int id, {
    required String title,
    required int sortOrder,
    int? alternativeId,
    int? groupId,
    DateTime? date,
    int endDayOffset = 0,
  }) => ItineraryItem(
    id: id,
    tripId: 1,
    date: date ?? day,
    sortOrder: sortOrder,
    kind: ItemKind.place,
    endDayOffset: endDayOffset,
    chordDisplay: TrackDisplay.auto,
    title: title,
    alternativeId: alternativeId,
    groupId: groupId,
  );

  AlternativeSet set(
    int id, {
    required int sortOrder,
    DateTime? date,
    int? groupId,
  }) => AlternativeSet(
    id: id,
    tripId: 1,
    date: date ?? day,
    sortOrder: sortOrder,
    groupId: groupId,
  );

  Alternative branch(
    int id, {
    required int setId,
    required int sortOrder,
    bool chosen = false,
  }) => Alternative(id: id, setId: setId, sortOrder: sortOrder, chosen: chosen);

  test('a decision takes its slot among the day\'s loose items', () {
    final blocks = buildDayBlocks(
      day: day,
      items: [
        item(1, title: 'Breakfast', sortOrder: 0),
        item(2, title: 'Museum', sortOrder: 0, alternativeId: 10),
        item(3, title: 'Beach', sortOrder: 0, alternativeId: 11),
        item(4, title: 'Dinner', sortOrder: 2),
      ],
      sets: {5: set(5, sortOrder: 1)},
      branchesBySet: {
        5: [
          branch(10, setId: 5, sortOrder: 0, chosen: true),
          branch(11, setId: 5, sortOrder: 1),
        ],
      },
    );

    // Breakfast -> the choice -> dinner: the decision is one block in between.
    expect(blocks, hasLength(3));
    expect((blocks[0] as ItemBlock).item.title, 'Breakfast');
    expect((blocks[2] as ItemBlock).item.title, 'Dinner');

    final decision = blocks[1] as DecisionBlock;
    expect(decision.set.id, 5);
    expect(decision.chosen.id, 10);
    // Every option carries its own items — including the one not chosen, which
    // the card needs to draw when it is swiped to.
    expect(decision.itemsByBranch[10]!.map((i) => i.title), ['Museum']);
    expect(decision.itemsByBranch[11]!.map((i) => i.title), ['Beach']);
  });

  test('an option with nothing planned yet is present but empty', () {
    final blocks = buildDayBlocks(
      day: day,
      items: [item(2, title: 'Museum', sortOrder: 0, alternativeId: 10)],
      sets: {5: set(5, sortOrder: 0)},
      branchesBySet: {
        5: [
          branch(10, setId: 5, sortOrder: 0, chosen: true),
          branch(11, setId: 5, sortOrder: 1),
        ],
      },
    );

    final decision = blocks.single as DecisionBlock;
    expect(decision.branches, hasLength(2));
    expect(decision.itemsByBranch[11], isEmpty);
  });

  test('another day\'s items and decisions are left out', () {
    final blocks = buildDayBlocks(
      day: day,
      items: [
        item(1, title: 'Today', sortOrder: 0),
        item(2, title: 'Tomorrow', sortOrder: 0, date: otherDay),
        item(
          3,
          title: 'In tomorrow\'s option',
          sortOrder: 0,
          alternativeId: 20,
        ),
      ],
      sets: {
        5: set(5, sortOrder: 1),
        6: set(6, sortOrder: 0, date: otherDay),
      },
      branchesBySet: {
        5: [
          branch(10, setId: 5, sortOrder: 0, chosen: true),
          branch(11, setId: 5, sortOrder: 1),
        ],
        6: [
          branch(20, setId: 6, sortOrder: 0, chosen: true),
          branch(21, setId: 6, sortOrder: 1),
        ],
      },
    );

    expect(blocks, hasLength(2));
    expect((blocks[0] as ItemBlock).item.title, 'Today');
    expect((blocks[1] as DecisionBlock).set.id, 5);
  });

  test('a decision falls back to its first option when none is chosen', () {
    final blocks = buildDayBlocks(
      day: day,
      items: const [],
      sets: {5: set(5, sortOrder: 0)},
      branchesBySet: {
        5: [
          branch(10, setId: 5, sortOrder: 0),
          branch(11, setId: 5, sortOrder: 1),
        ],
      },
    );

    // The DAO keeps exactly one chosen, but a malformed set must still render.
    expect((blocks.single as DecisionBlock).chosen.id, 10);
  });

  test('a set with no options is skipped rather than drawn empty', () {
    final blocks = buildDayBlocks(
      day: day,
      items: [item(1, title: 'Breakfast', sortOrder: 0)],
      sets: {5: set(5, sortOrder: 1)},
      branchesBySet: const {},
    );

    expect(blocks.single, isA<ItemBlock>());
  });

  test('flattening a day keeps the decision in its slot', () {
    // The chosen option's items carry sortOrder 0 and 1 — their order *within
    // the branch*. Sorting the day's items by sortOrder would put them first;
    // the decision's own slot (1) says they belong between the loose items.
    final blocks = buildDayBlocks(
      day: day,
      items: [
        item(1, title: 'Breakfast', sortOrder: 0),
        item(2, title: 'Museum', sortOrder: 0, alternativeId: 10),
        item(3, title: 'Lunch nearby', sortOrder: 1, alternativeId: 10),
        item(4, title: 'Beach', sortOrder: 0, alternativeId: 11),
        item(5, title: 'Dinner', sortOrder: 2),
      ],
      sets: {5: set(5, sortOrder: 1)},
      branchesBySet: {
        5: [
          branch(10, setId: 5, sortOrder: 0, chosen: true),
          branch(11, setId: 5, sortOrder: 1),
        ],
      },
    );

    expect(itemsInDayOrder(blocks).map((i) => i.title), [
      'Breakfast',
      'Museum',
      'Lunch nearby',
      'Dinner',
    ]);
  });

  test('flattening a day skips the options not chosen', () {
    final blocks = buildDayBlocks(
      day: day,
      items: [
        item(1, title: 'Museum', sortOrder: 0, alternativeId: 10),
        item(2, title: 'Beach', sortOrder: 0, alternativeId: 11),
      ],
      sets: {5: set(5, sortOrder: 0)},
      branchesBySet: {
        5: [
          branch(10, setId: 5, sortOrder: 0),
          branch(11, setId: 5, sortOrder: 1, chosen: true),
        ],
      },
    );

    expect(itemsInDayOrder(blocks).map((i) => i.title), ['Beach']);
  });

  test('a whole run is one block, in the slot its first member holds', () {
    final blocks = buildDayBlocks(
      day: day,
      items: [
        item(1, title: 'Breakfast', sortOrder: 0),
        item(2, title: 'Leg 1', sortOrder: 1, groupId: 7),
        item(3, title: 'Leg 2', sortOrder: 2, groupId: 7),
        item(4, title: 'Dinner', sortOrder: 3),
      ],
      sets: const {},
      branchesBySet: const {},
    );

    // Three slots, not four: the run is one thing to the day, so it drags as
    // one and nothing can be dropped into the middle of it.
    expect(blocks, hasLength(3));
    final run = blocks[1] as GroupBlock;
    expect(run.groupId, 7);
    expect(run.items.map((i) => i.title), ['Leg 1', 'Leg 2']);
    expect(run.sortOrder, 1);
    expect((blocks[2] as ItemBlock).item.title, 'Dinner');
  });

  test('a run and a decision share the day\'s ordering space', () {
    final blocks = buildDayBlocks(
      day: day,
      items: [
        item(1, title: 'Leg 1', sortOrder: 0, groupId: 7),
        item(2, title: 'Leg 2', sortOrder: 1, groupId: 7),
        item(3, title: 'Museum', sortOrder: 0, alternativeId: 10),
      ],
      sets: {5: set(5, sortOrder: 2)},
      branchesBySet: {
        5: [branch(10, setId: 5, sortOrder: 0, chosen: true)],
      },
    );

    expect(blocks[0], isA<GroupBlock>());
    expect(blocks[1], isA<DecisionBlock>());
  });

  test('a run split apart is still read as one block', () {
    // Not reachable any more — a run is one slot, so no drag can land between
    // its members — but a database written before that could hold one. Two
    // bands claiming to be one group, each printing the shared ticket, is worse
    // than closing the gap.
    final blocks = buildDayBlocks(
      day: day,
      items: [
        item(1, title: 'Leg 1', sortOrder: 0, groupId: 7),
        item(2, title: 'Museum', sortOrder: 1),
        item(3, title: 'Leg 2', sortOrder: 2, groupId: 7),
      ],
      sets: const {},
      branchesBySet: const {},
    );

    expect(blocks, hasLength(2));
    final run = blocks[0] as GroupBlock;
    expect(run.items.map((i) => i.title), ['Leg 1', 'Leg 2']);
  });

  test('flattening a day reads a run in its slot, in order', () {
    final blocks = buildDayBlocks(
      day: day,
      items: [
        item(1, title: 'Leg 1', sortOrder: 1, groupId: 7),
        item(2, title: 'Leg 2', sortOrder: 2, groupId: 7),
        item(3, title: 'Breakfast', sortOrder: 0),
      ],
      sets: const {},
      branchesBySet: const {},
    );

    expect(itemsInDayOrder(blocks).map((i) => i.title), [
      'Breakfast',
      'Leg 1',
      'Leg 2',
    ]);
  });

  test('an option reads as blocks too, runs included', () {
    final blocks = buildItemBlocks([
      item(1, title: 'Walk', sortOrder: 0, alternativeId: 10),
      item(2, title: 'Leg 1', sortOrder: 1, alternativeId: 10, groupId: 7),
      item(3, title: 'Leg 2', sortOrder: 2, alternativeId: 10, groupId: 7),
    ]);

    expect(blocks, hasLength(2));
    expect((blocks[1] as GroupBlock).items, hasLength(2));
  });

  group('continuationsOn', () {
    final third = DateTime(2026, 7, 7);

    test('a night train reaches the morning after, and arrives there', () {
      final train = item(1, title: 'NJ 40', sortOrder: 0, endDayOffset: 1);
      final next = continuationsOn(
        day: otherDay,
        items: [train],
        sets: const {},
        branchesBySet: const {},
      );
      expect(next, hasLength(1));
      expect(next.single.item.id, 1);
      expect(next.single.daysAfter, 1);
      expect(next.single.arrives, isTrue);

      // Not on the day it leaves, which draws it as an entry, nor after.
      for (final d in [day, third]) {
        expect(
          continuationsOn(
            day: d,
            items: [train],
            sets: const {},
            branchesBySet: const {},
          ),
          isEmpty,
        );
      }
    });

    test('a two-night journey runs through the middle day', () {
      final train = item(1, title: 'Moscow', sortOrder: 0, endDayOffset: 2);
      final middle = continuationsOn(
        day: otherDay,
        items: [train],
        sets: const {},
        branchesBySet: const {},
      ).single;
      expect(middle.arrives, isFalse);
      final last = continuationsOn(
        day: third,
        items: [train],
        sets: const {},
        branchesBySet: const {},
      ).single;
      expect(last.arrives, isTrue);
    });

    test('only the chosen option travels into the next day', () {
      final sets = {5: set(5, sortOrder: 0)};
      final branches = {
        5: [
          branch(10, setId: 5, sortOrder: 0, chosen: true),
          branch(11, setId: 5, sortOrder: 1),
        ],
      };
      final continuations = continuationsOn(
        day: otherDay,
        items: [
          item(
            1,
            title: 'Night train',
            sortOrder: 0,
            alternativeId: 10,
            endDayOffset: 1,
          ),
          item(
            2,
            title: 'Night bus',
            sortOrder: 0,
            alternativeId: 11,
            endDayOffset: 1,
          ),
        ],
        sets: sets,
        branchesBySet: branches,
      );
      expect(continuations.map((c) => c.item.id), [1]);
    });

    test('an option entry starts on its decision\'s day', () {
      final continuations = continuationsOn(
        day: otherDay,
        items: [
          // Carrying some other date, as an entry moved by an older app might.
          item(
            1,
            title: 'Ferry',
            sortOrder: 0,
            alternativeId: 10,
            endDayOffset: 1,
            date: DateTime(2026, 1, 1),
          ),
        ],
        sets: {5: set(5, sortOrder: 0)},
        branchesBySet: {
          5: [branch(10, setId: 5, sortOrder: 0, chosen: true)],
        },
      );
      expect(continuations.single.item.id, 1);
    });

    test('what left earliest comes first', () {
      final continuations = continuationsOn(
        day: third,
        items: [
          item(1, title: 'Late', sortOrder: 0, date: otherDay, endDayOffset: 1),
          item(2, title: 'Long', sortOrder: 0, endDayOffset: 2),
        ],
        sets: const {},
        branchesBySet: const {},
      );
      expect(continuations.map((c) => c.item.id), [2, 1]);
    });
  });

  group('a decision inside a run', () {
    // A ski day: Lift (0), the choice of descent (1), Lift 2 (2), with the
    // red run chosen over the black one.
    List<ItineraryItem> skiDay() => [
      item(1, title: 'Lift', sortOrder: 0, groupId: 7),
      item(2, title: 'Lift 2', sortOrder: 2, groupId: 7),
      item(3, title: 'Red', sortOrder: 0, alternativeId: 10),
      item(4, title: 'Black', sortOrder: 0, alternativeId: 11),
      item(5, title: 'Dinner', sortOrder: 3),
    ];
    final branches = {
      5: [
        branch(10, setId: 5, sortOrder: 0, chosen: true),
        branch(11, setId: 5, sortOrder: 1),
      ],
    };

    test('is a member of the run, in its slot', () {
      final blocks = buildDayBlocks(
        day: day,
        items: skiDay(),
        sets: {5: set(5, sortOrder: 1, groupId: 7)},
        branchesBySet: branches,
      );

      expect(blocks, hasLength(2));
      final run = blocks[0] as GroupBlock;
      expect(run.items.map((i) => i.title), ['Lift', 'Lift 2']);
      expect(run.members.map((m) => m.runtimeType), [
        ItemBlock,
        DecisionBlock,
        ItemBlock,
      ]);
      expect((run.members[1] as DecisionBlock).set.id, 5);
    });

    test('reads as its chosen option where the run is flattened', () {
      final blocks = buildDayBlocks(
        day: day,
        items: skiDay(),
        sets: {5: set(5, sortOrder: 1, groupId: 7)},
        branchesBySet: branches,
      );

      expect((blocks[0] as GroupBlock).liveItems.map((i) => i.title), [
        'Lift',
        'Red',
        'Lift 2',
      ]);
      expect(itemsInDayOrder(blocks).map((i) => i.title), [
        'Lift',
        'Red',
        'Lift 2',
        'Dinner',
      ]);
    });

    test('may open the run', () {
      final blocks = buildDayBlocks(
        day: day,
        items: skiDay(),
        sets: {5: set(5, sortOrder: -1, groupId: 7)},
        branchesBySet: branches,
      );

      final run = blocks[0] as GroupBlock;
      expect(run.members.first, isA<DecisionBlock>());
      expect(run.sortOrder, -1);
    });

    test('stands on the day when its run has no member there', () {
      final blocks = buildDayBlocks(
        day: day,
        items: skiDay(),
        sets: {5: set(5, sortOrder: 1, groupId: 99)},
        branchesBySet: branches,
      );

      expect(blocks.whereType<DecisionBlock>().single.set.id, 5);
      expect((blocks.first as GroupBlock).decisions, isEmpty);
    });

    test('is read as its chosen option along the run', () {
      expect(
        runInDayOrder(
          groupId: 7,
          items: skiDay(),
          sets: {5: set(5, sortOrder: 1, groupId: 7)},
          branchesBySet: branches,
        ).map((i) => i.title),
        ['Lift', 'Red', 'Lift 2'],
      );
    });

    test('has the run\'s entries around it, for a route to fill the gap', () {
      final blocks = buildDayBlocks(
        day: day,
        items: skiDay(),
        sets: {5: set(5, sortOrder: 1, groupId: 7)},
        branchesBySet: branches,
      );
      final run = blocks[0] as GroupBlock;

      final around = aroundInRun(run, run.members[1] as DecisionBlock);
      expect(around.before.map((i) => i.title), ['Lift']);
      expect(around.after.map((i) => i.title), ['Lift 2']);
    });
  });
}
