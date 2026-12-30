import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelplanner/core/providers.dart';
import 'package:travelplanner/core/time_zone.dart';
import 'package:travelplanner/core/settings/locale_provider.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/route_plan.dart';
import 'package:travelplanner/data/database/stopovers.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/data/repositories/trip_repository.dart';
import 'package:travelplanner/features/costs/application/cost_providers.dart';
import 'package:travelplanner/features/costs/presentation/cost_form_sheet.dart';
import 'package:travelplanner/features/itinerary/application/itinerary_providers.dart';
import 'package:travelplanner/features/itinerary/application/transport_mode_providers.dart';
import 'package:travelplanner/features/itinerary/presentation/item_form_sheet.dart';
import 'package:travelplanner/features/trips/application/trip_providers.dart';
import 'package:travelplanner/features/transport_search/presentation/connection_search_sheet.dart';
import 'package:travelplanner/features/transport_search/presentation/journey_destination.dart';
import 'package:travelplanner/features/transport_search/presentation/search_seed.dart';
import 'package:travelplanner/l10n/app_localizations.dart';

import 'currency_fixture.dart';
import 'support/attachment_overrides.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:travelplanner/features/route_planner/presentation/route_planner_screen.dart'
    show RoutePlannerScreen;
import 'support/terrain_overrides.dart';

