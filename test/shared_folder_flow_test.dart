import 'package:drift/drift.dart' show Value, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelplanner/core/providers.dart';
import 'package:travelplanner/core/settings/locale_provider.dart';
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/repositories/trip_repository.dart';
import 'package:travelplanner/features/sharing/application/shared_folders.dart';
import 'package:travelplanner/features/sharing/folder/folder_files.dart';
import 'package:travelplanner/features/sharing/folder/folder_store.dart';
import 'package:travelplanner/features/sharing/folder/folder_sync.dart';
import 'package:travelplanner/features/sharing/presentation/shared_folder_sheet.dart';
import 'package:travelplanner/features/sharing/presentation/shared_folder_sync.dart';
import 'package:travelplanner/l10n/app_localizations.dart';

/// Connecting a trip with a folder and taking over what others changed, from
/// the user's side.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  late AppDatabase mine, theirs;
  late _MemoryFolder folder;
  late SharedPreferences prefs;
  late FolderSync other;

  setUp(() async {
    mine = AppDatabase.forTesting(NativeDatabase.memory());
    theirs = AppDatabase.forTesting(NativeDatabase.memory());
    folder = _MemoryFolder();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    FileSelectorPlatform.instance = _FolderPicker('/shared');
  });
  tearDown(() async {
    await mine.close();
    await theirs.close();
  });

  /// Another device with the trip [title] in the folder.
  Future<void> shareFromOther({String title = 'Rome'}) async {
    final repository = TripRepository(theirs);
    final id = await theirs.tripDao.createTrip(
      TripsCompanion.insert(title: title),
    );
    final uid = (await repository.uidOfTrip(id))!;
    other = FolderSync(
      repository: repository,
      store: folder,
      tripUid: uid,
      fileName: newTripFileName(title, uid),
    );
    await other.write();
  }

  Future<void> renameThere(String title) async {
    await theirs
        .update(theirs.trips)
        .write(TripsCompanion(title: Value(title)));
    await other.write();
  }

  Future<List<String>> titles() async => [
    for (final trip in await mine.select(mine.trips).get()) trip.title,
  ];

  /// An app with a list that opens a trip from a folder, and a trip.
  Future<ProviderContainer> pumpApp(WidgetTester tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: TextButton(
              onPressed: () => openTripFromFolder(context),
              child: const Text('open'),
            ),
          ),
        ),
        GoRoute(
          path: '/trip/:id',
          builder: (context, state) {
            final id = int.parse(state.pathParameters['id']!);
            return Scaffold(
              body: Column(
                children: [
                  Text('trip $id'),
                  SharedFolderBanner(tripId: id),
                  TextButton(
                    onPressed: () => showSharedFolderSheet(
                      context,
                      tripId: id,
                      title: 'Rome',
                    ),
                    child: const Text('sheet'),
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositoryProvider.overrideWithValue(TripRepository(mine)),
          sharedPreferencesProvider.overrideWithValue(prefs),
          folderOpenerProvider.overrideWithValue((_) => folder),
        ],
        child: MaterialApp.router(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
          builder: (_, child) => SharedFolderSync(child: child!),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(Scaffold)));
  }

  /// Lets the app write what changed, and takes it down with its timers.
  Future<void> close(WidgetTester tester) async {
    await tester.pump(SharedFolders.writeDelay);
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, String text) async {
    await tester.tap(find.text(text));
    await tester.pumpAndSettle();
  }

  final desktop = TargetPlatformVariant.only(TargetPlatform.linux);

  testWidgets('a trip is opened, kept up to date and merged', (tester) async {
    await shareFromOther();
    await pumpApp(tester);
    await tap(tester, 'open');
    expect(find.text('trip 1'), findsOneWidget);
    expect(folder.files, hasLength(2));
    expect(find.text('There are changes from others.'), findsNothing);

    await renameThere('Roma');
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    expect(find.text('There are changes from others.'), findsOneWidget);
    expect(await titles(), ['Rome']);

    await tap(tester, 'View');
    expect(find.text('Title: Rome → Roma'), findsOneWidget);
    expect(find.text('Others have changed “Rome”.'), findsOneWidget);
    // Only an imported file can become a trip of its own.
    expect(find.text('Import as a copy'), findsNothing);
    await tap(tester, 'Merge');
    expect(await titles(), ['Roma']);
    expect(find.text('There are changes from others.'), findsNothing);

    await tap(tester, 'Undo');
    expect(await titles(), ['Rome']);
    expect(find.text('There are changes from others.'), findsOneWidget);
    await close(tester);
  }, variant: desktop);

  testWidgets('a trip is connected, written and disconnected', (tester) async {
    await mine.tripDao.createTrip(TripsCompanion.insert(title: 'Rome'));
    final container = await pumpApp(tester);
    GoRouter.of(tester.element(find.text('open'))).go('/trip/1');
    await tester.pumpAndSettle();
    await tap(tester, 'sheet');
    expect(find.textContaining('not encrypted'), findsOneWidget);
    await tap(tester, 'Choose folder…');
    expect(find.text('/shared'), findsOneWidget);
    expect(find.textContaining('Last checked'), findsOneWidget);
    expect(folder.files, hasLength(1));

    final before = folder.files.values.single;
    await mine
        .update(mine.trips)
        .write(const TripsCompanion(notes: Value('!')));
    await tester.pump(SharedFolders.writeDelay);
    await tester.pumpAndSettle();
    expect(folder.files.values.single, isNot(before));

    await tap(tester, 'Disconnect');
    expect(find.text('Choose folder…'), findsOneWidget);
    expect(folder.files, hasLength(1));
    expect(container.read(sharedFoldersProvider.notifier).isActive, isFalse);
    await close(tester);
  }, variant: desktop);

  testWidgets('a connection outlives the app', (tester) async {
    await shareFromOther();
    await pumpApp(tester);
    await tap(tester, 'open');
    await close(tester);
    await renameThere('Roma');
    await pumpApp(tester);
    GoRouter.of(tester.element(find.text('open'))).go('/trip/1');
    await tester.pumpAndSettle();
    expect(find.text('There are changes from others.'), findsOneWidget);
    await close(tester);
  }, variant: desktop);

  testWidgets('says that the folder is gone, and that it is back', (
    tester,
  ) async {
    await shareFromOther();
    await pumpApp(tester);
    await tap(tester, 'open');
    folder.isGone = true;
    await tester.pump(const Duration(minutes: 1));
    await tester.pumpAndSettle();
    const message = 'The shared folder cannot be reached.';
    expect(find.text(message), findsOneWidget);
    folder.isGone = false;
    await tap(tester, 'sheet');
    await tap(tester, 'Check now');
    expect(find.text(message), findsNothing);
    await close(tester);
  }, variant: desktop);

  testWidgets('a trip deleted and opened again misses nothing', (tester) async {
    await shareFromOther();
    final thirdDb = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(thirdDb.close);
    final repository = TripRepository(thirdDb);
    await repository.importBundle((await tripsInFolder(folder)).single.bundle);
    final third = FolderSync(
      repository: repository,
      store: folder,
      tripUid: other.tripUid,
      fileName: newTripFileName('Rome', other.tripUid),
    );

    await pumpApp(tester);
    await tap(tester, 'open');
    await renameThere('Roma');
    await tap(tester, 'sheet');
    await tap(tester, 'Check now');
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    await tap(tester, 'View');
    await tap(tester, 'Merge');
    expect(await titles(), ['Roma']);

    // The file written last is of a device that does not know the new title.
    await third.write();
    await mine.tripDao.deleteTrip(1);
    GoRouter.of(tester.element(find.text('trip 1'))).go('/');
    await tester.pumpAndSettle();
    await tap(tester, 'open');
    expect(find.text('trip 2'), findsOneWidget);
    expect(await titles(), ['Rome']);
    expect(find.text('There are changes from others.'), findsOneWidget);
    await close(tester);
  }, variant: desktop);

  testWidgets('asks which trip, and says when there is none', (tester) async {
    await pumpApp(tester);
    await tap(tester, 'open');
    expect(find.text('There is no trip in this folder yet.'), findsOneWidget);
    await shareFromOther(title: 'Lima');
    await shareFromOther();
    await tap(tester, 'open');
    expect(find.text('Which trip?'), findsOneWidget);
    expect(find.text('Already here'), findsNothing);
    await tap(tester, 'Lima');
    expect(await titles(), ['Lima']);

    GoRouter.of(tester.element(find.text('trip 1'))).go('/');
    await tester.pumpAndSettle();
    await tap(tester, 'open');
    expect(find.text('Already here'), findsOneWidget);
    // Opening it once more makes no second one.
    await tap(tester, 'Lima');
    expect(await titles(), ['Lima']);
    expect(folder.files, hasLength(3));
    await close(tester);
  }, variant: desktop);
}

class _MemoryFolder implements FolderStore {
  final Map<String, Uint8List> files = {};
  final Map<String, int> _written = {};
  int _clock = 0;
  bool isGone = false;

  void _check() {
    if (isGone) throw const FolderUnavailableException();
  }

  @override
  Future<List<FolderFile>> list([String folder = '']) async {
    _check();
    return [
      for (final MapEntry(:key, :value) in files.entries)
        if (folder.isEmpty != key.contains('/') &&
            (folder.isEmpty || key.startsWith('$folder/')))
          FolderFile(
            key.split('/').last,
            size: value.length,
            modified: DateTime.fromMillisecondsSinceEpoch(_written[key]!),
          ),
    ];
  }

  String _key(String name, String folder) =>
      folder.isEmpty ? name : '$folder/$name';

  @override
  Future<Uint8List?> read(String name, {String folder = ''}) async {
    _check();
    return files[_key(name, folder)];
  }

  @override
  Future<void> write(String name, Uint8List bytes, {String folder = ''}) async {
    _check();
    files[_key(name, folder)] = bytes;
    _written[_key(name, folder)] = ++_clock;
  }

  @override
  Future<void> delete(String name, {String folder = ''}) async {
    _check();
    files.remove(_key(name, folder));
  }
}

class _FolderPicker extends FileSelectorPlatform
    with MockPlatformInterfaceMixin {
  _FolderPicker(this.path);

  final String path;

  @override
  Future<String?> getDirectoryPathWithOptions(
    FileDialogOptions options,
  ) async => path;
}
