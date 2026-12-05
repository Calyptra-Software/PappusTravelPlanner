import 'package:flutter_test/flutter_test.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/features/itinerary/day_blocks.dart';
import 'package:travelplanner/features/itinerary/presentation/run_stretch_sheet.dart';

/// Covers picking a stretch of a run for a decision inside it: two taps name
/// its ends, and what `AlternativeDao.createSetInRun` would refuse is said
/// before the button is pressed.
void main() {
  final day = DateTime(2026, 2, 10);

  ItemBlock entry(int id, {DateTime? date}) => ItemBlock(
    ItineraryItem(
      id: id,
      tripId: 1,
      date: date ?? day,
      sortOrder: id,
      kind: ItemKind.transport,
      endDayOffset: 0,
      chordDisplay: TrackDisplay.auto,
      title: 'Leg $id',
    ),
  );

  DecisionBlock decision(int sortOrder) => DecisionBlock(
    set: AlternativeSet(
      id: 9,
      tripId: 1,
      date: day,
      sortOrder: sortOrder,
      groupId: 7,
    ),
    branches: const [Alternative(id: 1, setId: 9, sortOrder: 0, chosen: true)],
    itemsByBranch: const {1: []},
  );

  group('tapStretch', () {
    test('two taps name the two ends', () {
      var range = tapStretch(null, 1);
      expect(range, (start: 1, end: 1));
      range = tapStretch(range, 4);
      expect(range, (start: 1, end: 4));
      expect(tapStretch(range, 0), (start: 0, end: 4));
    });

    test('a tap inside shrinks the range, and on its only entry clears it', () {
      const range = (start: 1, end: 4);
      expect(tapStretch(range, 1), (start: 2, end: 4));
      expect(tapStretch(range, 4), (start: 1, end: 3));
      expect(tapStretch(range, 2), (start: 1, end: 2));
      expect(tapStretch((start: 2, end: 2), 2), isNull);
    });
  });

  group('stretchProblem', () {
    final members = <DayBlock>[entry(0), entry(1), decision(2), entry(3)];

    test('none for an unbroken stretch that leaves an entry outside', () {
      expect(stretchProblem(members, 0, 1), isNull);
      expect(stretchProblem(members, 3, 3), isNull);
    });

    test('a stretch cannot cross a choice', () {
      expect(stretchProblem(members, 1, 3), StretchProblem.acrossChoice);
    });

    test('a stretch cannot be every entry of the run', () {
      expect(
        stretchProblem([entry(0), entry(1)], 0, 1),
        StretchProblem.wholeGroup,
      );
    });

    test('a stretch lies on one day', () {
      final overnight = [
        entry(0),
        entry(1),
        entry(2, date: DateTime(2026, 2, 11)),
      ];
      expect(stretchProblem(overnight, 1, 2), StretchProblem.acrossDays);
    });
  });
}
