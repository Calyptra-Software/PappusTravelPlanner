import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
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
import 'package:travelplanner/features/route_planner/presentation/saved_route.dart';
import 'package:travelplanner/l10n/app_localizations.dart';

/// Covers *Edit route* on a run's label when the run holds more than one
/// stretch of route: the button asks which, rather than opening the first.
void main() {
  final day = DateTime(2026, 2, 10);

  ItineraryItem leg(int id, String title, {String? from, String? to}) =>
      ItineraryItem(
        id: id,
        tripId: 1,
        date: day,
        sortOrder: id,
        kind: ItemKind.transport,
        endDayOffset: 0,
        chordDisplay: TrackDisplay.auto,
        title: title,
        fromLocation: from,
        toLocation: to,
      );

  final stretches = [
    [leg(1, 'Chairlift Alpha', from: 'Valley', to: 'Alpha top')],
    [
      leg(3, 'Gondola Beta', from: 'Beta base'),
      leg(4, 'Blue run 2', to: 'Valley'),
    ],
  ];

  Future<void> pump(WidgetTester tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositoryProvider.overrideWithValue(TripRepository(db))],
        child: MaterialApp(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) => TextButton(
                onPressed: () => editRunRoute(context, ref, stretches),
                child: const Text('Edit'),
              ),
            ),
          ),
        ),
      ),
    );
  }

  test('a stretch is named by where it runs from and to', () {
    expect(stretchEndsLabel(stretches[0]), 'Valley → Alpha top');
    expect(stretchEndsLabel(stretches[1]), 'Beta base → Valley');
    expect(stretchEndsLabel([leg(5, 'Walk')]), isNull);
  });

  testWidgets('several stretches are offered to choose from', (tester) async {
    await pump(tester);

    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();

    expect(
      find.text('This group holds more than one route. Pick the one to edit.'),
      findsOneWidget,
    );
    expect(find.text('Valley → Alpha top'), findsOneWidget);
    expect(find.text('Beta base → Valley'), findsOneWidget);
    expect(find.text('Gondola Beta · Blue run 2'), findsOneWidget);

    // The one picked is opened: here there is no such entry in the trip, which
    // the snack bar says, as it does for a route that cannot be opened.
    await tester.tap(find.text('Beta base → Valley'));
    await tester.pumpAndSettle();
    expect(find.text('Beta base → Valley'), findsNothing);
    expect(find.textContaining("can't be opened"), findsOneWidget);
  });
}
