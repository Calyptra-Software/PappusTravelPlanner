import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:drift/native.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelplanner/core/providers.dart';
import 'package:travelplanner/core/settings/locale_provider.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/route_plan.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/data/repositories/trip_repository.dart';
import 'package:travelplanner/features/costs/application/cost_providers.dart';
import 'package:travelplanner/features/itinerary/application/transport_mode_providers.dart';
import 'package:travelplanner/features/itinerary/widgets/alternative_card.dart';
import 'package:travelplanner/features/itinerary/widgets/itinerary_timeline.dart';
import 'package:travelplanner/features/itinerary/widgets/timeline_tile.dart';
import 'package:travelplanner/l10n/app_localizations.dart';

import 'currency_fixture.dart';
import 'support/attachment_overrides.dart';

/// Covers *Plan route* in an option of a decision inside a run: the route
/// fills the gap the decision stands in, so the planner is handed the entries
/// around it, where on the day it is handed none. A new entry added there
/// picks its times from the same latest time the planner starts from.
void main() {
  final day = DateTime(2026, 2, 10);

  ItineraryItem entry(
    int id,
    String title, {
    required int sortOrder,
    int? groupId,
    int? alternativeId,
    String? routePlan,
    int? startMinutes,
    int? endMinutes,
  }) => ItineraryItem(
    id: id,
    tripId: 1,
    date: day,
    sortOrder: sortOrder,
    kind: ItemKind.transport,
    endDayOffset: 0,
    chordDisplay: TrackDisplay.auto,
    title: title,
    groupId: groupId,
    alternativeId: alternativeId,
    routePlan: routePlan,
    startMinutes: startMinutes,
    endMinutes: endMinutes,
  );

  // A ski day: Lift, the choice of descent (Red, or nothing yet), Lift 2.
  final items = [
    entry(1, 'Lift', sortOrder: 0, groupId: 7),
    entry(2, 'Lift 2', sortOrder: 2, groupId: 7),
    entry(3, 'Red', sortOrder: 0, alternativeId: 10),
  ];
  final sets = {
    5: AlternativeSet(id: 5, tripId: 1, date: day, sortOrder: 1, groupId: 7),
  };
  final branches = {
    5: const [
      Alternative(id: 10, setId: 5, sortOrder: 0, chosen: true),
      Alternative(id: 11, setId: 5, sortOrder: 1, chosen: false),
    ],
  };

  // The latest time each add-transport and plan-route offer was handed, in
  // the order they were tapped.
  final handed = <int?>[];

  Future<List<({int? option, String? before, String? after})>> pump(
    WidgetTester tester, {
    List<ItineraryItem>? withItems,
    Map<int, AlternativeSet>? withSets,
  }) async {
    tester.view
      ..devicePixelRatio = 1.0
      ..physicalSize = const Size(800, 2400);
    addTearDown(tester.view.reset);
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final asked = <({int? option, String? before, String? after})>[];
    handed.clear();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...currencyOverrides,
          repositoryProvider.overrideWithValue(TripRepository(db)),
          ...attachmentTestOverrides,
          sharedPreferencesProvider.overrideWithValue(prefs),
          reasonRowsProvider.overrideWith((ref) => Stream.value(const [])),
          transportModesProvider.overrideWith((ref) => Stream.value(const [])),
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
            body: SingleChildScrollView(
              child: ItineraryTimeline(
                items: withItems ?? items,
                accent: Colors.teal,
                tripStart: day,
                tripEnd: day,
                onTapItem: (_) {},
                onAddPlace: (_, _, {alternativeId}) {},
                onQuickAddPlace: (_, _, {alternativeId}) {},
                onAddTransport: (_, _, latestTime, {alternativeId}) =>
                    handed.add(latestTime),
                onPlanRoute: (_, latestTime, {alternativeId, between}) {
                  handed.add(latestTime);
                  asked.add((
                    option: alternativeId,
                    before: between?.before?.title,
                    after: between?.after?.title,
                  ));
                },
                onReorder: (_, _, _) {},
                onReorderBranch: (_, _, _) {},
                onReorderRun: (_, _, _) {},
                costsByItem: const {},
                groups: const {},
                costsByGroup: const {},
                sets: withSets ?? sets,
                branches: branches,
                localeName: 'en',
                onTapCost: (_) {},
                collapsedDays: const {},
                onToggleDayCollapsed: (_, _) {},
                now: DateTime(2026, 1, 1, 12),
                held: null,
                onPutDown: (_, {alternativeId}) {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return asked;
  }

  Finder cardPlanRoute() => find.descendant(
    of: find.byType(AlternativeCard),
    matching: find.text('Plan route'),
  );

  testWidgets('an option plans from where it leaves off to the run\'s next '
      'entry', (tester) async {
    final asked = await pump(tester);

    await tester.tap(cardPlanRoute());
    expect(asked.single, (option: 10, before: 'Red', after: 'Lift 2'));
  });

  testWidgets('an empty option plans from the run\'s entry before it', (
    tester,
  ) async {
    final asked = await pump(tester);

    await tester.tap(find.text('Option B'));
    await tester.pumpAndSettle();
    await tester.tap(cardPlanRoute());
    expect(asked.single, (option: 11, before: 'Lift', after: 'Lift 2'));
  });

  testWidgets('the day\'s own offer is handed no gap', (tester) async {
    final asked = await pump(tester);

    final dayOffer = find
        .text('Plan route')
        .evaluate()
        .where(
          (e) => find
              .descendant(
                of: find.byType(AlternativeCard),
                matching: find.byWidget(e.widget),
              )
              .evaluate()
              .isEmpty,
        );
    await tester.tap(find.byWidget(dayOffer.single.widget));
    expect(asked.single, (option: null, before: null, after: null));
  });

  testWidgets('a new leg in an empty option goes on from the run\'s entry '
      'before it, as its route does', (tester) async {
    await pump(
      tester,
      withItems: [
        entry(
          1,
          'Lift',
          sortOrder: 0,
          groupId: 7,
          startMinutes: 540,
          endMinutes: 552,
        ),
        items[1],
        items[2],
      ],
    );

    await tester.tap(find.text('Option B'));
    await tester.pumpAndSettle();
    await tester.tap(cardPlanRoute());
    await tester.tap(
      find.descendant(
        of: find.byType(AlternativeCard),
        matching: find.text('Add transport'),
      ),
    );
    expect(handed, [552, 552]);
  });

  testWidgets('an empty option on the day goes on from the day before it', (
    tester,
  ) async {
    // The same day with the decision standing loose between the two lifts.
    await pump(
      tester,
      withItems: [
        entry(1, 'Lift', sortOrder: 0, startMinutes: 540, endMinutes: 552),
        entry(2, 'Lift 2', sortOrder: 2, startMinutes: 600, endMinutes: 605),
        items[2],
      ],
      withSets: {5: AlternativeSet(id: 5, tripId: 1, date: day, sortOrder: 1)},
    );

    await tester.tap(find.text('Option B'));
    await tester.pumpAndSettle();
    await tester.tap(cardPlanRoute());
    await tester.tap(
      find.descendant(
        of: find.byType(AlternativeCard),
        matching: find.text('Add transport'),
      ),
    );
    // Lift 2 comes after the decision, so it is not where the option starts.
    expect(handed, [552, 552]);
  });

  testWidgets('the day\'s own new leg goes on from the day\'s last time', (
    tester,
  ) async {
    await pump(
      tester,
      withItems: [
        items[0],
        entry(
          2,
          'Lift 2',
          sortOrder: 2,
          groupId: 7,
          startMinutes: 600,
          endMinutes: 605,
        ),
        items[2],
      ],
    );

    final dayOffer = find
        .text('Add transport')
        .evaluate()
        .where(
          (e) => find
              .descendant(
                of: find.byType(AlternativeCard),
                matching: find.byWidget(e.widget),
              )
              .evaluate()
              .isEmpty,
        );
    await tester.tap(find.byWidget(dayOffer.single.widget));
    expect(handed, [605]);
  });

  testWidgets('a group in an option that holds two routes asks which', (
    tester,
  ) async {
    String leg(String tour, double from, double to) => encodeRoutePlan(
      RoutePlan(
        tour: tour,
        profile: 'foot',
        waypoints: [
          RoutePlanPoint(lat: from, lon: 11),
          RoutePlanPoint(lat: to, lon: 11),
        ],
      ),
    );
    await pump(
      tester,
      withItems: [
        entry(
          3,
          'Morning walk',
          sortOrder: 0,
          alternativeId: 10,
          groupId: 8,
          routePlan: leg('a', 47, 46.9),
        ),
        entry(
          4,
          'Evening walk',
          sortOrder: 1,
          alternativeId: 10,
          groupId: 8,
          routePlan: leg('b', 46.9, 46.8),
        ),
      ],
      withSets: {5: AlternativeSet(id: 5, tripId: 1, date: day, sortOrder: 1)},
    );

    await tester.tap(find.byTooltip('Edit route'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('route-stretch-3')), findsOneWidget);
    expect(find.byKey(const ValueKey('route-stretch-4')), findsOneWidget);
  });

  testWidgets('a route through an option is edited from the option\'s label', (
    tester,
  ) async {
    // Two descents planned as one route, standing loose in the option as
    // every entry of an option inside a run does.
    String leg(double from, double to) => encodeRoutePlan(
      RoutePlan(
        tour: 'r',
        waypoints: [
          RoutePlanPoint(lat: from, lon: 11),
          RoutePlanPoint(lat: to, lon: 11),
        ],
      ),
    );
    await pump(
      tester,
      withItems: [
        items[0],
        items[1],
        entry(
          3,
          'Red',
          sortOrder: 0,
          alternativeId: 10,
          routePlan: leg(47, 46.9),
        ),
        entry(
          4,
          'Red 2',
          sortOrder: 1,
          alternativeId: 10,
          routePlan: leg(46.9, 46.8),
        ),
      ],
    );

    final edit = find.descendant(
      of: find.byType(AlternativeCard),
      matching: find.byTooltip('Edit route'),
    );
    expect(edit, findsOneWidget);
    expect(
      find.descendant(of: find.byType(TimelineTile), matching: edit),
      findsNothing,
      reason: 'the option\'s entries offer none of their own',
    );
  });
}
