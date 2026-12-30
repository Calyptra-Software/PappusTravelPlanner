import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:travelplanner/core/format/money_format.dart';
import 'package:travelplanner/data/database/daos/trip_merge_dao.dart';
import 'package:travelplanner/features/sharing/merge/trip_changes.dart';
import 'package:travelplanner/features/sharing/merge/trip_entries.dart';
import 'package:travelplanner/features/sharing/merge/trip_merge.dart';
import 'package:travelplanner/features/sharing/merge/trip_refusals.dart';
import 'package:travelplanner/features/sharing/presentation/merge_labels.dart';
import 'package:travelplanner/l10n/app_localizations.dart';

/// The words a merge is described in.
void main() {
  setUpAll(() => initializeDateFormatting('en'));

  final l10n = lookupAppLocalizations(const Locale('en'));
  const entries = {
    kTripEntryId: MergeEntry('trip', {'title': 'Roma'}),
    'titled': MergeEntry('item', {
      'title': ' Colosseum ',
      'location': {'name': 'Piazza'},
    }),
    'located': MergeEntry('item', {
      'title': '',
      'location': {'name': 'Piazza'},
    }),
    'leg': MergeEntry('item', {
      'route': {
        'from': {'name': 'Rome'},
        'to': {'name': null},
      },
    }),
    'bare': MergeEntry('item', {}),
    'group': MergeEntry('group', {'label': null}),
    'evening': MergeEntry('group', {'label': 'Evening'}),
    'decision': MergeEntry('decision', {'label': null}),
    'second': MergeEntry('option', {'decision': 'decision', 'order': 1}),
    'first': MergeEntry('option', {'decision': 'decision', 'order': 0}),
    'also second': MergeEntry('option', {'decision': 'decision', 'order': 1}),
    'elsewhere': MergeEntry('option', {'decision': 'other', 'order': 0}),
    'cost': MergeEntry('cost', {
      'reason': 'Train',
      'amount': {'minor': 1250, 'currency': 'XYZ'},
    }),
    'participant': MergeEntry('participant', {'name': 'Carol'}),
    'checklist': MergeEntry('checklist', {'title': 'Packing'}),
    'checklistItem': MergeEntry('checklistItem', {'label': 'Passport'}),
    'photo': MergeEntry('attachment', {'name': 'view.jpg'}),
    'track': MergeEntry('track', {'name': null}),
  };
  MergeLabels labels({bool isRoutine = false}) => MergeLabels(
    l10n,
    'en',
    TripMergeOffer(
      tripId: 1,
      title: 'Rome',
      conflicts: const [],
      changes: const [],
      refusals: TripRefusals(const {}, const {}),
      kept: const [],
      entries: entries,
      currencies: const {'EUR': CurrencyInfo(code: 'EUR', symbol: '€')},
    ),
    isRoutine: isRoutine,
  );

  test('every kind of record has a name of its own', () {
    final names = {
      for (final type in tripMergeSchema.keys)
        if (type != 'trip') type: labels().type(type),
    };
    for (final MapEntry(key: type, value: name) in names.entries) {
      expect(name, isNot(type));
    }
    expect(names.values.toSet(), hasLength(names.length));
    expect(labels().type('fromANewerApp'), 'fromANewerApp');
  });

  test('a record is called what the trip screen calls it', () {
    expect(
      {for (final id in entries.keys) id: labels().name(id)},
      {
        // As it is called here, not in the file.
        kTripEntryId: 'Rome',
        'titled': 'Colosseum',
        'located': 'Piazza',
        'leg': 'Rome → ?',
        'bare': 'Untitled entry',
        'group': 'Grouped',
        'evening': 'Evening',
        'decision': 'Choice',
        'first': 'Option A',
        'also second': 'Option B',
        'second': 'Option C',
        'elsewhere': 'Option A',
        'cost': startsWith('Train, '),
        'participant': 'Carol',
        'checklist': 'Packing',
        'checklistItem': 'Passport',
        'photo': 'view.jpg',
        'track': 'Line on the map',
      },
    );
    expect(labels().name('cost'), contains('12.50'));
    expect(labels().name('unknown'), '');
  });

  group('a changed detail', () {
    String line(
      String field,
      Object? before,
      Object? after, {
      bool isRoutine = false,
    }) => labels(isRoutine: isRoutine)
        .change(
          TripChange(
            TripChangeKind.changed,
            recordId: 'titled',
            type: 'item',
            fields: {field},
            before: {field: before},
            after: {field: after},
          ),
        )
        .values
        .single;

    Map<String, Object?> place(String day, {String? group, String? option}) => {
      'day': day,
      'group': group,
      'option': option,
    };

    for (final (field, before, after, expected) in [
      ('title', 'Rome', null, 'Title: Rome → Empty'),
      ('destination', '', 'Italy', 'Destination: Empty → Italy'),
      ('label', 'a', 'b', 'Name: a → b'),
      ('name', 'a', 'b', 'Name: a → b'),
      ('reason', 'Train', 'Bus', 'Category: Train → Bus'),
      // Too long to be read side by side.
      ('notes', 'a', 'b', 'Notes'),
      // Nothing that words could show.
      ('color', 1, 2, 'Color'),
      ('chord', 'a', 'b', 'Display on the map'),
      ('display', 'a', 'b', 'Display on the map'),
      ('line', {'hash': 'a'}, {'hash': 'b'}, 'Line on the map'),
      ('fromANewerApp', 1, 2, 'fromANewerApp'),
      (
        'cover',
        {'photo': null},
        {'photo': 'photo'},
        'Cover photo: Empty → view.jpg',
      ),
      ('chosen', 'first', 'second', 'Chosen: Option A → Option C'),
      ('chosen', null, 'first', 'Chosen: Empty → Option A'),
      ('decision', 'decision', null, 'Belongs to: Choice → Empty'),
      ('item', 'titled', 'located', 'Belongs to: Colosseum → Piazza'),
      ('checklist', null, 'checklist', 'Belongs to: Empty → Packing'),
      (
        'on', {'item': 'titled'}, {'group': 'evening'}, //
        'Belongs to: Colosseum → Evening',
      ),
      (
        'on', {'item': null, 'group': null}, {'item': 'titled'}, //
        'Belongs to: Rome → Colosseum',
      ),
      ('paid', false, true, 'Already paid: No → Yes'),
      ('done', true, false, 'Ticked off: Yes → No'),
      ('mode', null, 'pogo stick', 'Mode: Empty → pogo stick'),
      ('planned', {'start': 540}, {'start': null}, 'Times: 09:00 → Empty'),
      (
        'planned',
        {'start': 540, 'end': 600},
        {
          'start': 540,
          'end': 600,
          'zones': ['Europe/Berlin', 'America/Lima'],
        },
        'Times: 09:00 – 10:00 → 09:00 – 10:00, Europe/Berlin – America/Lima',
      ),
      ('actual', {'start': 540}, {'start': 545}, 'Actual: 09:00 → 09:05'),
      (
        'location',
        {'name': 'Piazza'},
        {'name': '', 'lat': 41.9, 'lon': 12.5},
        'Place: Piazza → 41.90000, 12.50000',
      ),
      // The pin moved under the same name.
      (
        'location',
        {'name': 'Piazza', 'lat': 1, 'lon': 1},
        {'name': 'Piazza', 'lat': 2, 'lon': 2},
        'Place',
      ),
      ('location', {'name': null}, {'name': 'Piazza'}, 'Place: Empty → Piazza'),
      (
        'position', null, {'lat': 41.9, 'lon': 12.5}, //
        'Position: No position → 41.90000, 12.50000',
      ),
      (
        'route',
        {
          'from': {'name': 'Rome'},
          'to': {'name': 'Pisa'},
        },
        {
          'from': {'name': 'Rome'},
          'to': {'name': 'Siena'},
        },
        'Route: Rome – Pisa → Rome – Siena',
      ),
      (
        'split',
        {'payer': null, 'among': <Object?>[], 'invited': <Object?>[]},
        {
          'payer': 'Ann',
          'among': ['Ann', 'Bob'],
          'invited': ['Carol'],
        },
        'Split: Unassigned → Paid by Ann, Paid for: Ann, Bob, Invited: Carol',
      ),
    ]) {
      test(expected, () => expect(line(field, before, after), expected));
    }

    test('of the place is named after the part that changed', () {
      expect(
        line('place', place('2027-02-20'), place('2027-02-21')),
        allOf(startsWith('Day: '), contains('20'), contains('21')),
      );
      expect(
        line(
          'place',
          place('2027-02-20', option: 'first'),
          place('2027-02-20', option: 'second'),
        ),
        allOf(startsWith('Alternatives: '), endsWith('Option C')),
      );
      expect(
        line(
          'place',
          place('2027-02-20'),
          place('2027-02-20', group: 'evening'),
        ),
        allOf(startsWith('Grouping: '), endsWith('Evening')),
      );
    });

    test('of a routine counts its days', () {
      expect(
        line(
          'place',
          place('1970-01-01'),
          place('1970-01-03'),
          isRoutine: true,
        ),
        'Day: Day 1 → Day 3',
      );
    });

    test('of the dates shows both ranges', () {
      expect(
        line(
          'dates',
          {'start': '2027-02-20', 'end': '2027-02-25'},
          {'start': '2027-02-20', 'end': '2027-02-27'},
        ),
        allOf(startsWith('Dates: '), contains('25'), contains('27')),
      );
    });

    test('of the amount shows both sums', () {
      expect(
        line(
          'amount',
          {'minor': 8000, 'currency': 'EUR'},
          {'minor': 8450, 'currency': 'XYZ'},
        ),
        allOf(
          contains('80.00'),
          contains('€'),
          contains('84.50'),
          contains('XYZ'),
        ),
      );
    });
  });
}
