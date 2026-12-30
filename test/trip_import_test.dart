import 'dart:typed_data';

import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelplanner/core/providers.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/repositories/trip_repository.dart';
import 'package:travelplanner/features/sharing/merge/trip_merge.dart';
import 'package:travelplanner/features/sharing/presentation/trip_import.dart';
import 'package:travelplanner/features/sharing/trip_bundle.dart';
import 'package:travelplanner/l10n/app_localizations.dart';

void main() {
  late AppDatabase db;

  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  setUp(() => db = AppDatabase.forTesting(NativeDatabase.memory()));
  tearDown(() => db.close());

  /// Pumps a two-route app whose home has a button that imports [bytes]. The
  /// `/trip/:id` destination is a stub, so navigation is observable without the
  /// real trip screen's hanging database streams.
  Future<void> pumpImporter(WidgetTester tester, Uint8List bytes) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => Scaffold(
            body: Consumer(
              builder: (context, ref, _) => ElevatedButton(
                onPressed: () => importTripBytes(context, ref, bytes),
                child: const Text('import'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: '/trip/:id',
          builder: (context, state) =>
              Scaffold(body: Text('trip ${state.pathParameters['id']}')),
        ),
      ],
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [repositoryProvider.overrideWithValue(TripRepository(db))],
        child: MaterialApp.router(
          // Not AppLocalizations.localizationsDelegates: gen-l10n still lists
          // flutter_localizations' Material delegate there, which material_ui
          // widgets do not read.
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
  }

  Uint8List validBundle() => TripBundle(
    schemaVersion: db.schemaVersion,
    trip: BundleTrip(
      title: 'Rome',
      destination: 'Italy',
      colorValue: 0xFF00695C,
      createdAt: DateTime(2026),
    ),
  ).encode();

  testWidgets('imports a valid bundle and opens the new trip', (tester) async {
    await pumpImporter(tester, validBundle());

    await tester.tap(find.text('import'));
    await tester.pumpAndSettle();

    // Navigated to the freshly-created trip (id 1 in an empty database).
    expect(find.text('trip 1'), findsOneWidget);
    // And the trip really landed in the database.
    final trips = await db.select(db.trips).get();
    expect(trips.single.title, 'Rome');
  });

  testWidgets('shows an error and stays put for an invalid file', (
    tester,
  ) async {
    await pumpImporter(tester, Uint8List.fromList([1, 2, 3, 4]));

    await tester.tap(find.text('import'));
    await tester.pumpAndSettle();

    // Still on the home screen; an error SnackBar was shown; nothing imported.
    expect(find.text('import'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    final trips = await db.select(db.trips).get();
    expect(trips, isEmpty);
  });

  testWidgets('shows an error for a bundle from a newer app version', (
    tester,
  ) async {
    final bytes = TripBundle(
      formatVersion: TripBundle.currentFormatVersion + 1,
      schemaVersion: db.schemaVersion,
      trip: BundleTrip(
        title: 'X',
        destination: '',
        colorValue: 0,
        createdAt: DateTime(2026),
      ),
    ).encode();
    await pumpImporter(tester, bytes);

    await tester.tap(find.text('import'));
    await tester.pumpAndSettle();

    expect(find.text('import'), findsOneWidget);
    expect(find.byType(SnackBar), findsOneWidget);
    final trips = await db.select(db.trips).get();
    expect(trips, isEmpty);
  });

  group('a trip that is here already', () {
    /// A file of the trip 'Rome' here, which the other side has renamed 'Roma'
    /// and which is called [mine] here by now.
    Future<Uint8List> changedFile({String? mine}) async {
      final other = AppDatabase.forTesting(NativeDatabase.memory());
      addTearDown(other.close);
      final repository = TripRepository(other);
      final id = await other.tripDao.createTrip(
        TripsCompanion.insert(title: 'Rome'),
      );
      await TripRepository(db).importTrip((await repository.exportTrip(id))!);
      await other
          .update(other.trips)
          .write(const TripsCompanion(title: Value('Roma')));
      if (mine != null) {
        await db.update(db.trips).write(TripsCompanion(title: Value(mine)));
      }
      return (await repository.exportTrip(id))!;
    }

    Future<List<String>> titles() async => [
      for (final trip in await db.select(db.trips).get()) trip.title,
    ];

    testWidgets('can be merged', (tester) async {
      await pumpImporter(tester, await changedFile());
      await tester.tap(find.text('import'));
      await tester.pumpAndSettle();
      expect(find.textContaining('“Rome” is already here'), findsOneWidget);
      expect(find.text('Title: Rome → Roma'), findsOneWidget);
      // Nothing to decide.
      expect(find.byType(RadioListTile<MergeSide>), findsNothing);

      await tester.tap(find.text('Merge'));
      await tester.pumpAndSettle();
      expect(find.text('trip 1'), findsOneWidget);
      expect(find.text('Trip merged.'), findsOneWidget);
      expect(await titles(), ['Roma']);
    });

    testWidgets('can be merged without a change', (tester) async {
      await pumpImporter(tester, await changedFile());
      await tester.tap(find.text('import'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Title: Rome → Roma'));
      await tester.pump();
      await tester.tap(find.text('Merge'));
      await tester.pumpAndSettle();
      expect(await titles(), ['Rome']);
      // To think again.
      expect(find.text('Undo'), findsOneWidget);
    });

    testWidgets('can be imported beside it', (tester) async {
      await pumpImporter(tester, await changedFile());
      await tester.tap(find.text('import'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Import as a copy'));
      await tester.pumpAndSettle();
      expect(find.text('trip 2'), findsOneWidget);
      expect(await titles(), ['Rome', 'Roma']);
    });

    testWidgets('can be put back right after merging', (tester) async {
      await pumpImporter(tester, await changedFile());
      await tester.tap(find.text('import'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Merge'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Merge undone.'), findsOneWidget);
      expect(await titles(), ['Rome']);
    });

    testWidgets('asks before undoing takes later edits along', (tester) async {
      await pumpImporter(tester, await changedFile());
      await tester.tap(find.text('import'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Merge'));
      await tester.pumpAndSettle();
      await db.update(db.trips).write(const TripsCompanion(notes: Value('!')));
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('Undo the merge?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(await titles(), ['Roma']);
    });

    for (final (name, breakIt, message, title) in [
      ('takes them along if told to', false, 'Merge undone.', 'Rome'),
      ('says so if undoing fails', true, 'Could not undo the merge.', 'Roma'),
    ]) {
      testWidgets(name, (tester) async {
        await pumpImporter(tester, await changedFile());
        await tester.tap(find.text('import'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Merge'));
        await tester.pumpAndSettle();
        await db
            .update(db.trips)
            .write(const TripsCompanion(notes: Value('!')));
        if (breakIt) {
          await db.customStatement(
            'CREATE TRIGGER broken BEFORE UPDATE ON trips '
            "BEGIN SELECT RAISE(ABORT, 'broken'); END",
          );
        }
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Undo'));
        await tester.pumpAndSettle();
        expect(find.text(message), findsOneWidget);
        expect(await titles(), [title]);
      });
    }

    testWidgets('is left alone on cancel', (tester) async {
      await pumpImporter(tester, await changedFile());
      await tester.tap(find.text('import'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(find.text('import'), findsOneWidget);
      expect(await titles(), ['Rome']);
    });

    for (final (choice, title) in [
      (null, 'Rom'),
      ('The version from the file', 'Roma'),
    ]) {
      testWidgets('asks whose version to keep: $title', (tester) async {
        await pumpImporter(tester, await changedFile(mine: 'Rom'));
        await tester.tap(find.text('import'));
        await tester.pumpAndSettle();
        expect(find.textContaining('1 detail was changed'), findsOneWidget);
        expect(find.text('Rome: Title'), findsNothing);
        expect(find.text('Rom: Title'), findsOneWidget);
        expect(find.text('Roma'), findsOneWidget);
        if (choice != null) {
          await tester.tap(find.text(choice));
          await tester.pump();
        }
        await tester.tap(find.text('Merge'));
        await tester.pumpAndSettle();
        expect(await titles(), [title]);
      });
    }

    testWidgets('fits a narrow screen with large text', (tester) async {
      tester.view
        ..physicalSize = const Size(320, 480)
        ..devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await pumpImporter(tester, await changedFile(mine: 'Rom'));
      await tester.tap(find.text('import'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Merge'));
      await tester.pumpAndSettle();
      expect(await titles(), ['Rom']);
    });
  });
}
