import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:drift/drift.dart' show OrderingTerm, Value;
import 'package:drift/native.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelplanner/core/providers.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/data/repositories/trip_repository.dart';
import 'package:travelplanner/features/itinerary/widgets/group_color_sheet.dart';
import 'package:travelplanner/features/itinerary/widgets/timeline_tile.dart';
import 'package:travelplanner/features/trips/application/trip_providers.dart';
import 'package:travelplanner/l10n/app_localizations.dart';
import 'support/attachment_overrides.dart';

/// Covers the menu on a run's label: what is done to the *run* is offered on
/// the run. Renaming it and dissolving it used to sit in the grouping section
/// of one member's edit form — a place that says nothing about the band above
/// it, and which member you had opened was pure accident. Deleting is covered
/// where it is written (`group_dao_test.dart`); what is asserted here is that
/// the acts are reachable from the label and write what they claim.
void main() {
  late AppDatabase db;
  late TripRepository repo;
  late int tripId;
  late int groupId;

  final day = DateTime(2026, 7, 5);

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = TripRepository(db);
    tripId = await db.tripDao.createTrip(
      TripsCompanion.insert(
        title: 'Rome',
        startDate: Value(day),
        endDate: Value(day),
      ),
    );
  });
  tearDown(() => db.close());

  Future<int> addItem(String title, {required int sortOrder}) =>
      db.itineraryDao.addItem(
        ItineraryItemsCompanion.insert(
          tripId: tripId,
          date: day,
          kind: ItemKind.place,
          title: Value(title),
          sortOrder: Value(sortOrder),
        ),
      );

  Future<List<ItineraryItem>> items() =>
      (db.select(db.itineraryItems)
            ..where((i) => i.tripId.equals(tripId))
            ..orderBy([(i) => OrderingTerm(expression: i.sortOrder)]))
          .get();

  Future<ItemGroup> group() => (db.select(
    db.itemGroups,
  )..where((g) => g.id.equals(groupId))).getSingle();

  Future<void> pumpRun(
    WidgetTester tester, {
    String? label,
    int? firstColor,
  }) async {
    final first = await addItem('Museum', sortOrder: 0);
    final second = await addItem('Lunch', sortOrder: 1);
    groupId = await db.groupDao.groupItems(first, second);
    if (label != null) await db.groupDao.setGroupLabel(groupId, label);
    if (firstColor != null) {
      await db.itineraryDao.setItemColor(first, firstColor);
    }
    final run = await items();
    final trip = (await db.tripDao.findTrip(tripId))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositoryProvider.overrideWithValue(repo),
          ...attachmentTestOverrides,
          // The color sheet's "trip color" swatch reads the trip; a real drift
          // stream would leave a timer pending (`docs/design/testing.md`).
          tripProvider.overrideWith((ref, id) => Stream.value(trip)),
        ],
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SizedBox(
              width: 400,
              child: GroupRunTile(
                groupId: groupId,
                label: label,
                items: run,
                accent: Colors.teal,
                costsByItem: const {},
                groupCosts: const [],
                localeName: 'en',
                onTapItem: (_) {},
                onTapCost: (_) {},
                onReorder: (_, _, _) {},
                held: null,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> openMenu(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();
  }

  testWidgets('the run is named from its own label', (tester) async {
    await pumpRun(tester, label: 'Train to Rome');
    await openMenu(tester);
    // The prompt opens on the name the band is showing, not on an empty field.
    await tester.tap(find.text('Rename group'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'Train to Rome'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'Night train');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect((await group()).label, 'Night train');
  });

  testWidgets('ungrouping frees the entries, beside the act that deletes them', (
    tester,
  ) async {
    await pumpRun(tester);
    await openMenu(tester);
    // Both halves of the same question are on one menu: the delete dialog tells
    // the reader to ungroup instead, so the way out has to be within reach of
    // the door it warns about.
    expect(find.text('Ungroup'), findsOneWidget);
    expect(find.text('Delete group'), findsOneWidget);

    await tester.tap(find.text('Ungroup'));
    await tester.pumpAndSettle();

    final freed = await items();
    expect(freed, hasLength(2));
    expect(freed.every((it) => it.groupId == null), isTrue);
  });

  testWidgets('the whole run is addressed from one menu', (tester) async {
    await pumpRun(tester, label: 'Train to Rome');
    await openMenu(tester);
    for (final action in const [
      'Rename group',
      'Color on the map…',
      'Move group to…',
      'Copy group to…',
      'Ungroup',
      'Delete group',
    ]) {
      expect(find.text(action), findsOneWidget, reason: action);
    }
  });

  testWidgets('one pick colors every member of the run', (tester) async {
    await pumpRun(tester, firstColor: 0xFF00AA00);
    await openMenu(tester);
    await tester.tap(find.text('Color on the map…'));
    await tester.pumpAndSettle();
    // One member has a color of its own and the other the trip's: the sheet
    // says they differ rather than marking either as the run's.
    expect(find.textContaining('different colors'), findsOneWidget);

    await tester.tap(find.byTooltip('Trip color'));
    await tester.pumpAndSettle();
    expect((await items()).map((i) => i.colorValue), [null, null]);
    // Now they agree, and the sheet says so.
    expect(find.textContaining('different colors'), findsNothing);
  });

  test('sharedColor agrees only when every member does', () {
    expect(sharedColor(const [null, null]), (value: null, mixed: false));
    expect(sharedColor(const [7, 7]), (value: 7, mixed: false));
    expect(sharedColor(const [7, null]), (value: null, mixed: true));
    expect(sharedColor(const [7, 8]), (value: null, mixed: true));
  });

  testWidgets('a stretch of the run becomes a choice inside it', (
    tester,
  ) async {
    await pumpRun(tester);
    await openMenu(tester);
    await tester.tap(find.text('Alternatives for a stretch…'));
    await tester.pumpAndSettle();

    // Nothing picked yet: nothing to create.
    final create = find.widgetWithText(FilledButton, 'Plan alternatives');
    expect(tester.widget<FilledButton>(create).onPressed, isNull);

    await tester.tap(
      find.descendant(
        of: find.byType(CheckboxListTile),
        matching: find.text('Lunch'),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(create);
    await tester.pumpAndSettle();

    final set = (await db.select(db.alternativeSets).get()).single;
    expect(set.groupId, groupId);
    final lunch = (await items()).firstWhere((i) => i.title == 'Lunch');
    expect(lunch.alternativeId, isNotNull);
    expect(lunch.groupId, isNull);
  });

  testWidgets('the whole run cannot be the stretch', (tester) async {
    await pumpRun(tester);
    await openMenu(tester);
    await tester.tap(find.text('Alternatives for a stretch…'));
    await tester.pumpAndSettle();

    for (final title in ['Museum', 'Lunch']) {
      await tester.tap(
        find.descendant(
          of: find.byType(CheckboxListTile),
          matching: find.text(title),
        ),
      );
      await tester.pumpAndSettle();
    }

    expect(
      find.text('At least one entry has to stay outside the stretch.'),
      findsOneWidget,
    );
    final create = find.widgetWithText(FilledButton, 'Plan alternatives');
    expect(tester.widget<FilledButton>(create).onPressed, isNull);
  });
}
