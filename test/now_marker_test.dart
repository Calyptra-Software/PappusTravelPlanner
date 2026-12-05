import 'package:flutter_test/flutter_test.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/features/itinerary/day_blocks.dart';
import 'package:travelplanner/features/itinerary/entry_times.dart';
import 'package:travelplanner/features/itinerary/now_marker.dart';

/// Covers [nowMarker]: where the current time falls in a day that reads as an
/// ordered list of blocks rather than a time-scaled axis.
void main() {
  final day = DateTime(2026, 7, 5);

  ItineraryItem item(
    int id, {
    int? start,
    int? end,
    int? actualStart,
    int? actualEnd,
    int sortOrder = 0,
    int? alternativeId,
    int endDayOffset = 0,
  }) => ItineraryItem(
    id: id,
    tripId: 1,
    date: day,
    sortOrder: sortOrder,
    kind: ItemKind.place,
    endDayOffset: endDayOffset,
    chordDisplay: TrackDisplay.auto,
    title: 'Item $id',
    startMinutes: start,
    endMinutes: end,
    actualStartMinutes: actualStart,
    actualEndMinutes: actualEnd,
    alternativeId: alternativeId,
  );

  /// A decision whose two options both hold [chosenItems] / [otherItems].
  DecisionBlock decision({
    required List<ItineraryItem> chosenItems,
    required List<ItineraryItem> otherItems,
    int sortOrder = 0,
  }) {
    const chosenBranch = Alternative(
      id: 1,
      setId: 1,
      sortOrder: 0,
      chosen: true,
    );
    const otherBranch = Alternative(
      id: 2,
      setId: 1,
      sortOrder: 1,
      chosen: false,
    );
    return DecisionBlock(
      set: AlternativeSet(id: 1, tripId: 1, date: day, sortOrder: sortOrder),
      branches: const [chosenBranch, otherBranch],
      itemsByBranch: {1: chosenItems, 2: otherItems},
    );
  }

  const noon = 12 * 60;

  test('the entry under way is the mark; no line is drawn', () {
    final blocks = [
      ItemBlock(item(1, start: 9 * 60, end: 10 * 60)),
      ItemBlock(item(2, start: 11 * 60, end: 13 * 60)),
      ItemBlock(item(3, start: 15 * 60)),
    ];

    expect(nowMarker(blocks, noon), const NowMarker(index: 1, happening: true));
  });

  test('between two entries, the line goes above the next one', () {
    final blocks = [
      ItemBlock(item(1, start: 9 * 60, end: 10 * 60)),
      ItemBlock(item(2, start: 15 * 60, end: 16 * 60)),
    ];

    expect(
      nowMarker(blocks, noon),
      const NowMarker(index: 1, happening: false),
    );
  });

  test('before the day starts, the line goes at the top', () {
    final blocks = [ItemBlock(item(1, start: 15 * 60, end: 16 * 60))];

    expect(
      nowMarker(blocks, noon),
      const NowMarker(index: 0, happening: false),
    );
  });

  test('with the day behind us, the line goes below the last entry', () {
    final blocks = [
      ItemBlock(item(1, start: 9 * 60, end: 10 * 60)),
      ItemBlock(item(2, start: 10 * 60, end: 11 * 60)),
    ];

    expect(
      nowMarker(blocks, noon),
      const NowMarker(index: 2, happening: false),
    );
  });

  test('an entry with only a start time is passed, not inhabited', () {
    final blocks = [ItemBlock(item(1, start: 11 * 60))];

    expect(
      nowMarker(blocks, noon),
      const NowMarker(index: 1, happening: false),
    );
  });

  test('a day with no times at all carries no mark', () {
    final blocks = [ItemBlock(item(1)), ItemBlock(item(2))];

    expect(nowMarker(blocks, noon), isNull);
  });

  test('an entry that ran late is still under way past its planned end', () {
    // Planned 09:00–11:00, but it started an hour late and is not over yet.
    final blocks = [
      ItemBlock(item(1, start: 9 * 60, end: 11 * 60, actualStart: 10 * 60)),
      ItemBlock(item(2, start: 15 * 60, end: 16 * 60)),
    ];

    // On the plan alone, noon would be past the first entry. What happened wins.
    expect(
      nowMarker(blocks, 10 * 60 + 30),
      const NowMarker(index: 0, happening: true),
    );
  });

  test('an entry that ended early is behind us before it was due to end', () {
    final blocks = [
      ItemBlock(item(1, start: 9 * 60, end: 13 * 60, actualEnd: 11 * 60)),
    ];

    expect(
      nowMarker(blocks, noon),
      const NowMarker(index: 1, happening: false),
    );
  });

  test(
    'an untimed entry stays ahead of the line — we cannot know it is done',
    () {
      final blocks = [
        ItemBlock(item(1, start: 9 * 60, end: 10 * 60)),
        ItemBlock(item(2)),
        ItemBlock(item(3, start: 15 * 60, end: 16 * 60)),
      ];

      expect(
        nowMarker(blocks, noon),
        const NowMarker(index: 1, happening: false),
      );
    },
  );

  test('an untimed entry is behind the line once something after it is', () {
    final blocks = [
      ItemBlock(item(1)),
      ItemBlock(item(2, start: 9 * 60, end: 10 * 60)),
    ];

    expect(
      nowMarker(blocks, noon),
      const NowMarker(index: 2, happening: false),
    );
  });

  test('a decision is under way by its chosen option, never by another', () {
    final blocks = [
      decision(
        chosenItems: [item(1, start: 11 * 60, end: 13 * 60, alternativeId: 1)],
        otherItems: [item(2, start: 15 * 60, end: 16 * 60, alternativeId: 2)],
      ),
    ];

    expect(nowMarker(blocks, noon), const NowMarker(index: 0, happening: true));
  });

  test(
    "a decision the trip is not following can't pull the mark onto itself",
    () {
      final blocks = [
        decision(
          // The chosen option is over by 10:00; the option not taken would still
          // be running at noon — but it is not what the trip is doing.
          chosenItems: [item(1, start: 9 * 60, end: 10 * 60, alternativeId: 1)],
          otherItems: [item(2, start: 9 * 60, end: 18 * 60, alternativeId: 2)],
        ),
      ];

      expect(
        nowMarker(blocks, noon),
        const NowMarker(index: 1, happening: false),
      );
    },
  );

  test('a decision spans its chosen option from first start to last end', () {
    final blocks = [
      decision(
        chosenItems: [
          item(1, start: 9 * 60, end: 10 * 60, alternativeId: 1),
          // Nothing is under way at noon *within* the option, but the decision
          // as a block still is: it is the slot the day is currently in.
          item(2, start: 14 * 60, end: 15 * 60, sortOrder: 1, alternativeId: 1),
        ],
        otherItems: [],
      ),
    ];

    expect(nowMarker(blocks, noon), const NowMarker(index: 0, happening: true));
  });

  test('inside an option, the entry under way is marked', () {
    final items = [
      item(1, start: 9 * 60, end: 10 * 60, alternativeId: 1),
      item(2, start: 11 * 60, end: 13 * 60, sortOrder: 1, alternativeId: 1),
    ];

    expect(
      nowMarkerForItems(items, noon),
      const NowMarker(index: 1, happening: true),
    );
  });

  test('a run is under way from its first departure to its last arrival', () {
    final run = GroupBlock(
      groupId: 7,
      items: [
        item(1, start: 540, end: 600, sortOrder: 0),
        // The change in between is part of the journey, and so is the wait: the
        // run spans it whole.
        item(2, start: 640, end: 700, sortOrder: 1),
      ],
    );
    final blocks = [ItemBlock(item(3, start: 480, end: 500)), run];

    // In the gap between the two legs: the journey is still what is happening.
    expect(nowMarker(blocks, 620), const NowMarker(index: 1, happening: true));
    // Before it departs, the line sits above the run rather than inside it.
    expect(nowMarker(blocks, 510), const NowMarker(index: 1, happening: false));
    // Landed: the whole day is behind us.
    expect(nowMarker(blocks, 800), const NowMarker(index: 2, happening: false));
  });

  test(
    'a decision inside a run counts toward the run as its chosen option',
    () {
      // Lift 9:00-9:20, then the choice of descent, chosen 10:00-11:00, and the
      // run ends there. Without the option the run would end at 9:20.
      final run = GroupBlock(
        groupId: 7,
        items: [item(1, start: 540, end: 560, sortOrder: 0)],
        decisions: [
          decision(
            chosenItems: [item(2, start: 600, end: 660)],
            otherItems: [item(3, start: 900, end: 960)],
            sortOrder: 1,
          ),
        ],
      );

      expect(nowMarker([run], 630), const NowMarker(index: 0, happening: true));
      // Inside the band: the descent is the member under way.
      expect(
        nowMarker(run.members, 630),
        const NowMarker(index: 1, happening: true),
      );
      // The option not chosen is never what is happening.
      expect(
        nowMarker([run], 930),
        const NowMarker(index: 1, happening: false),
      );
    },
  );

  group('an overnight entry', () {
    // A night train: 21:38 today to 02:25 tomorrow. Its end is minutes into the
    // *next* day, so read naively it sits before its own start.
    ItineraryItem nightTrain() => item(
      1,
      actualStart: 21 * 60 + 38,
      actualEnd: 2 * 60 + 25,
      endDayOffset: 1,
    );

    test('is under way while it runs, not finished at its departure', () {
      expect(
        nowMarkerForItems([nightTrain()], 21 * 60 + 46),
        const NowMarker(index: 0, happening: true),
      );
    });

    test(
      'is still under way after midnight, in the departure day\'s minutes',
      () {
        expect(
          nowMarkerForItems([nightTrain()], 25 * 60),
          const NowMarker(index: 0, happening: true),
        );
      },
    );

    test('is behind us once it has arrived', () {
      expect(
        nowMarkerForItems([nightTrain()], 26 * 60 + 30),
        const NowMarker(index: 1, happening: false),
      );
    });

    test('is not yet under way before it departs', () {
      expect(
        nowMarkerForItems([nightTrain()], 20 * 60),
        const NowMarker(index: 0, happening: false),
      );
    });

    test('carries the whole run with it when it is grouped', () {
      // The hull of a group must reach past midnight too, or a journey whose
      // last leg is the night train reads as over the moment it departs.
      final block = GroupBlock(
        groupId: 1,
        items: [
          item(2, start: 20 * 60 + 32, end: 20 * 60 + 48),
          nightTrain(),
        ],
      );
      expect(blockSpan(block), (start: 20 * 60 + 32, end: 26 * 60 + 25));
      expect(
        nowMarker([block], 21 * 60 + 46),
        const NowMarker(index: 0, happening: true),
      );
    });

    test('an end before its start on the same day is still just a moment', () {
      // Bad data, not a journey running backwards.
      expect(itemSpan(item(3, start: 600, end: 300)), (start: 600, end: 600));
    });
  });

  group('an entry seen from a day it runs into', () {
    // A night train through two nights: 22:14 today to 07:12 two mornings on.
    ItineraryItem longTrain() =>
        item(1, start: 22 * 60 + 14, end: 7 * 60 + 12, endDayOffset: 2);

    test('is under way all through the middle day', () {
      expect(itemSpan(longTrain()), (
        start: 22 * 60 + 14,
        end: 2 * kMinutesPerDay + 7 * 60 + 12,
      ));
      expect(
        continuationHappening(longTrain(), daysAfter: 1, nowMinutes: 12 * 60),
        isTrue,
      );
    });

    test('is under way on the last morning until it arrives', () {
      expect(
        continuationHappening(longTrain(), daysAfter: 2, nowMinutes: 7 * 60),
        isTrue,
      );
      expect(
        continuationHappening(
          longTrain(),
          daysAfter: 2,
          nowMinutes: 7 * 60 + 12,
        ),
        isFalse,
      );
    });

    test('an arrival running late keeps it under way past the timetable', () {
      final late = item(
        1,
        start: 22 * 60 + 14,
        end: 7 * 60 + 12,
        actualEnd: 7 * 60 + 40,
        endDayOffset: 1,
      );
      expect(
        continuationHappening(late, daysAfter: 1, nowMinutes: 7 * 60 + 30),
        isTrue,
      );
    });

    test('a moment reaches into no later day', () {
      expect(
        continuationHappening(
          item(1, start: 600, endDayOffset: 1),
          daysAfter: 1,
          nowMinutes: 300,
        ),
        isFalse,
      );
    });
  });

  test('a departure just past midnight is under way from when it left', () {
    // Planned 23:55, left at 00:10: under way from 00:10 the next day, read on
    // the departure day's line as 24:10 — not from 00:10 that same morning.
    final span = itemSpan(
      item(1, start: 1435, end: 360, actualStart: 10, endDayOffset: 1),
    );
    expect(span, (start: 1450, end: kMinutesPerDay + 360));
  });
}
