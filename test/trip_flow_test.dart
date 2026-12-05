import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelplanner/core/settings/locale_provider.dart'
    show sharedPreferencesProvider;
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/features/transport_search/presentation/connection_search_sheet.dart';
import 'package:travelplanner/features/transport_search/presentation/journey_destination.dart';
import 'package:travelplanner/features/trips/application/trip_providers.dart';
import 'package:travelplanner/features/trips/application/trip_view_provider.dart';
import 'package:travelplanner/features/trips/presentation/trip_list_screen.dart';
import 'package:travelplanner/features/trips/trip_filter.dart';
import 'package:travelplanner/features/trips/widgets/trip_calendar.dart';
import 'package:travelplanner/l10n/app_localizations.dart';

import 'currency_fixture.dart';

/// Pumps the overview screen with [tripListProvider] overridden to emit [trips],
/// avoiding the real drift stream (which doesn't resolve under fake-async).
///
/// The overview reads its filters and sort from SharedPreferences (they are
/// remembered across launches), so a mock store stands in; pass [prefs] to start
/// a test from a stored query.
Future<void> pumpOverview(
  WidgetTester tester,
  List<Trip> trips, {
  Locale? locale,
  Map<String, Object> prefs = const {},
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  final preferences = await SharedPreferences.getInstance();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...currencyOverrides,
        sharedPreferencesProvider.overrideWithValue(preferences),
        tripListProvider.overrideWith((ref) => Stream.value(trips)),
      ],
      child: MaterialApp(
        locale: locale,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: const TripListScreen(),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Trip _trip({required int id, required String title, String destination = ''}) {
  return Trip(
    id: id,
    title: title,
    destination: destination,
    startDate: null,
    endDate: null,
    notes: null,
    kind: TripKind.trip,
    colorValue: 0xFF00695C,
    coverHidden: false,
    photosCollapsed: false,
    createdAt: DateTime(2026, 1, 1),
  );
}

void main() {
  testWidgets('shows the empty state when there are no trips', (tester) async {
    await pumpOverview(tester, const []);

    expect(find.text('No trips yet'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });

  testWidgets('renders a card for each trip', (tester) async {
    await pumpOverview(tester, [
      _trip(id: 1, title: 'Summer in Italy', destination: 'Rome'),
      _trip(id: 2, title: 'Nordic road trip', destination: 'Oslo'),
    ]);

    expect(find.text('No trips yet'), findsNothing);
    expect(find.text('Summer in Italy'), findsOneWidget);
    expect(find.text('Rome'), findsOneWidget);
    expect(find.text('Nordic road trip'), findsOneWidget);
  });

  testWidgets('renders German strings when locale is de', (tester) async {
    await pumpOverview(tester, const [], locale: const Locale('de'));

    expect(find.text('Meine Reisen'), findsOneWidget);
    expect(find.text('Noch keine Reisen'), findsOneWidget);
    expect(find.text('Neue Reise'), findsOneWidget);
  });

  testWidgets('opens on the sort remembered from the last launch', (
    tester,
  ) async {
    await pumpOverview(
      tester,
      [_trip(id: 1, title: 'Zermatt'), _trip(id: 2, title: 'Aachen')],
      prefs: {'trips_sort': TripSort.nameAsc.index},
    );

    // Stored order (createdAt) would put Zermatt first; by name it is second.
    expect(
      tester.getTopLeft(find.text('Aachen')).dy,
      lessThan(tester.getTopLeft(find.text('Zermatt')).dy),
    );
  });

  testWidgets('opens on the filters remembered from the last launch', (
    tester,
  ) async {
    await pumpOverview(
      tester,
      [_trip(id: 1, title: 'Zermatt')],
      // An undated trip, so a "past" filter hides it.
      prefs: {'trips_filter_statuses': 1 << TripStatus.past.index},
    );

    expect(find.text('Zermatt'), findsNothing);
    expect(find.text('No matching trips'), findsOneWidget);
    // The badge on the filter button is what says why the list is empty.
    expect(find.text('1'), findsOneWidget);
  });

  group('app bar actions adapt to the window width', () {
    /// Sizes the test surface in logical pixels for the next pump.
    void sizeSurface(WidgetTester tester, double width) {
      tester.view
        ..devicePixelRatio = 1.0
        ..physicalSize = Size(width, 800);
      addTearDown(tester.view.reset);
    }

    // The navigation actions, by the icon each shows when it has its own slot.
    const navigationIcons = [
      Icons.directions_transit_outlined,
      Icons.bar_chart,
      Icons.file_download_outlined,
      Icons.settings_outlined,
    ];

    // Two menus live in this bar: the view switch (list / calendar / map) and
    // the navigation overflow. Both are typed on private enums, so they are told
    // apart by the icon each shows rather than by their type.
    final viewMenu = find.ancestor(
      of: find.byIcon(Icons.view_list_outlined),
      matching: find.byWidgetPredicate((w) => w is PopupMenuButton),
    );
    final overflowMenu = find
        .byWidgetPredicate((w) => w is PopupMenuButton)
        .hitTestable();

    testWidgets('collapses navigation actions into a menu on a phone', (
      tester,
    ) async {
      sizeSurface(tester, 400);
      await pumpOverview(tester, const []);

      // The view switch plus the navigation overflow.
      expect(overflowMenu, findsNWidgets(2));
      for (final icon in navigationIcons) {
        expect(find.byIcon(icon), findsNothing);
      }
      // The actions the list itself uses stay directly reachable.
      expect(find.byIcon(Icons.search), findsOneWidget);
      expect(find.byIcon(Icons.tune), findsOneWidget);
      // The view switch shows the view that is *on screen*, which starts as the
      // list.
      expect(viewMenu, findsOneWidget);
    });

    testWidgets('shows every action as an icon on a wide window', (
      tester,
    ) async {
      sizeSurface(tester, 900);
      await pumpOverview(tester, const []);

      // Only the view switch is left as a menu; every navigation action has its
      // own slot.
      expect(overflowMenu, findsOneWidget);
      expect(viewMenu, findsOneWidget);
      for (final icon in navigationIcons) {
        expect(find.byIcon(icon), findsOneWidget);
      }
      expect(find.byIcon(Icons.search), findsOneWidget);
    });

    testWidgets('menu exposes the collapsed actions when opened', (
      tester,
    ) async {
      sizeSurface(tester, 400);
      await pumpOverview(tester, const []);

      await tester.tap(overflowMenu.last);
      await tester.pumpAndSettle();

      expect(find.text('Search connection'), findsOneWidget);
      expect(find.text('Overall statistics'), findsOneWidget);
      expect(find.text('Import trip'), findsOneWidget);
      expect(find.text('Settings'), findsOneWidget);
    });

    testWidgets('the connection search opens with no trip behind it', (
      tester,
    ) async {
      // The overview is the one place the question is asked about no trip at
      // all, so what opens here writes nowhere: a `JourneyLookup`, and with it a
      // preview that offers no way to add anything.
      sizeSurface(tester, 900);
      await pumpOverview(tester, const []);

      await tester.tap(find.byIcon(Icons.directions_transit_outlined));
      await tester.pumpAndSettle();

      final sheet = tester.widget<ConnectionSearchSheet>(
        find.byType(ConnectionSearchSheet),
      );
      expect(sheet.destination, isA<JourneyLookup>());
    });
  });

  group('the count line', () {
    testWidgets('counts every trip when nothing is narrowed', (tester) async {
      await pumpOverview(tester, [
        _trip(id: 1, title: 'Zermatt'),
        _trip(id: 2, title: 'Aachen'),
      ]);

      expect(find.text('2 of 2 trips'), findsOneWidget);
      expect(find.text('Clear'), findsNothing);
    });

    testWidgets('does not count the routines the stream also holds', (
      tester,
    ) async {
      await pumpOverview(tester, [
        _trip(id: 1, title: 'Zermatt'),
        _trip(id: 2, title: 'Commute').copyWith(kind: TripKind.routine),
      ]);

      expect(find.text('1 of 1 trip'), findsOneWidget);
    });

    testWidgets('a search narrows the count but offers nothing to clear', (
      tester,
    ) async {
      await pumpOverview(tester, [
        _trip(id: 1, title: 'Zermatt'),
        _trip(id: 2, title: 'Aachen'),
      ]);

      await tester.tap(find.byIcon(Icons.search));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'zer');
      await tester.pumpAndSettle();

      expect(find.text('1 of 2 trips'), findsOneWidget);
      // The search is thrown away by the app bar's close button instead.
      expect(find.text('Clear'), findsNothing);
    });

    testWidgets('a remembered filter is counted, and cleared from the line', (
      tester,
    ) async {
      await pumpOverview(
        tester,
        [_trip(id: 1, title: 'Zermatt')],
        prefs: {'trips_filter_statuses': 1 << TripStatus.past.index},
      );

      expect(find.text('0 of 1 trip'), findsOneWidget);

      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();

      expect(find.text('1 of 1 trip'), findsOneWidget);
      expect(find.text('Zermatt'), findsOneWidget);
    });

    testWidgets('follows a filter set in the sheet', (tester) async {
      await pumpOverview(tester, [_trip(id: 1, title: 'Zermatt')]);

      await tester.tap(find.byIcon(Icons.tune));
      await tester.pumpAndSettle();
      // An undated trip, so "past" leaves nothing.
      await tester.tap(find.widgetWithText(FilterChip, 'Past'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      expect(find.text('0 of 1 trip'), findsOneWidget);
    });

    testWidgets('reads in German', (tester) async {
      await pumpOverview(tester, [
        _trip(id: 1, title: 'Zermatt'),
        _trip(id: 2, title: 'Aachen'),
      ], locale: const Locale('de'));

      expect(find.text('2 von 2 Reisen'), findsOneWidget);
    });
  });

  group('an empty selection', () {
    final pastOnly = {'trips_filter_statuses': 1 << TripStatus.past.index};

    testWidgets('is explained in the list', (tester) async {
      await pumpOverview(tester, [
        _trip(id: 1, title: 'Zermatt'),
      ], prefs: pastOnly);

      expect(find.text('No matching trips'), findsOneWidget);
    });

    testWidgets('leaves the calendar an empty calendar', (tester) async {
      await pumpOverview(
        tester,
        [_trip(id: 1, title: 'Zermatt')],
        prefs: {...pastOnly, 'trips_view': TripView.calendar.index},
      );

      expect(find.byType(TripCalendar), findsOneWidget);
      expect(find.text('No matching trips'), findsNothing);
    });

    testWidgets('with no trips at all, still shows the calendar', (
      tester,
    ) async {
      await pumpOverview(
        tester,
        const [],
        prefs: {'trips_view': TripView.calendar.index},
      );

      expect(find.byType(TripCalendar), findsOneWidget);
      expect(find.text('No trips yet'), findsNothing);
    });
  });
}
