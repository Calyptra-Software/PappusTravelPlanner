import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/features/sharing/presentation/merge_trip_screen.dart';
import 'package:travelplanner/l10n/app_localizations.dart';

import 'support/shared_trip.dart';

/// The overview before a merge, on the offer two edited databases make.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase mine, theirs;
  late int tripHere, tripThere;
  setUp(() async {
    mine = AppDatabase.forTesting(NativeDatabase.memory());
    theirs = AppDatabase.forTesting(NativeDatabase.memory());
    tripThere = await createSharedTrip(theirs);
    tripHere = await mine.sharingDao.importTrip(
      (await theirs.sharingDao.shareTrip(tripThere))!,
    );
  });
  tearDown(() async {
    await mine.close();
    await theirs.close();
  });

  Future<void> edit(AppDatabase db, String title, ItineraryItemsCompanion c) =>
      (db.update(
        db.itineraryItems,
      )..where((i) => i.title.equals(title))).write(c);

  Future<void> bothEdit() async {
    await edit(
      theirs,
      'Colosseum',
      const ItineraryItemsCompanion(
        startMinutes: Value(660),
        endMinutes: Value(720),
        notes: Value('Buy tickets online'),
      ),
    );
    await edit(
      mine,
      'Colosseum',
      const ItineraryItemsCompanion(
        startMinutes: Value(540),
        notes: Value('Bring water'),
      ),
    );
    await (theirs.update(
      theirs.costs,
    )..where((c) => c.reason.equals('Train'))).write(
      const CostsCompanion(amountMinor: Value(8450), paidBy: Value('Bob')),
    );
    await theirs.tripDao.addParticipant(tripThere, 'Carol');
    await theirs
        .update(theirs.trips)
        .write(const TripsCompanion(title: Value('Roma')));
    await (theirs.delete(
      theirs.itineraryItems,
    )..where((i) => i.title.equals('Museum'))).go();
    await (theirs.delete(
      theirs.checklistItems,
    )..where((i) => i.label.equals('Passport'))).go();
    await (mine.update(
      mine.checklistItems,
    )).write(const ChecklistItemsCompanion(done: Value(true)));
  }

  /// Opens the overview and returns what it resolves to.
  Future<MergeTripChoice? Function()> open(
    WidgetTester tester, {
    String locale = 'en',
    ThemeData? theme,
  }) async {
    final offer = (await mine.tripMergeDao.offerFor(
      (await theirs.sharingDao.shareTrip(tripThere))!,
    ))!;
    expect(offer.tripId, tripHere);
    MergeTripChoice? choice;
    await tester.pumpWidget(
      MaterialApp(
        theme: theme,
        debugShowCheckedModeBanner: false,
        locale: Locale(locale),
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...GlobalMaterialLocalizations.delegates,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                choice = await showMergeTrip(context, offer, isRoutine: false),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return () => choice;
  }

  testWidgets('shows both versions and what else changes', (tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await bothEdit();
    await open(tester);
    for (final text in [
      '2 details were changed on both sides',
      'Colosseum: Times',
      '09:00',
      '11:00 – 12:00',
      'Colosseum: Notes',
      'Bring water',
      'Buy tickets online',
      'Title: Rome → Roma',
      'Carol',
      'Participant: New',
      'Museum',
      'Entry: Will be deleted',
      'Passport',
      'Deleted in the file, but changed here',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.textContaining('80.00 → '), findsOneWidget);
    expect(find.textContaining('Unassigned → Paid by Bob'), findsOneWidget);
  });

  testWidgets('returns the conflicts the file wins', (tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await bothEdit();
    var choice = await open(tester);
    await tester.tap(find.text('Buy tickets online'));
    await tester.tap(find.text('Merge'));
    await tester.pumpAndSettle();
    expect(choice()!.theirs!.map((c) => c.field), ['notes']);

    choice = await open(tester);
    await tester.tap(find.text('All from the file'));
    await tester.pump();
    await tester.tap(find.text('09:00'));
    await tester.tap(find.text('Merge'));
    await tester.pumpAndSettle();
    expect(choice()!.theirs!.map((c) => c.field), ['notes']);

    choice = await open(tester);
    await tester.tap(find.text('All from the file'));
    await tester.tap(find.text('All mine'));
    await tester.tap(find.text('Merge'));
    await tester.pumpAndSettle();
    expect(choice()!.theirs, isEmpty);
  });

  testWidgets('returns the changes that are not wanted', (tester) async {
    tester.view.physicalSize = const Size(800, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await bothEdit();
    bool? isTicked(String text) => tester
        .widget<CheckboxListTile>(
          find.ancestor(
            of: find.text(text),
            matching: find.byType(CheckboxListTile),
          ),
        )
        .value;

    var choice = await open(tester);
    expect(isTicked('Title: Rome → Roma'), isTrue);
    await tester.tap(find.text('Title: Rome → Roma'));
    await tester.pump();
    expect(isTicked('Title: Rome → Roma'), isFalse);
    // Each detail of an entry on its own.
    await tester.tap(find.textContaining('80.00 → '));
    await tester.pump();
    expect(isTicked('Split: Unassigned → Paid by Bob'), isTrue);
    await tester.tap(find.text('Merge'));
    await tester.pumpAndSettle();
    expect(choice()!.refused.map((c) => c.field), {'title', 'amount'});

    choice = await open(tester);
    await tester.tap(find.text('Take none'));
    await tester.pump();
    expect(isTicked('Participant: New'), isFalse);
    await tester.tap(find.text('Title: Rome → Roma'));
    await tester.pump();
    expect(isTicked('Title: Rome → Roma'), isTrue);
    expect(isTicked('Participant: New'), isFalse);
    await tester.tap(find.text('Take all'));
    await tester.tap(find.text('Merge'));
    await tester.pumpAndSettle();
    expect(choice()!.refused, isEmpty);
  });

  testWidgets('says so when the file has nothing new', (tester) async {
    await open(tester);
    expect(
      find.text(
        'All changes in this file have already been taken into account.',
      ),
      findsOneWidget,
    );
  });
}
