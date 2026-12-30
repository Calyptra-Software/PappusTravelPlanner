import 'dart:convert';
import 'dart:io';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:travelplanner/core/providers.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/data/database/track_points.dart';
import 'package:travelplanner/features/attachments/attachment_flow.dart';
import 'package:travelplanner/features/itinerary/application/itinerary_providers.dart';
import 'package:travelplanner/features/map/widgets/track_field.dart';
import 'package:travelplanner/l10n/app_localizations.dart';
import 'package:xml/xml.dart';

/// What the item form says about the lines an entry followed.
///
/// One row per stored line, because an entry carries several routinely — a
/// recording that stopped and started again, a second import, a route the
/// search computed — and each of them is a thing the user may want to keep or
/// throw away on its own. Drift's `.watch()` never resolves under fake-async, so
/// the stream is stubbed.
void main() {
  const itemId = 7;

  /// A line running [north] degrees north — a hundredth is about 1.1 km, which
  /// is what gives two rows under one name different lengths.
  Track track(
    int id, {
    String? name,
    double north = 0.01,
    TrackSource source = TrackSource.imported,
    TrackDisplay display = TrackDisplay.auto,
  }) => Track(
    id: id,
    itemId: itemId,
    source: source,
    name: name,
    points: encodeTrackPoints([
      const LatLng(53.55, 9.99),
      LatLng(53.55 + north, 9.99),
    ]),
    display: display,
    sortOrder: id,
  );

  Future<void> pump(
    WidgetTester tester,
    List<Track> tracks, {
    LatLng? from,
    LatLng? to,
    TrackDisplay chordDisplay = TrackDisplay.auto,
    ValueChanged<TrackDisplay>? onSetChordDisplay,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          itemTracksProvider(
            itemId,
          ).overrideWith((ref) => Stream.value(tracks)),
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
            body: TrackField(
              itemId: itemId,
              tripId: 1,
              from: from,
              to: to,
              chordDisplay: chordDisplay,
              onSetChordDisplay: onSetChordDisplay,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('with no line and no ends it says the map draws nothing', (
    tester,
  ) async {
    await pump(tester, const []);

    expect(
      find.text(
        'None — a leg is drawn once both of its ends have coordinates.',
      ),
      findsOneWidget,
    );
    expect(find.text('Import GPX…'), findsOneWidget);
    // Nothing to remove, either one at a time or all at once.
    expect(find.byIcon(Icons.close), findsNothing);
    expect(find.text('Remove all'), findsNothing);
    // And nothing to hand to another app.
    expect(find.text('Open in another app…'), findsNothing);
  });

  testWidgets('a line reads as its name, where it came from and how far', (
    tester,
  ) async {
    await pump(tester, [track(1, name: 'To the station')]);

    expect(find.text('To the station · Imported · 1.1 km'), findsOneWidget);
    // Its own remove button, and no "all" — with one line that would be the
    // same act under a second name.
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(find.text('Remove all'), findsNothing);
  });

  testWidgets('a recording that stopped and resumed reads as two lines', (
    tester,
  ) async {
    // The name is the same on both rows, so the length is what tells them
    // apart — which is the whole reason it is printed.
    await pump(tester, [
      track(1, name: 'Morning walk'),
      track(2, name: 'Morning walk', north: 0.03),
    ]);

    expect(find.text('Morning walk · Imported · 1.1 km'), findsOneWidget);
    expect(find.text('Morning walk · Imported · 3.3 km'), findsOneWidget);
    expect(find.text('2 lines'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsNWidgets(2));
    expect(find.text('Remove all'), findsOneWidget);
  });

  testWidgets('a nameless line is not given a made-up name', (tester) async {
    await pump(tester, [track(1)]);

    expect(find.text('Imported · 1.1 km'), findsOneWidget);
  });

  testWidgets('a computed route says that it is one', (tester) async {
    // The map draws it dashed; here it reads differently for the same reason.
    await pump(tester, [track(1, source: TrackSource.routed)]);

    expect(find.text('Computed route · 1.1 km'), findsOneWidget);
    expect(find.byIcon(Icons.alt_route), findsOneWidget);
  });

  testWidgets('a line the map cannot draw is listed, so it can be removed', (
    tester,
  ) async {
    await pump(tester, [
      Track(
        id: 1,
        itemId: itemId,
        source: TrackSource.imported,
        name: null,
        points: 'not a polyline at all ~~~',
        display: TrackDisplay.auto,
        sortOrder: 1,
      ),
    ]);

    expect(find.text('Imported · Nothing to draw'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);
  });

  group('whether the map draws a line', () {
    testWidgets('each row says whether its line is on the map', (tester) async {
      // The default: the recording is drawn, the route the router proposed is
      // not — and the list says which, from the same rule the map reads.
      await pump(tester, [
        track(1, source: TrackSource.routed),
        track(2, name: 'Morning walk'),
      ]);

      expect(find.byIcon(Icons.visibility), findsOneWidget);
      expect(find.byIcon(Icons.visibility_off), findsOneWidget);
    });

    testWidgets('a hidden line is still listed, and says it is off', (
      tester,
    ) async {
      // Hiding is not deleting: the row is there to be read and switched back
      // on, which is the whole difference.
      await pump(tester, [
        track(1, name: 'Tunnel', display: TrackDisplay.hidden),
      ]);

      expect(find.text('Tunnel · Imported · 1.1 km'), findsOneWidget);
      expect(find.byIcon(Icons.visibility_off), findsOneWidget);
    });
  });

  group('the straight line between the ends', () {
    const hamburg = LatLng(53.55, 9.99);
    const north = LatLng(53.56, 9.99);

    testWidgets('is listed once both ends are placed, and drawn', (
      tester,
    ) async {
      await pump(tester, const [], from: hamburg, to: north);

      expect(find.text('Straight line · 1.1 km'), findsOneWidget);
      // Its own row says what the map draws, so "none" would contradict it.
      expect(find.textContaining('None'), findsNothing);
    });

    testWidgets('is not listed with one end missing', (tester) async {
      await pump(tester, const [], from: hamburg);

      expect(find.textContaining('Straight line'), findsNothing);
    });

    testWidgets('is off while a stored line is drawn instead', (tester) async {
      await pump(
        tester,
        [track(1)],
        from: hamburg,
        to: north,
        onSetChordDisplay: (_) {},
      );

      expect(find.byIcon(Icons.visibility), findsOneWidget);
      expect(find.byIcon(Icons.visibility_off), findsOneWidget);
    });

    testWidgets('its eye hides it, with nothing to remove', (tester) async {
      TrackDisplay? written;
      await pump(
        tester,
        const [],
        from: hamburg,
        to: north,
        onSetChordDisplay: (display) => written = display,
      );

      // The ends are the leg's positions and are edited as such.
      expect(find.byIcon(Icons.close), findsNothing);
      await tester.tap(find.byIcon(Icons.visibility));
      expect(written, TrackDisplay.hidden);
    });

    testWidgets('a hidden one stays listed, to be put back', (tester) async {
      await pump(
        tester,
        const [],
        from: hamburg,
        to: north,
        chordDisplay: TrackDisplay.hidden,
        onSetChordDisplay: (_) {},
      );

      expect(find.text('Straight line · 1.1 km'), findsOneWidget);
      expect(find.byIcon(Icons.visibility_off), findsOneWidget);
    });
  });

  group('against a real database', () {
    late AppDatabase db;
    late int trip;
    late int leg;
    late List<({String fileName, String gpx, String mimeType})> handed;

    /// What the program the file is handed to answers: taken, not taken, or
    /// an exception on the way.
    late Object answer;

    setUp(() async {
      handed = [];
      answer = true;
      db = AppDatabase.forTesting(NativeDatabase.memory());
      trip = await db
          .into(db.trips)
          .insert(
            TripsCompanion.insert(title: 'T', destination: const Value('')),
          );
      leg = await db
          .into(db.itineraryItems)
          .insert(
            ItineraryItemsCompanion.insert(
              tripId: trip,
              date: DateTime(2026, 5, 1),
              kind: ItemKind.transport,
            ),
          );
      await db.trackDao.addTracks(leg, [
        (points: const [LatLng(53.1, 9.1), LatLng(53.2, 9.2)], name: 'A'),
        (points: const [LatLng(53.3, 9.3), LatLng(53.4, 9.4)], name: 'B'),
      ]);
    });

    tearDown(() => db.close());

    Future<void> pumpAgainstDb(WidgetTester tester) async {
      // A plain select, not `watchTracksForItem`: a drift `.watch()` never
      // resolves under fake-async, and what this needs is the rows as they are.
      final rows = await (db.select(
        db.tracks,
      )..orderBy([(t) => OrderingTerm(expression: t.sortOrder)])).get();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            databaseProvider.overrideWithValue(db),
            itemTracksProvider(leg).overrideWith((ref) => Stream.value(rows)),
            appVersionProvider.overrideWithValue('1.0.0'),
            // `flutter test` has no program to hand a file to; this records
            // what would have been handed and says it was taken.
            openBytesProvider.overrideWithValue(({
              required fileName,
              required bytes,
              required mimeType,
              required slot,
            }) async {
              handed.add((
                fileName: fileName,
                gpx: utf8.decode(bytes),
                mimeType: mimeType,
              ));
              if (answer case final Exception error) throw error;
              return answer as bool;
            }),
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
              body: TrackField(itemId: leg, tripId: trip),
            ),
          ),
        ),
      );
      await tester.pump();
    }

    testWidgets('a row removes its own line and leaves the others', (
      tester,
    ) async {
      await pumpAgainstDb(tester);

      await tester.tap(find.byIcon(Icons.close).first);
      await tester.pump();

      final left = await db.select(db.tracks).get();
      expect(left.map((t) => t.name), ['B']);
    });

    testWidgets('putting a line away leaves it in the database', (
      tester,
    ) async {
      // The case the switch exists for: the trace is wrong in the tunnel, so
      // it is put away and the computed route beside it comes forward —
      // without the recording being deleted to get at it.
      await pumpAgainstDb(tester);

      await tester.tap(find.byIcon(Icons.visibility).first);
      await tester.pump();

      final stored = await db.select(db.tracks).get();
      expect(stored, hasLength(2));
      expect(stored.first.display, TrackDisplay.hidden);
      expect(stored.first.name, 'A');
    });

    testWidgets('removing all takes every line off the entry', (tester) async {
      await pumpAgainstDb(tester);

      await tester.tap(find.text('Remove all'));
      await tester.pump();

      expect(await db.select(db.tracks).get(), isEmpty);
    });

    testWidgets('the lines are handed to another app as one GPX file', (
      tester,
    ) async {
      await pumpAgainstDb(tester);

      await tester.tap(find.text('Open in another app…'));
      // The bundle is read from a real database, which takes real time.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();

      expect(handed, hasLength(1));
      expect(handed.single.mimeType, 'application/gpx+xml');
      // An entry with no label leaves under its trip's title.
      expect(handed.single.fileName, 'T.gpx');
      final tracks = XmlDocument.parse(
        handed.single.gpx,
      ).findAllElements('trk');
      expect(tracks.map((t) => t.getElement('name')!.innerText), ['A', 'B']);
    });

    for (final (what, refusal) in [
      ('no app takes them', false as Object),
      ('handing them over fails', const FileSystemException('held open')),
    ]) {
      testWidgets('where $what, the desktop saves them instead', (
        tester,
      ) async {
        answer = refusal;
        final folder = (await tester.runAsync(
          () => Directory.systemTemp.createTemp('lines'),
        ))!;
        addTearDown(() => folder.deleteSync(recursive: true));
        final selector = _FakeFileSelector('${folder.path}/saved.gpx');
        final previous = FileSelectorPlatform.instance;
        FileSelectorPlatform.instance = selector;
        addTearDown(() => FileSelectorPlatform.instance = previous);

        debugDefaultTargetPlatformOverride = TargetPlatform.linux;
        await pumpAgainstDb(tester);
        await tester.tap(find.text('Open in another app…'));
        // The save was started in the fake zone, so it gets one step further
        // each time a `runAsync` ends, never during one: a single longer wait
        // would leave the file open and empty.
        final file = File('${folder.path}/saved.gpx');
        String? saved;
        for (var i = 0; i < 500; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
          saved = file.existsSync() ? file.readAsStringSync() : null;
          if (handed.isNotEmpty && saved == handed.first.gpx) break;
        }
        // Put back inside the body: the binding checks it before tear-downs.
        debugDefaultTargetPlatformOverride = null;

        expect(handed, hasLength(1));
        expect(selector.suggestedName, 'T.gpx');
        expect(saved, handed.single.gpx);
      });
    }
  });
}

/// The desktop's save dialog, answering with a path chosen in advance.
class _FakeFileSelector extends FileSelectorPlatform
    with MockPlatformInterfaceMixin {
  _FakeFileSelector(this.path);

  final String path;

  String? suggestedName;

  @override
  Future<FileSaveLocation?> getSaveLocation({
    List<XTypeGroup>? acceptedTypeGroups,
    SaveDialogOptions options = const SaveDialogOptions(),
  }) async {
    suggestedName = options.suggestedName;
    return FileSaveLocation(path);
  }
}