/// Covers what an edit must *not* touch. Saving the sheet replaces the whole
/// row, so every column the form does not show has to be written back — the
/// stops an imported leg calls at and the ids its journey was searched by among
/// them. Recording that a train ran late is the ordinary reason to open this
/// sheet on an imported leg, and it used to cost the leg its stop list.
void main() {
  late AppDatabase db;
  late TripRepository repo;
  late SharedPreferences prefs;

  final day = DateTime(2026, 8, 3);

  final modes = [
    TransportModeRow(id: 1, builtinKey: 'walk', sortOrder: 0),
    TransportModeRow(id: 6, builtinKey: 'train', sortOrder: 1),
    TransportModeRow(id: 7, builtinKey: 'flight', sortOrder: 2),
  ];

  final stops = encodeStopovers(const [
    Stopover(name: 'Tonndorf', minutes: 456),
    Stopover(name: 'Hasselbrook', minutes: 462, delayMinutes: 1),
  ]);

  setUpAll(loadTimeZones);

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = TripRepository(db);
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    await db.tripDao.createTrip(
      TripsCompanion.insert(
        title: 'Büro',
        startDate: Value(day),
        endDate: Value(day),
      ),
    );
  });
  tearDown(() => db.close());

  /// An imported leg, as the connection search writes one: a source trip, the
  /// endpoint ids the search was issued against, coordinates, and its stops.
  Future<ItineraryItem> importedLeg() async {
    final id = await db.itineraryDao.addItem(
      ItineraryItemsCompanion.insert(
        tripId: 1,
        date: day,
        kind: ItemKind.transport,
        title: const Value('RB81 (11357)'),
        startMinutes: const Value(452),
        endMinutes: const Value(468),
        mode: const Value(6),
        fromLocation: const Value('Rahlstedt'),
        toLocation: const Value('Hamburg Hbf'),
        notes: const Value('Richtung Bad Oldesloe'),
        fromLat: const Value(53.60486),
        fromLon: const Value(10.154396),
        toLat: const Value(53.552734),
        toLon: const Value(10.006909),
        sourceTripId: const Value('20260803_07:13_de-DELFI_3311450311'),
        fromPlaceId: const Value('de-DELFI_de:02000:81501:1:2'),
        toPlaceId: const Value('de-DELFI_de:02000:10951:1:6'),
        stopovers: Value(stops),
        fromTimeZone: const Value('Europe/Berlin'),
        toTimeZone: const Value('Europe/Berlin'),
      ),
    );
    return (db.select(
      db.itineraryItems,
    )..where((i) => i.id.equals(id))).getSingle();
  }

  Future<ItineraryItem> reread(int id) =>
      (db.select(db.itineraryItems)..where((i) => i.id.equals(id))).getSingle();

  Widget wrap(
    Widget sheet, {
    List<ItineraryItem> items = const [],
    List<Override> extra = const [],
  }) => ProviderScope(
    overrides: [
      ...extra,
      ...currencyOverrides,
      repositoryProvider.overrideWithValue(repo),
      ...attachmentTestOverrides,
      sharedPreferencesProvider.overrideWithValue(prefs),
      // Every drift-backed stream the sheet touches is stubbed: the real
      // `.watch()` never resolves under fake-async, which hangs the test.
      transportModesProvider.overrideWith((ref) => Stream.value(modes)),
      itineraryProvider(1).overrideWith((ref) => Stream.value(items)),
      // The color an entry is drawn in on the map falls back to the trip's own
      // accent, so the form reads the trip — one more drift stream to stub.
      tripProvider(1).overrideWith(
        (ref) => Stream.value(
          Trip(
            id: 1,
            title: 'Trip',
            destination: '',
            colorValue: 0xFF00695C,
            coverHidden: false,
            photosCollapsed: false,
            createdAt: DateTime(2026),
            kind: TripKind.trip,
          ),
        ),
      ),
      // The line an entry followed is another drift stream, and the form now
      // reads one for the leg it is editing.
      itemTracksProvider.overrideWith((ref, itemId) => Stream.value(const [])),
      groupsProvider(1).overrideWith((ref) => Stream.value(const {})),
      // A routine's form draws a day *field* instead of a date picker, and
      // that reads the plan's days — another drift stream to stub out.
      alternativeSetsProvider(1).overrideWith((ref) => Stream.value(const {})),
      // The alternatives section asks whether the entry's run or option sits
      // inside a decision.
      alternativeBranchesProvider(
        1,
      ).overrideWith((ref) => Stream.value(const {})),
      costsForTripProvider(1).overrideWith(
        (ref) => Stream.value((
          byItem: const <int, List<Cost>>{},
          byGroup: const <int, List<Cost>>{},
          tripLevel: const <Cost>[],
        )),
      ),
    ],
    child: MaterialApp(
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: sheet)),
    ),
  );

  Future<void> save(WidgetTester tester) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final button = find.widgetWithText(FilledButton, l10n.save);
    await tester.ensureVisible(button);
    await tester.pump();
    await tester.tap(button);
    await tester.pumpAndSettle();
  }

  testWidgets('editing an imported leg keeps its stopovers and endpoint ids', (
    tester,
  ) async {
    final leg = await importedLeg();

    await tester.pumpWidget(
      wrap(
        ItemFormSheet(tripId: 1, kind: ItemKind.transport, existing: leg),
        items: [leg],
      ),
    );
    await tester.pump();
    await save(tester);

    final saved = await reread(leg.id);
    expect(saved.stopovers, stops);
    expect(saved.fromPlaceId, leg.fromPlaceId);
    expect(saved.toPlaceId, leg.toPlaceId);
    expect(saved.sourceTripId, leg.sourceTripId);
    expect(saved.fromTimeZone, 'Europe/Berlin');
    expect(saved.toTimeZone, 'Europe/Berlin');
    expect(saved.fromLat, leg.fromLat);
    expect(saved.toLon, leg.toLon);
    expect(saved.endDayOffset, leg.endDayOffset);
    // The plan and the notes the form does edit come back unchanged too.
    expect(saved.title, leg.title);
    expect(saved.startMinutes, 452);
    expect(saved.endMinutes, 468);
    expect(saved.notes, leg.notes);
  });

  testWidgets('an end put elsewhere takes the time zones with it', (
    tester,
  ) async {
    final leg = await importedLeg();
    await tester.pumpWidget(
      wrap(
        ItemFormSheet(tripId: 1, kind: ItemKind.transport, existing: leg),
        items: [leg],
      ),
    );
    await tester.pump();
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final clear = find.byTooltip(l10n.coordinatesClear).last;
    await tester.ensureVisible(clear);
    await tester.pump();
    await tester.tap(clear);
    await tester.pump();
    await save(tester);

    final saved = await reread(leg.id);
    expect(saved.toPlaceId, isNull);
    expect(saved.fromTimeZone, isNull);
    expect(saved.toTimeZone, isNull);
    expect(saved.stopovers, stops);
  });

  testWidgets('recording the delay leaves the stops it calls at alone', (
    tester,
  ) async {
    final leg = await importedLeg();

    await tester.pumpWidget(
      wrap(
        ItemFormSheet(tripId: 1, kind: ItemKind.transport, existing: leg),
        items: [leg],
      ),
    );
    await tester.pump();

    // The second time row is the actual pair; its "Departs" field opens on the
    // planned departure, so accepting the picker's default records a time.
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final departs = find.widgetWithText(InkWell, l10n.timeDeparts);
    expect(departs, findsNWidgets(2));
    await tester.ensureVisible(departs.last);
    await tester.pump();
    await tester.tap(departs.last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await save(tester);

    final saved = await reread(leg.id);
    expect(saved.actualStartMinutes, isNotNull);
    expect(saved.stopovers, stops);
    expect(saved.fromPlaceId, leg.fromPlaceId);
  });

  testWidgets('a group joined while the sheet was open survives the save', (
    tester,
  ) async {
    final leg = await importedLeg();
    // The snapshot the sheet opened on is loose; live data has it grouped, and
    // its stops refreshed by a live-times refresh in the meantime.
    final refreshed = encodeStopovers(const [
      Stopover(name: 'Tonndorf', minutes: 456, delayMinutes: 4),
      Stopover(name: 'Hasselbrook', minutes: 462, cancelled: true),
    ]);
    await db
        .into(db.itemGroups)
        .insert(
          ItemGroupsCompanion.insert(tripId: 1, label: const Value('Hinfahrt')),
        );
    await db.itineraryDao.setLiveTimes(
      leg.id,
      actualStart: 466,
      actualEnd: 480,
      stopovers: refreshed,
    );
    await (db.update(db.itineraryItems)..where((i) => i.id.equals(leg.id)))
        .write(const ItineraryItemsCompanion(groupId: Value(1)));
    final now = await reread(leg.id);

    await tester.pumpWidget(
      wrap(
        ItemFormSheet(tripId: 1, kind: ItemKind.transport, existing: leg),
        items: [now],
      ),
    );
    await tester.pump();
    await save(tester);

    final saved = await reread(leg.id);
    expect(saved.groupId, 1);
    expect(saved.stopovers, refreshed);
  });
  testWidgets('a leg in a run gets alternatives of its own inside the run', (
    tester,
  ) async {
    Future<ItineraryItem> lift(String title, int sortOrder) async => reread(
      await db.itineraryDao.addItem(
        ItineraryItemsCompanion.insert(
          tripId: 1,
          date: day,
          kind: ItemKind.transport,
          title: Value(title),
          sortOrder: Value(sortOrder),
        ),
      ),
    );
    final first = await lift('Lift', 0);
    final second = await lift('Red run', 1);
    final groupId = await db.groupDao.groupItems(first.id, second.id);

    await tester.pumpWidget(
      wrap(
        ItemFormSheet(
          tripId: 1,
          kind: ItemKind.transport,
          existing: await reread(second.id),
        ),
        items: [await reread(first.id), await reread(second.id)],
      ),
    );
    await tester.pump();

    // Both ways are offered: the whole run as an option, or this leg alone.
    expect(find.text('For the whole group'), findsOneWidget);
    final onlyThis = find.text('Only for this entry');
    await tester.ensureVisible(onlyThis);
    await tester.pump();
    await tester.tap(onlyThis);
    await tester.pumpAndSettle();

    final set = (await db.select(db.alternativeSets).get()).single;
    expect(set.groupId, groupId);
    expect((await reread(second.id)).alternativeId, isNotNull);
    expect((await reread(first.id)).groupId, groupId);
  });

  group('giving a leg typed in by hand its route', () {
    Future<ItineraryItem> leg({int? mode, String? routePlan}) async {
      final id = await db.itineraryDao.addItem(
        ItineraryItemsCompanion.insert(
          tripId: 1,
          date: day,
          kind: ItemKind.transport,
          mode: Value(mode),
          fromLocation: const Value('Hut'),
          toLocation: const Value('Summit'),
          routePlan: Value(routePlan),
        ),
      );
      return reread(id);
    }

    Future<void> open(WidgetTester tester, ItineraryItem leg) async {
      await tester.pumpWidget(
        wrap(
          ItemFormSheet(tripId: 1, kind: ItemKind.transport, existing: leg),
          items: [leg],
        ),
      );
      await tester.pump();
    }

    testWidgets('a walk, or a leg of no mode, offers the planner', (
      tester,
    ) async {
      await open(tester, await leg(mode: 1));
      expect(find.text('Plan route'), findsOneWidget);

      await open(tester, await leg());
      expect(find.text('Plan route'), findsOneWidget);
    });

    testWidgets('a train does not: the timetable is the search\'s', (
      tester,
    ) async {
      await open(tester, await leg(mode: 6));

      expect(find.text('Plan route'), findsNothing);
      expect(find.text('Search online'), findsOneWidget);
    });

    testWidgets('nor does a leg the planner already made', (tester) async {
      final plan = encodeRoutePlan(
        const RoutePlan(
          tour: 't1',
          profile: 'foot',
          waypoints: [
            RoutePlanPoint(lat: 47, lon: 11),
            RoutePlanPoint(lat: 47.1, lon: 11),
          ],
        ),
      );
      await open(tester, await leg(mode: 1, routePlan: plan));

      expect(find.text('Plan route'), findsNothing);
    });

    testWidgets('opens the planner on the entry, asking for its ends', (
      tester,
    ) async {
      final typed = await leg(mode: 1);
      await tester.pumpWidget(
        wrap(
          ItemFormSheet(tripId: 1, kind: ItemKind.transport, existing: typed),
          items: [typed],
          extra: [
            appVersionProvider.overrideWithValue('0.0.0-test'),
            noTerrainHeights,
            noRememberedPaces,
          ],
        ),
      );
      await tester.pump();
      // Typed a moment ago, and not saved by hand.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Notes (optional)'),
        'Bring water',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'From'),
        'Upper hut',
      );

      await tester.ensureVisible(find.text('Plan route'));
      await tester.pumpAndSettle();
      // The entry and the trip are read off the database on the real event
      // loop.
      await tester.runAsync(() async {
        await tester.tap(find.text('Plan route'));
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();

      // Its ends have no position: the map asks for them by their names, as
      // the form had them.
      expect(find.byType(RoutePlannerScreen), findsOneWidget);
      expect(find.text('Tap the map where Upper hut is.'), findsOneWidget);
      // What the form held was saved first, so the route keeps it.
      final row = (await tester.runAsync(() => reread(typed.id)))!;
      expect(row.notes, 'Bring water');
      expect(row.fromLocation, 'Upper hut');

      // Closed without saving, the form is still there.
      await tester.tap(find.byType(CloseButton));
      await tester.pumpAndSettle();
      expect(find.byType(RoutePlannerScreen), findsNothing);
      expect(find.text('Plan route'), findsOneWidget);
    });

    testWidgets('nor a new leg, which has no entry to keep yet', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(const ItemFormSheet(tripId: 1, kind: ItemKind.transport)),
      );
      await tester.pump();

      expect(find.text('Plan route'), findsNothing);
    });
  });

  group('replacing a leg with a searched connection', () {
    /// A leg typed in by hand: station names, no ids, nothing imported.
    Future<ItineraryItem> manualLeg({int? groupId}) async {
      final id = await db.itineraryDao.addItem(
        ItineraryItemsCompanion.insert(
          tripId: 1,
          date: day,
          kind: ItemKind.transport,
          groupId: Value(groupId),
          startMinutes: const Value(452),
          endMinutes: const Value(468),
          mode: const Value(6),
          fromLocation: const Value('Rahlstedt'),
          toLocation: const Value('Hamburg Hbf'),
        ),
      );
      return reread(id);
    }

    Future<void> open(WidgetTester tester, ItineraryItem leg) async {
      await tester.pumpWidget(
        wrap(
          ItemFormSheet(tripId: 1, kind: ItemKind.transport, existing: leg),
          items: [leg],
        ),
      );
      await tester.pump();
    }

    testWidgets('a leg on its own offers the search', (tester) async {
      // How a hand-entered leg becomes a real connection: the search opens on
      // the names it carries, and what is taken replaces it.
      await open(tester, await manualLeg());

      expect(find.text('Search online'), findsOneWidget);
    });

    testWidgets('a leg inside a run does not', (tester) async {
      // A grouped leg is one leg of a journey, and a journey is looked up whole
      // from the sheet on its label.
      await db
          .into(db.itemGroups)
          .insert(
            ItemGroupsCompanion.insert(
              tripId: 1,
              label: const Value('Hinfahrt'),
            ),
          );
      await open(tester, await manualLeg(groupId: 1));

      expect(find.text('Search online'), findsNothing);
    });

    testWidgets('a routine\'s leg is offered it too', (tester) async {
      // A routine's leg is re-routed the way one is added to a routine: the
      // search asks a real date and lays the answer back onto the plan day.
      await open(tester, await manualLeg());
      expect(find.text('Search online'), findsOneWidget);

      await tester.pumpWidget(
        wrap(
          ItemFormSheet(
            tripId: 1,
            kind: ItemKind.transport,
            existing: await manualLeg(),
            intoRoutine: true,
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Search online'), findsOneWidget);
    });

    testWidgets('a place is offered no timetable at all', (tester) async {
      final id = await db.itineraryDao.addItem(
        ItineraryItemsCompanion.insert(
          tripId: 1,
          date: day,
          kind: ItemKind.place,
          title: const Value('Museum'),
        ),
      );
      final place = await reread(id);
      await tester.pumpWidget(
        wrap(
          ItemFormSheet(tripId: 1, kind: ItemKind.place, existing: place),
          items: [place],
        ),
      );
      await tester.pump();

      expect(find.text('Search online'), findsNothing);
    });
  });

  group('where the search plans what it finds', () {
    /// The add-transport form as one of the two buttons opens it: the day's, or
    /// an option's.
    Future<void> openNewLeg(WidgetTester tester, {int? alternativeId}) async {
      await tester.pumpWidget(
        wrap(
          ItemFormSheet(
            tripId: 1,
            kind: ItemKind.transport,
            day: day,
            alternativeId: alternativeId,
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Search online'));
      await tester.pumpAndSettle();
    }

    int? searchSheetAlternativeId(WidgetTester tester) =>
        (tester
                    .widget<ConnectionSearchSheet>(
                      find.byType(ConnectionSearchSheet),
                    )
                    .destination
                as AddToDay)
            .alternativeId;

    testWidgets('opened from an option, into that option', (tester) async {
      // The option this form was reached from, carried through to the import —
      // a connection is not a different kind of entry from a hand-written leg,
      // so it lands where the same button plans one. Without this the run was
      // appended to the day *behind* the decision.
      await openNewLeg(tester, alternativeId: 5);

      expect(searchSheetAlternativeId(tester), 5);
    });

    testWidgets('opened from a day, onto the day', (tester) async {
      await openNewLeg(tester);

      expect(searchSheetAlternativeId(tester), isNull);
    });
  });

  group('what the search opens on', () {
    // A tall surface, as the other search tests use: the form with a name
    // standing in a field is taller than the default test window's sheet.
    setUp(() {
      final view =
          TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.physicalSize = const Size(1000, 2400);
      view.devicePixelRatio = 1;
      addTearDown(view.reset);
    });

    Future<void> type(WidgetTester tester, String label, String text) =>
        tester.enterText(find.widgetWithText(TextFormField, label), text);

    Future<void> searchOnline(WidgetTester tester) async {
      final button = find.text('Search online');
      await tester.ensureVisible(button);
      await tester.tap(button);
      await tester.pumpAndSettle();
    }

    SearchSeed seedOf(WidgetTester tester) => tester
        .widget<ConnectionSearchSheet>(find.byType(ConnectionSearchSheet))
        .seed!;

    Finder inSearch(Finder finder) => find.descendant(
      of: find.byType(ConnectionSearchSheet),
      matching: finder,
    );

    testWidgets('a new leg hands over the names typed into it', (tester) async {
      // Typing the stations and then asking for a timetable is the ordinary way
      // in; the search used to open empty and have them typed again.
      await tester.pumpWidget(
        wrap(ItemFormSheet(tripId: 1, kind: ItemKind.transport, day: day)),
      );
      await tester.pump();
      await type(tester, 'From', 'Rahlstedt');
      await type(tester, 'To', 'Hamburg Hbf');
      await searchOnline(tester);

      // Names, not places: the picker opens on them, and the station is still
      // the user's to choose.
      final seed = seedOf(tester);
      expect(seed.from, isNull);
      expect(seed.fromHint, 'Rahlstedt');
      expect(seed.toHint, 'Hamburg Hbf');
      expect(inSearch(find.text('Rahlstedt')), findsOneWidget);
      expect(inSearch(find.text('Hamburg Hbf')), findsOneWidget);
    });

    testWidgets('an edited leg is searched as the form shows it, unsaved', (
      tester,
    ) async {
      final leg = await importedLeg();
      await tester.pumpWidget(
        wrap(
          ItemFormSheet(tripId: 1, kind: ItemKind.transport, existing: leg),
          items: [leg],
        ),
      );
      await tester.pump();
      await type(tester, 'To', 'Hauptbahnhof');
      await searchOnline(tester);

      final sheet = tester.widget<ConnectionSearchSheet>(
        find.byType(ConnectionSearchSheet),
      );
      expect(sheet.destination, isA<ReplaceRun>());
      final seed = sheet.seed!;
      // The ids the leg was found by still describe its ends, so both are
      // searchable at once; the label is the one just typed.
      expect(seed.from?.queryId, 'de-DELFI_de:02000:81501:1:2');
      expect(seed.to?.queryId, 'de-DELFI_de:02000:10951:1:6');
      expect(seed.to?.name, 'Hauptbahnhof');
      expect(seed.departMinutes, 452);
    });

    testWidgets('a hand-entered leg offers its unsaved names', (tester) async {
      final id = await db.itineraryDao.addItem(
        ItineraryItemsCompanion.insert(
          tripId: 1,
          date: day,
          kind: ItemKind.transport,
          fromLocation: const Value('Rahlstedt'),
          toLocation: const Value('Hamburg Hbf'),
        ),
      );
      final leg = await reread(id);
      await tester.pumpWidget(
        wrap(
          ItemFormSheet(tripId: 1, kind: ItemKind.transport, existing: leg),
          items: [leg],
        ),
      );
      await tester.pump();
      await type(tester, 'From', 'Bargteheide');
      await searchOnline(tester);

      expect(seedOf(tester).fromHint, 'Bargteheide');
      expect(seedOf(tester).toHint, 'Hamburg Hbf');
    });

    testWidgets('a new leg with no time departs where the day leaves off', (
      tester,
    ) async {
      await tester.pumpWidget(
        wrap(
          ItemFormSheet(
            tripId: 1,
            kind: ItemKind.transport,
            day: day,
            latestTime: 14 * 60 + 30,
          ),
        ),
      );
      await tester.pump();
      await type(tester, 'From', 'Rahlstedt');
      await searchOnline(tester);

      expect(seedOf(tester).departMinutes, 14 * 60 + 30);
    });
  });

  group('where a new entry\'s times are picked from', () {
    const latest = TimeOfDay(hour: 14, minute: 30);

    setUp(() {
      final view =
          TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
      view.physicalSize = const Size(1000, 2400);
      view.devicePixelRatio = 1;
      addTearDown(view.reset);
    });

    Future<void> open(WidgetTester tester, {ItineraryItem? existing}) async {
      await tester.pumpWidget(
        wrap(
          ItemFormSheet(
            tripId: 1,
            kind: ItemKind.transport,
            day: day,
            existing: existing,
            latestTime: latest.hour * 60 + latest.minute,
          ),
          items: [?existing],
        ),
      );
      await tester.pump();
    }

    /// Opens the picker of the [index]th empty time field (planned start,
    /// planned end, actual start, actual end) and reads what it opens on.
    Future<TimeOfDay> pickerOpensOn(WidgetTester tester, int index) async {
      final field = find.text('Set time').at(index);
      await tester.ensureVisible(field);
      await tester.tap(field);
      await tester.pumpAndSettle();
      final initial = tester
          .widget<TimePickerDialog>(find.byType(TimePickerDialog))
          .initialTime;
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      return initial;
    }

    testWidgets('a planned time goes on from the day\'s last time', (
      tester,
    ) async {
      await open(tester);

      expect(await pickerOpensOn(tester, 0), latest);
      expect(await pickerOpensOn(tester, 1), latest);
    });

    testWidgets('an actual time with no plan opens on the current time', (
      tester,
    ) async {
      await open(tester);

      final before = TimeOfDay.now();
      final initial = await pickerOpensOn(tester, 2);
      expect(initial, anyOf(before, TimeOfDay.now()));
    });

    testWidgets('an edited entry does not take the day\'s last time', (
      tester,
    ) async {
      final id = await db.itineraryDao.addItem(
        ItineraryItemsCompanion.insert(
          tripId: 1,
          date: day,
          kind: ItemKind.transport,
        ),
      );
      await open(tester, existing: await reread(id));

      final before = TimeOfDay.now();
      final initial = await pickerOpensOn(tester, 0);
      expect(initial, anyOf(before, TimeOfDay.now()));
    });
  });

  group('the day an entry ends on', () {
    Future<ItineraryItem> handLeg({
      int start = 22 * 60 + 14,
      int end = 7 * 60 + 12,
      int endDayOffset = 0,
      String? fromTimeZone,
      String? toTimeZone,
    }) async {
      final id = await db.itineraryDao.addItem(
        ItineraryItemsCompanion.insert(
          tripId: 1,
          date: day,
          kind: ItemKind.transport,
          mode: const Value(6),
          fromLocation: const Value('Hamburg'),
          toLocation: const Value('Vienna'),
          startMinutes: Value(start),
          endMinutes: Value(end),
          endDayOffset: Value(endDayOffset),
          fromTimeZone: Value(fromTimeZone),
          toTimeZone: Value(toTimeZone),
        ),
      );
      return reread(id);
    }

    Future<void> open(WidgetTester tester, ItineraryItem leg) async {
      await tester.pumpWidget(
        wrap(
          ItemFormSheet(tripId: 1, kind: ItemKind.transport, existing: leg),
          items: [leg],
        ),
      );
      await tester.pump();
    }

    Future<void> tapTooltip(WidgetTester tester, String tooltip) async {
      final button = find.byTooltip(tooltip);
      await tester.ensureVisible(button);
      await tester.pump();
      await tester.tap(button);
      await tester.pump();
    }

    testWidgets('says the day, and the date beside it', (tester) async {
      await open(tester, await handLeg(endDayOffset: 1));

      expect(find.text('Arrives'), findsWidgets);
      expect(find.text('Next day · Tue, Aug 4'), findsOneWidget);
    });

    testWidgets('a journey can be given more nights than one', (tester) async {
      final leg = await handLeg(endDayOffset: 1);
      await open(tester, leg);

      await tapTooltip(tester, 'One day later');
      expect(find.text('2 days later · Wed, Aug 5'), findsOneWidget);
      await save(tester);

      expect((await reread(leg.id)).endDayOffset, 2);
    });

    testWidgets('an arrival by an earlier clock is saved as it is', (
      tester,
    ) async {
      final leg = await handLeg(
        start: 8 * 60,
        end: 7 * 60 + 55,
        fromTimeZone: 'Europe/Helsinki',
        toTimeZone: 'Europe/Stockholm',
      );
      await open(tester, leg);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Vienna'),
        'Arlanda',
      );
      await tester.pumpAndSettle();
      await save(tester);

      final saved = await reread(leg.id);
      expect(saved.toLocation, 'Arlanda');
      expect(saved.endDayOffset, 0);
      expect(saved.endMinutes, 7 * 60 + 55);
    });

    testWidgets('a flight over the date line can arrive the day before', (
      tester,
    ) async {
      final leg = await handLeg(
        start: 60,
        end: 11 * 60,
        fromTimeZone: 'Pacific/Auckland',
        toTimeZone: 'Pacific/Honolulu',
      );
      await open(tester, leg);

      await tapTooltip(tester, 'One day earlier');
      expect(find.text('Previous day · Sun, Aug 2'), findsOneWidget);
      await save(tester);
      expect((await reread(leg.id)).endDayOffset, -1);
    });

    group('time zones', () {
      const hint = 'Different time zone at the destination?';

      Future<void> tapText(WidgetTester tester, String text) async {
        await tester.ensureVisible(find.text(text).last);
        await tester.pump();
        await tester.tap(find.text(text).last);
        await tester.pumpAndSettle();
      }

      /// Types [query] into the open zone search and takes [city].
      Future<void> pickZone(
        WidgetTester tester,
        String query,
        String city,
      ) async {
        await tester.enterText(
          find.widgetWithText(TextField, 'City or country'),
          query,
        );
        await tester.pump();
        await tester.tap(find.widgetWithText(ListTile, city).first);
        await tester.pumpAndSettle();
      }

      Future<void> pickTime(
        WidgetTester tester,
        String shown,
        int hour,
        int minute,
      ) async {
        await tapText(tester, shown);
        await tester.tap(find.byIcon(Icons.keyboard_outlined));
        await tester.pumpAndSettle();
        final fields = find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        );
        await tester.enterText(fields.at(0), '$hour');
        await tester.enterText(fields.at(1), '$minute');
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
      }

      testWidgets('explain an arrival before the departure', (tester) async {
        final leg = await handLeg(start: 8 * 60, end: 10 * 60);
        await open(tester, leg);
        expect(find.text('Planned · 2h'), findsOneWidget);
        expect(find.text(hint), findsNothing);

        await pickTime(tester, '10:00', 7, 55);
        expect(find.text('Next day · Tue, Aug 4'), findsOneWidget);
        expect(find.text('Planned · 23h 55m'), findsOneWidget);

        await tapTooltip(tester, 'Time zones');
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(ListTile, 'Departs · UTC+02:00'));
        await tester.pumpAndSettle();
        await pickZone(tester, 'finl', 'Helsinki');
        await tester.tap(find.widgetWithText(ListTile, 'Arrives · UTC+02:00'));
        await tester.pumpAndSettle();
        await pickZone(tester, 'stock', 'Stockholm');
        expect(find.text('08:00 – 07:55 · 55m'), findsOneWidget);
        await tapText(tester, 'Apply');

        // The next day was the form's own guess, so it goes with its reason.
        expect(find.text('Same day'), findsOneWidget);
        expect(find.text('Planned · 55m'), findsOneWidget);
        expect(find.textContaining('(\u22121h)'), findsOneWidget);
        expect(find.text(hint), findsNothing);
        await save(tester);

        final saved = await reread(leg.id);
        expect(saved.fromTimeZone, 'Europe/Helsinki');
        expect(saved.toTimeZone, 'Europe/Stockholm');
        expect(saved.startMinutes, 8 * 60);
        expect(saved.endMinutes, 7 * 60 + 55);
        expect(saved.endDayOffset, 0);
      }, skip: DateTime(2026, 8, 3).timeZoneOffset.inHours != 2);

      testWidgets('a day the user set stays', (tester) async {
        final leg = await handLeg(
          start: 8 * 60,
          end: 7 * 60 + 55,
          endDayOffset: 1,
          fromTimeZone: 'Europe/Helsinki',
          toTimeZone: 'Europe/Stockholm',
        );
        await open(tester, leg);
        expect(find.text('Planned · 24h 55m'), findsOneWidget);

        await tapTooltip(tester, 'Remove time zones');
        expect(find.text('Planned · 23h 55m'), findsOneWidget);
        await save(tester);

        final saved = await reread(leg.id);
        expect(saved.fromTimeZone, isNull);
        expect(saved.toTimeZone, isNull);
        expect(saved.endDayOffset, 1);
      });

      testWidgets('removed, they leave no arrival before the departure', (
        tester,
      ) async {
        final leg = await handLeg(
          start: 8 * 60,
          end: 7 * 60 + 55,
          fromTimeZone: 'Europe/Helsinki',
          toTimeZone: 'Europe/Stockholm',
        );
        await open(tester, leg);
        await tapTooltip(tester, 'Remove time zones');
        expect(find.text('Next day · Tue, Aug 4'), findsOneWidget);
      });

      testWidgets('are left alone by a look at them', (tester) async {
        final leg = await handLeg(
          start: 8 * 60,
          end: 10 * 60,
          fromTimeZone: 'Europe/Berlin',
          toTimeZone: 'Europe/Berlin',
        );
        await open(tester, leg);
        // One clock at both ends is nothing to mention.
        expect(find.byTooltip('Remove time zones'), findsNothing);

        await tapTooltip(tester, 'Time zones');
        await tester.pumpAndSettle();
        // The leg's own name for the end, not the zone's city.
        expect(find.widgetWithText(ListTile, 'Vienna'), findsOneWidget);
        expect(find.text('Berlin'), findsNothing);
        await tapText(tester, 'Apply');
        await save(tester);
        expect((await reread(leg.id)).toTimeZone, 'Europe/Berlin');
      });

      testWidgets('a flight is asked about while its times are changed', (
        tester,
      ) async {
        final leg = (await handLeg(
          start: 8 * 60,
          end: 10 * 60,
        )).copyWith(mode: const Value(7));
        await open(tester, leg);
        await tester.pump();
        expect(find.text(hint), findsNothing);

        await pickTime(tester, '10:00', 11, 0);
        expect(find.text(hint), findsOneWidget);

        // The question leads to the destination first, then to both ends.
        await tapText(tester, hint);
        expect(find.text('Time zone at the destination'), findsOneWidget);
        await pickZone(tester, 'united k', 'London');
        expect(find.text('Time zones'), findsOneWidget);
        expect(find.widgetWithText(ListTile, 'London'), findsOneWidget);
        await tapText(tester, 'Cancel');
        expect(find.text(hint), findsOneWidget);
      });

      testWidgets('a new leg sets off from where the last one arrived', (
        tester,
      ) async {
        final last = await handLeg(
          start: 8 * 60,
          end: 9 * 60,
          fromTimeZone: 'Europe/London',
          toTimeZone: 'America/New_York',
        );
        await tester.pumpWidget(
          wrap(
            ItemFormSheet(tripId: 1, kind: ItemKind.transport, day: day),
            items: [last],
          ),
        );
        await tester.pump();
        await tapTooltip(tester, 'Time zones');
        await tester.pumpAndSettle();
        expect(find.text('Departs · UTC\u221204:00'), findsOneWidget);
        await tester.tap(find.text('Arrives · UTC\u221204:00'));
        await tester.pumpAndSettle();
        expect(find.text('Already used'), findsOneWidget);
        await pickZone(tester, 'chicago', 'Chicago');
        await tapText(tester, 'Apply');
        expect(find.text('New York → Chicago (\u22121h)'), findsOneWidget);
        await tapText(tester, 'Add');

        final added = (await repo.itemsFor(1)).last;
        expect(added.fromTimeZone, 'America/New_York');
        expect(added.toTimeZone, 'America/Chicago');
      });

      testWidgets('a place has none', (tester) async {
        await tester.pumpWidget(
          wrap(ItemFormSheet(tripId: 1, kind: ItemKind.place, day: day)),
        );
        await tester.pump();
        expect(find.byTooltip('Time zones'), findsNothing);
      });
    });

    testWidgets('an end before its start on the same day is refused', (
      tester,
    ) async {
      final leg = await handLeg(endDayOffset: 1);
      await open(tester, leg);

      await tapTooltip(tester, 'One day earlier');
      expect(find.text('Same day'), findsOneWidget);
      await save(tester);

      // Not written, and said where it is corrected.
      expect(
        find.text('The end is before the start. Is it on a later day?'),
        findsOneWidget,
      );
      expect((await reread(leg.id)).endDayOffset, 1);

      await tapTooltip(tester, 'One day later');
      expect(
        find.text('The end is before the start. Is it on a later day?'),
        findsNothing,
      );
      await save(tester);
      expect((await reread(leg.id)).endDayOffset, 1);
    });

    testWidgets('picking an end before the start suggests the next day', (
      tester,
    ) async {
      final leg = await handLeg(start: 9 * 60, end: 10 * 60);
      await open(tester, leg);
      expect(find.text('Same day'), findsOneWidget);

      // Change the planned arrival to 07:12 through the time picker's
      // keyboard entry.
      final arrives = find.text('10:00');
      await tester.ensureVisible(arrives);
      await tester.pump();
      await tester.tap(arrives);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.keyboard_outlined));
      await tester.pumpAndSettle();
      final fields = find.descendant(
        of: find.byType(Dialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.at(0), '7');
      await tester.enterText(fields.at(1), '12');
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      // 09:00 to 07:12 has no reading on one day; the next one is offered,
      // visibly.
      expect(find.text('Next day · Tue, Aug 4'), findsOneWidget);
      await save(tester);

      final saved = await reread(leg.id);
      expect(saved.endMinutes, 7 * 60 + 12);
      expect(saved.endDayOffset, 1);
    });

    testWidgets('a plan filled in after a recording starts from it', (
      tester,
    ) async {
      // What an imported recording leaves on a leg planned without times: the
      // actual pair, and nothing planned. Accepting the pickers' defaults
      // copies it over rather than writing the time the form was opened at.
      final id = await db.itineraryDao.addItem(
        ItineraryItemsCompanion.insert(
          tripId: 1,
          date: day,
          kind: ItemKind.transport,
          mode: const Value(1),
          fromLocation: const Value('Hotel'),
          toLocation: const Value('Hotel'),
          actualStartMinutes: const Value(18 * 60 + 5),
          actualEndMinutes: const Value(19 * 60 + 20),
        ),
      );
      await open(tester, await reread(id));

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      for (final label in [l10n.timeDeparts, l10n.timeArrives]) {
        // The first of each pair is the planned row.
        final field = find.widgetWithText(InkWell, label).first;
        await tester.ensureVisible(field);
        await tester.pump();
        await tester.tap(field);
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
      }
      await save(tester);

      final saved = await reread(id);
      expect(saved.startMinutes, 18 * 60 + 5);
      expect(saved.endMinutes, 19 * 60 + 20);
      expect(saved.endDayOffset, 0);
    });

    testWidgets('a plan copied from a recording past midnight keeps its day', (
      tester,
    ) async {
      final id = await db.itineraryDao.addItem(
        ItineraryItemsCompanion.insert(
          tripId: 1,
          date: day,
          kind: ItemKind.transport,
          mode: const Value(1),
          fromLocation: const Value('Hotel'),
          toLocation: const Value('Hotel'),
          actualStartMinutes: const Value(23 * 60 + 40),
          actualEndMinutes: const Value(25),
          endDayOffset: const Value(1),
        ),
      );
      await open(tester, await reread(id));

      final l10n = await AppLocalizations.delegate.load(const Locale('en'));
      for (final label in [l10n.timeDeparts, l10n.timeArrives]) {
        final field = find.widgetWithText(InkWell, label).first;
        await tester.ensureVisible(field);
        await tester.pump();
        await tester.tap(field);
        await tester.pumpAndSettle();
        await tester.tap(find.text('OK'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Next day · Tue, Aug 4'), findsOneWidget);
      await save(tester);

      final saved = await reread(id);
      expect(saved.startMinutes, 23 * 60 + 40);
      expect(saved.endMinutes, 25);
      expect(saved.endDayOffset, 1);
    });

    testWidgets('clearing the end takes its day with it', (tester) async {
      final leg = await handLeg(endDayOffset: 1);
      await open(tester, leg);

      // The planned arrival's clear button: the second of the planned row.
      final clear = find.byIcon(Icons.clear).at(1);
      await tester.ensureVisible(clear);
      await tester.pump();
      await tester.tap(clear);
      await tester.pump();
      await save(tester);

      final saved = await reread(leg.id);
      expect(saved.endMinutes, isNull);
      expect(saved.endDayOffset, 0);
    });
  });

  group('an entry the route planner made', () {
    final plan = encodeRoutePlan(
      const RoutePlan(
        tour: 't1',
        profile: 'foot',
        waypoints: [
          RoutePlanPoint(lat: 47.4, lon: 11, name: 'Car park'),
          RoutePlanPoint(lat: 47.45, lon: 11.05, name: 'Summit'),
        ],
        seconds: 4800,
        meters: 5000,
      ),
    );

    Future<ItineraryItem> plannedLeg() async {
      final id = await db.itineraryDao.addItem(
        ItineraryItemsCompanion.insert(
          tripId: 1,
          date: day,
          kind: ItemKind.transport,
          mode: const Value(1),
          fromLocation: const Value('Car park'),
          toLocation: const Value('Summit'),
          fromLat: const Value(47.4),
          fromLon: const Value(11),
          toLat: const Value(47.45),
          toLon: const Value(11.05),
          routePlan: Value(plan),
        ),
      );
      await repo.addTracks(id, [
        (
          points: const [
            LatLng(47.4, 11),
            LatLng(47.42, 11.03),
            LatLng(47.45, 11.05),
          ],
          name: null,
        ),
      ]);
      await (db.update(db.tracks)..where((t) => t.itemId.equals(id))).write(
        const TracksCompanion(source: Value(TrackSource.routed)),
      );
      return reread(id);
    }

    testWidgets('keeps its route plan through an edit in the form', (
      tester,
    ) async {
      final leg = await plannedLeg();

      await tester.pumpWidget(
        wrap(
          ItemFormSheet(tripId: 1, kind: ItemKind.transport, existing: leg),
          items: [leg],
        ),
      );
      await tester.pump();
      await save(tester);

      expect((await reread(leg.id)).routePlan, plan);
    });

    testWidgets('is saved without a name at either end', (tester) async {
      // The planner names an end only when its point was given a name.
      final id = await db.itineraryDao.addItem(
        ItineraryItemsCompanion.insert(
          tripId: 1,
          date: day,
          kind: ItemKind.transport,
          mode: const Value(1),
          fromLat: const Value(47.4),
          fromLon: const Value(11),
          toLat: const Value(47.45),
          toLon: const Value(11.05),
          routePlan: Value(plan),
        ),
      );
      final leg = await reread(id);
      final l10n = await AppLocalizations.delegate.load(const Locale('en'));

      await tester.pumpWidget(
        wrap(
          ItemFormSheet(tripId: 1, kind: ItemKind.transport, existing: leg),
          items: [leg],
        ),
      );
      await tester.pump();
      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.notesOptional),
        'Steep at the end',
      );
      // A focused field scrolls itself back into view on the next frame.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await save(tester);

      final saved = await reread(id);
      expect(saved.notes, 'Steep at the end');
      expect(saved.fromLocation, isNull);
      expect(saved.toLocation, isNull);
    });
  });

  group('a new entry', () {
    Future<AppLocalizations> open(
      WidgetTester tester, {
      ItemKind kind = ItemKind.place,
      int? alternativeId,
      List<Override> extra = const [],
    }) async {
      await tester.pumpWidget(
        wrap(
          ItemFormSheet(
            tripId: 1,
            kind: kind,
            day: day,
            alternativeId: alternativeId,
          ),
          extra: extra,
        ),
      );
      await tester.pump();
      return AppLocalizations.delegate.load(const Locale('en'));
    }

    /// Taps [button] on the real event loop: what it starts reads the
    /// database after writing to it, which fake-async never lets finish.
    Future<void> tapButton(WidgetTester tester, Finder button) async {
      // A focused field scrolls itself back into view on the next frame.
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pump();
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(button);
        await Future<void>.delayed(const Duration(milliseconds: 100));
      });
      await tester.pumpAndSettle();
    }

    Future<List<ItineraryItem>> allItems(WidgetTester tester) async =>
        (await tester.runAsync(() => db.select(db.itineraryItems).get()))!;

    testWidgets('offers what hangs off an entry, but not grouping', (
      tester,
    ) async {
      final l10n = await open(tester);

      expect(find.text(l10n.planAlternatives), findsOneWidget);
      expect(find.text(l10n.addCost), findsOneWidget);
      expect(find.text(l10n.attachmentsAddPhoto), findsOneWidget);
      expect(find.text(l10n.attachmentsTakePhoto), findsOneWidget);
      expect(find.text(l10n.attachmentsAddFile), findsOneWidget);
      expect(find.text(l10n.grouping), findsNothing);
      expect(find.text(l10n.moveOrCopy), findsNothing);
    });

    testWidgets('is added by the first of them, and stays open to edit', (
      tester,
    ) async {
      final l10n = await open(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.fieldPlace),
        'Rathaus',
      );
      await tapButton(tester, find.text(l10n.planAlternatives));

      final added = await allItems(tester);
      expect(added, hasLength(1));
      expect(added.single.location, 'Rathaus');
      // The act ran on the entry it added: it is now one side of a decision.
      expect(added.single.alternativeId, isNotNull);
      // The form is the entry's edit form now.
      expect(find.text(l10n.editPlace), findsOneWidget);
      expect(find.widgetWithText(FilledButton, l10n.save), findsOneWidget);
      expect(find.byTooltip(l10n.delete), findsOneWidget);

      // Saving writes to that entry rather than adding a second one.
      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.notesOptional),
        'Ticket am Eingang',
      );
      await tapButton(tester, find.widgetWithText(FilledButton, l10n.save));
      final saved = await allItems(tester);
      expect(saved, hasLength(1));
      expect(saved.single.notes, 'Ticket am Eingang');
      expect(saved.single.alternativeId, added.single.alternativeId);
    });

    testWidgets('a place needs no name', (tester) async {
      final l10n = await open(tester);
      await tapButton(tester, find.widgetWithText(FilledButton, l10n.add));

      final added = (await allItems(tester)).single;
      expect(added.kind, ItemKind.place);
      expect(added.location, isNull);
      expect(added.title, isNull);
    });

    testWidgets('a leg needs neither end named', (tester) async {
      final l10n = await open(tester, kind: ItemKind.transport);
      await tapButton(tester, find.widgetWithText(FilledButton, l10n.add));

      final added = (await allItems(tester)).single;
      expect(added.kind, ItemKind.transport);
      expect(added.fromLocation, isNull);
      expect(added.toLocation, isNull);
    });

    testWidgets('opens the expense form on the entry it added', (tester) async {
      final l10n = await open(
        tester,
        extra: [
          reasonsProvider.overrideWith((ref) => Stream.value(const [])),
          reasonRowsProvider.overrideWith((ref) => Stream.value(const [])),
          peopleProvider.overrideWith((ref) => Stream.value(const [])),
          mePersonProvider.overrideWith((ref) => Stream.value(null)),
        ],
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.fieldPlace),
        'Rathaus',
      );
      await tapButton(tester, find.text(l10n.addCost));

      final added = (await allItems(tester)).single;
      final costForm = tester.widget<CostFormSheet>(find.byType(CostFormSheet));
      expect(costForm.itemId, added.id);
    });

    testWidgets('keeps the entry it added when the chooser is dismissed', (
      tester,
    ) async {
      final picker = _DismissedFilePicker();
      final previous = FilePickerPlatform.instance;
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = previous);

      final l10n = await open(tester);
      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.fieldPlace),
        'Rathaus',
      );
      await tapButton(tester, find.text(l10n.attachmentsAddFile));

      expect(picker.asked, 1);
      expect(await allItems(tester), hasLength(1));
      expect(find.text(l10n.editPlace), findsOneWidget);
    });

    testWidgets('a new leg imports its track into the leg it added', (
      tester,
    ) async {
      final picker = _DismissedFilePicker();
      final previous = FilePickerPlatform.instance;
      FilePickerPlatform.instance = picker;
      addTearDown(() => FilePickerPlatform.instance = previous);

      final l10n = await open(tester, kind: ItemKind.transport);
      await tester.enterText(
        find.widgetWithText(TextFormField, l10n.fieldTo),
        'Hamburg Hbf',
      );
      await tapButton(tester, find.text(l10n.trackImport));

      expect(picker.asked, 1);
      final added = (await allItems(tester)).single;
      expect(added.toLocation, 'Hamburg Hbf');
      expect(find.text(l10n.editTransport), findsOneWidget);
    });

    testWidgets('planned inside an option offers no second decision', (
      tester,
    ) async {
      final l10n = await open(tester, alternativeId: 1);

      expect(find.text(l10n.planAlternatives), findsNothing);
      expect(find.text(l10n.addCost), findsOneWidget);
    });
  });
}

/// A chooser the user closes without picking anything, counting how often it
/// was opened.
class _DismissedFilePicker extends FilePickerPlatform
    with MockPlatformInterfaceMixin {
  int asked = 0;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    asked++;
    return const [];
  }

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    asked++;
    return null;
  }
}
