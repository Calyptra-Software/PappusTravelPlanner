import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/features/home_widget/widget_payload.dart';
import 'package:travelplanner/features/itinerary/day_blocks.dart';
import 'package:travelplanner/l10n/app_localizations_en.dart';

import 'support/dst.dart';

void main() {
  final l10n = AppLocalizationsEn();
  final now = DateTime(2026, 7, 5, 10);

  setUpAll(() async => initializeDateFormatting());

  Trip trip({
    required int id,
    required String title,
    DateTime? start,
    DateTime? end,
    String destination = '',
    TripKind kind = TripKind.trip,
  }) {
    return Trip(
      id: id,
      title: title,
      destination: destination,
      startDate: start,
      endDate: end,
      notes: null,
      kind: kind,
      colorValue: 0xFF00695C,
      coverHidden: false,
      photosCollapsed: false,
      createdAt: DateTime(2026, 1, 1),
    );
  }

  ItineraryItem placeItem(
    int id, {
    int? minutes,
    int? endMinutes,
    int? actualMinutes,
    int? actualEndMinutes,
    String location = 'Place',
    String? notes,
    int endDayOffset = 0,
  }) {
    return ItineraryItem(
      id: id,
      tripId: 1,
      date: DateTime(2026, 7, 5),
      sortOrder: id,
      kind: ItemKind.place,
      endDayOffset: endDayOffset,
      chordDisplay: TrackDisplay.auto,
      title: null,
      startMinutes: minutes,
      endMinutes: endMinutes,
      actualStartMinutes: actualMinutes,
      actualEndMinutes: actualEndMinutes,
      notes: notes,
      location: location,
      mode: null,
      fromLocation: null,
      toLocation: null,
    );
  }

  group('isTripOngoing', () {
    final t = trip(
      id: 1,
      title: 'T',
      start: DateTime(2026, 7, 9),
      end: DateTime(2026, 7, 11),
    );

    test('is true on the last day even with a time-of-day', () {
      // Raw DateTime.now() carries a time; the end day must still count as ongoing.
      expect(isTripOngoing(t, DateTime(2026, 7, 11, 0, 41)), isTrue);
      expect(isTripOngoing(t, DateTime(2026, 7, 11, 23, 59)), isTrue);
    });

    test('is true on the first day and false the day after the end', () {
      expect(isTripOngoing(t, DateTime(2026, 7, 9, 8)), isTrue);
      expect(isTripOngoing(t, DateTime(2026, 7, 12, 0, 1)), isFalse);
    });
  });

  // The clocks go forward on 29 March 2026, a day of 23 hours.
  group('the countdown across a change of clocks', () {
    String countdown(DateTime now, {required DateTime start, DateTime? end}) =>
        buildWidgetPayload(
          [trip(id: 1, title: 'T', start: start, end: end)],
          const [],
          now,
          l10n,
          'en',
        ).countdown;

    test('to the start', () {
      expect(
        countdown(DateTime(2026, 3, 27, 10), start: DateTime(2026, 3, 30)),
        'in 3 days',
      );
      expect(
        countdown(DateTime(2026, 3, 29, 10), start: DateTime(2026, 3, 30)),
        'Starts tomorrow',
      );
    });

    test('during the trip', () {
      expect(
        countdown(
          DateTime(2026, 3, 30, 10),
          start: DateTime(2026, 3, 28),
          end: DateTime(2026, 3, 31),
        ),
        'Day 3 of 4',
      );
    });

    test('since the end', () {
      expect(
        countdown(DateTime(2026, 3, 30, 10), start: DateTime(2026, 3, 29)),
        'Ended yesterday',
      );
      expect(
        countdown(DateTime(2026, 4, 1, 10), start: DateTime(2026, 3, 28)),
        'Ended 4 days ago',
      );
    });
  }, skip: skipWithoutEuropeanDst);

  group('pickFeaturedTrip', () {
    test('prefers an ongoing trip over a sooner-starting upcoming one', () {
      final ongoing = trip(
        id: 1,
        title: 'Ongoing',
        start: DateTime(2026, 7, 4),
        end: DateTime(2026, 7, 8),
      );
      final upcoming = trip(
        id: 2,
        title: 'Upcoming',
        start: DateTime(2026, 7, 6),
      );

      expect(pickFeaturedTrip([upcoming, ongoing], now)!.title, 'Ongoing');
    });

    test('picks the nearest upcoming when none are ongoing', () {
      final soon = trip(id: 1, title: 'Soon', start: DateTime(2026, 7, 7));
      final later = trip(id: 2, title: 'Later', start: DateTime(2026, 7, 20));

      expect(pickFeaturedTrip([later, soon], now)!.title, 'Soon');
    });

    test('returns null when there are no trips', () {
      expect(pickFeaturedTrip(const [], now), isNull);
    });

    test('a one-day trip is featured like any other', () {
      // A walk is not a lesser kind of trip; its dates simply happen to be the
      // same day, and every clause here already reads that correctly.
      final walk = trip(
        id: 1,
        title: 'River walk',
        start: DateTime(2026, 7, 5),
        end: DateTime(2026, 7, 5),
      );
      expect(pickFeaturedTrip([walk], now)!.title, 'River walk');
    });

    test('a routine is never featured, even as the last resort', () {
      // It has no dates, so it can only reach the "any trip" fallback — where
      // it would put a template on the home screen under a date it hasn't, on
      // an anchor day the widget's "today" would find nothing on.
      final routine = trip(id: 1, title: 'To work', kind: TripKind.routine);
      expect(pickFeaturedTrip([routine], now), isNull);
    });

    test('a routine never displaces a real trip', () {
      final routine = trip(id: 1, title: 'To work', kind: TripKind.routine);
      final undated = trip(id: 2, title: 'Someday');
      expect(pickFeaturedTrip([routine, undated], now)!.title, 'Someday');
    });
  });

  group('buildWidgetPayload', () {
    test('empty state when there are no trips', () {
      final p = buildWidgetPayload(const [], const [], now, l10n, 'en');
      expect(p.hasTrip, isFalse);
      expect(p.emptyTitle, isNotEmpty);
    });

    test('upcoming trip shows an "in N days" countdown', () {
      final t = trip(id: 1, title: 'Italy', start: DateTime(2026, 7, 10));
      final p = buildWidgetPayload([t], const [], now, l10n, 'en');
      expect(p.hasTrip, isTrue);
      expect(p.isOngoing, isFalse);
      expect(p.countdown, 'in 5 days');
      expect(p.rows, isEmpty);
    });

    test('trip starting tomorrow shows the tomorrow label', () {
      final t = trip(id: 1, title: 'Italy', start: DateTime(2026, 7, 6));
      final p = buildWidgetPayload([t], const [], now, l10n, 'en');
      expect(p.countdown, 'Starts tomorrow');
    });

    test('finished trip says it is over instead of showing no countdown', () {
      final t = trip(
        id: 1,
        title: 'Italy',
        start: DateTime(2026, 6, 20),
        end: DateTime(2026, 6, 30),
      );
      final p = buildWidgetPayload([t], const [], now, l10n, 'en');
      expect(p.isOngoing, isFalse);
      expect(p.countdown, 'Ended 5 days ago');
    });

    test('trip that ended yesterday shows the yesterday label', () {
      final t = trip(
        id: 1,
        title: 'Italy',
        start: DateTime(2026, 7, 1),
        end: DateTime(2026, 7, 4),
      );
      final p = buildWidgetPayload([t], const [], now, l10n, 'en');
      expect(p.countdown, 'Ended yesterday');
    });

    test('single-day trip in the past counts from its start date', () {
      final t = trip(id: 1, title: 'Day out', start: DateTime(2026, 7, 3));
      final p = buildWidgetPayload([t], const [], now, l10n, 'en');
      expect(p.countdown, 'Ended 2 days ago');
    });

    test('ongoing trip shows "Day X of Y" and all today items (uncapped)', () {
      final t = trip(
        id: 1,
        title: 'Italy',
        start: DateTime(2026, 7, 4),
        end: DateTime(2026, 7, 9),
      );
      final items = [
        placeItem(1, minutes: 9 * 60, location: 'Colosseum'),
        placeItem(2, minutes: 12 * 60, location: 'Lunch'),
        placeItem(3, minutes: 15 * 60, location: 'Museum'),
        placeItem(4, minutes: 18 * 60, location: 'Dinner'),
      ];
      final p = buildWidgetPayload([t], items, now, l10n, 'en');

      expect(p.isOngoing, isTrue);
      expect(p.countdown, 'Day 2 of 6');
      // The native widget decides how many rows fit; the payload carries all.
      expect(p.rows.length, 4);
      expect(p.rows.first.time, '09:00');
      expect(p.rows.first.text, 'Colosseum');
      expect(p.rows.last.text, 'Dinner');
    });

    test('a row carries a note without its Markdown', () {
      final p = buildWidgetPayload(
        [
          trip(
            id: 1,
            title: 'Italy',
            start: DateTime(2026, 7, 4),
            end: DateTime(2026, 7, 9),
          ),
        ],
        [placeItem(1, notes: '**Bring**\n- water')],
        now,
        l10n,
        'en',
      );
      expect(p.rows.single.note, 'Bring\n• water');
    });

    test('surfaces item notes (trimmed) on the row', () {
      final t = trip(
        id: 1,
        title: 'Italy',
        start: DateTime(2026, 7, 4),
        end: DateTime(2026, 7, 9),
      );
      final items = [
        placeItem(
          1,
          minutes: 9 * 60,
          location: 'Colosseum',
          notes: '  Bring water  ',
        ),
        placeItem(2, minutes: 12 * 60, location: 'Lunch'),
      ];
      final p = buildWidgetPayload([t], items, now, l10n, 'en');

      expect(p.rows[0].note, 'Bring water');
      expect(p.rows[1].note, '');
    });

    test('shows a start–end time range when the item has an end time', () {
      final t = trip(
        id: 1,
        title: 'Italy',
        start: DateTime(2026, 7, 4),
        end: DateTime(2026, 7, 9),
      );
      final items = [
        placeItem(1, minutes: 9 * 60 + 2, endMinutes: 9 * 60 + 39),
        placeItem(2, minutes: 12 * 60),
      ];
      final p = buildWidgetPayload([t], items, now, l10n, 'en');

      expect(p.rows[0].time, '09:02 – 09:39');
      expect(p.rows[1].time, '12:00');
    });

    test('a recorded actual time colours its miss onto the planned one', () {
      final t = trip(
        id: 1,
        title: 'Italy',
        start: DateTime(2026, 7, 4),
        end: DateTime(2026, 7, 9),
      );
      final items = [
        placeItem(
          1,
          minutes: 9 * 60,
          endMinutes: 10 * 60 + 30,
          actualMinutes: 9 * 60 + 15,
          actualEndMinutes: 10 * 60 + 25,
        ),
      ];
      final p = buildWidgetPayload([t], items, now, l10n, 'en');

      // The native row parses the markup back into spans: red late, green early.
      expect(
        p.rows.single.time,
        '09:00 <font color="#FF8A80">(+15)</font> – '
        '10:30 <font color="#A5D6A7">(−5)</font>',
      );
    });

    test('an end on a later day carries the day, before any delay', () {
      final t = trip(
        id: 1,
        title: 'Vienna',
        start: DateTime(2026, 7, 4),
        end: DateTime(2026, 7, 9),
      );
      final items = [
        placeItem(
          1,
          minutes: 22 * 60 + 14,
          endMinutes: 7 * 60 + 12,
          actualEndMinutes: 7 * 60 + 27,
          endDayOffset: 1,
        ),
      ];
      final p = buildWidgetPayload([t], items, now, l10n, 'en');

      expect(
        p.rows.single.time,
        '22:14 – 07:12 +1 <font color="#FF8A80">(+15)</font>',
      );
    });
  });

  group('an entry running into today from an earlier day', () {
    final italy = trip(
      id: 1,
      title: 'Italy',
      start: DateTime(2026, 7, 4),
      end: DateTime(2026, 7, 9),
    );

    // Left yesterday at 22:14, due this morning at 07:12.
    ItineraryItem nightTrain({int? actualEnd, int endDayOffset = 1}) =>
        placeItem(
          7,
          minutes: 22 * 60 + 14,
          endMinutes: 7 * 60 + 12,
          actualEndMinutes: actualEnd,
          endDayOffset: endDayOffset,
          location: 'Night train',
        );

    test('comes first, and says when it arrives', () {
      final p = buildWidgetPayload(
        [italy],
        [placeItem(1, minutes: 9 * 60, location: 'Breakfast')],
        now,
        l10n,
        'en',
        continuations: [Continuation(item: nightTrain(), daysAfter: 1)],
      );

      expect(p.rows.map((r) => r.text), ['Night train', 'Breakfast']);
      expect(p.rows.first.time, '↳ 07:12');
      expect(p.rows.first.note, '');
      // Tapping it opens the entry itself.
      expect(p.rows.first.id, 7);
    });

    test('carries its delay the way any other row does', () {
      final p = buildWidgetPayload(
        [italy],
        const [],
        now,
        l10n,
        'en',
        continuations: [
          Continuation(item: nightTrain(actualEnd: 7 * 60 + 27), daysAfter: 1),
        ],
      );

      expect(p.rows.single.time, '↳ 07:12 <font color="#FF8A80">(+15)</font>');
    });

    test('a day it runs through says so in words', () {
      final p = buildWidgetPayload(
        [italy],
        const [],
        now,
        l10n,
        'en',
        continuations: [
          Continuation(item: nightTrain(endDayOffset: 2), daysAfter: 1),
        ],
      );

      expect(p.rows.single.time, '↳');
      expect(p.rows.single.note, 'Continues all day');
    });

    test('is not shown for a trip that is not under way', () {
      final later = trip(
        id: 2,
        title: 'Later',
        start: DateTime(2026, 8, 1),
        end: DateTime(2026, 8, 3),
      );
      final p = buildWidgetPayload(
        [later],
        const [],
        now,
        l10n,
        'en',
        continuations: [Continuation(item: nightTrain(), daysAfter: 1)],
      );
      expect(p.rows, isEmpty);
    });
  });
}
