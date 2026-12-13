import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelplanner/core/providers.dart';
import 'package:travelplanner/core/router/app_router.dart';
import 'package:travelplanner/core/settings/locale_provider.dart'
    show sharedPreferencesProvider;
import 'package:travelplanner/data/database/app_database.dart';
import 'package:travelplanner/data/database/tables.dart';
import 'package:travelplanner/data/repositories/trip_repository.dart';
import 'package:travelplanner/features/attachments/application/camera.dart';
import 'package:travelplanner/features/attachments/camera_flow.dart';
import 'package:travelplanner/l10n/app_localizations.dart';
import 'package:travelplanner/l10n/app_localizations_en.dart';

import 'location_fixture.dart';

/// Taking a photo from inside the app: what is stored, where its place comes
/// from, and what becomes of one taken while Android had ended the app.
void main() {
  final l10n = AppLocalizationsEn();
  const pathProvider = MethodChannel('plugins.flutter.io/path_provider');

  late AppDatabase db;
  late SharedPreferences prefs;
  late Directory cache;
  late FakeGeolocator receiver;
  late _FakeCamera camera;
  late int itemId;

  setUp(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    cache = await Directory.systemTemp.createTemp('camera_flow');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, (_) async => cache.path);
    receiver = FakeGeolocator()..permission = LocationPermission.whileInUse;
    GeolocatorPlatform.instance = receiver;
    camera = _FakeCamera(_photo());
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final tripId = await db.tripDao.createTrip(
      TripsCompanion.insert(title: 'Rome'),
    );
    itemId = await db.itineraryDao.addItem(
      ItineraryItemsCompanion.insert(
        tripId: tripId,
        date: DateTime(2026, 5, 1),
        kind: ItemKind.place,
        title: const Value('Colosseum'),
      ),
    );
  });
  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(pathProvider, null);
    await db.close();
    await cache.delete(recursive: true);
  });

  Future<Object?>? pending;

  /// A screen with one button running [act], inside a router as in the app.
  Future<void> pumpButton(
    WidgetTester tester,
    Future<Object?> Function(BuildContext context, WidgetRef ref) act,
  ) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (_, _) => Consumer(
            builder: (context, ref, _) => Scaffold(
              body: ElevatedButton(
                onPressed: () => pending = act(context, ref),
                child: const Text('go'),
              ),
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          repositoryProvider.overrideWithValue(TripRepository(db)),
          sharedPreferencesProvider.overrideWithValue(prefs),
          cameraProvider.overrideWithValue(camera),
          routerProvider.overrideWithValue(router),
        ],
        child: MaterialApp.router(
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> pumpTaker(WidgetTester tester) => pumpButton(
    tester,
    (context, ref) => takePhoto(context, ref, itemId: itemId),
  );

  /// Tap and flow under one `runAsync`, for the isolate the photo is read in
  /// (docs/design/testing.md).
  Future<void> tapGo(WidgetTester tester) async {
    await tester.runAsync(() async {
      await tester.tap(find.text('go'));
      await pending!;
    });
    await tester.pumpAndSettle();
  }

  Future<List<Attachment>> stored() => db.select(db.attachments).get();

  void standAt(double latitude) =>
      receiver.emit(latitude: latitude, longitude: 12.49, accuracy: 6);

  testWidgets('a photo without a place gets the one the device is at', (
    tester,
  ) async {
    camera.whileOpen = () => standAt(41.89);
    await pumpTaker(tester);
    await tapGo(tester);

    final photo = (await stored()).single;
    expect(photo.itemId, itemId);
    expect(photo.kind, AttachmentKind.photo);
    expect(photo.name, matches(RegExp(r'^IMG_\d{8}_\d{6}\.jpg$')));
    expect(photo.lat, closeTo(41.89, 1e-9));
    expect(photo.lon, closeTo(12.49, 1e-9));
    expect(photo.positionSource, AttachmentPositionSource.device);
    // Nothing left behind: no receiver running, no file, nothing to resume.
    expect(receiver.streamCancelled, isTrue);
    expect(File(camera.path!).existsSync(), isFalse);
    expect(prefs.getString(kPendingPhotoKey), isNull);
  });

  testWidgets('the place the camera wrote into the file is preferred', (
    tester,
  ) async {
    camera
      ..photo = _photo(withPlace: true)
      ..whileOpen = () => standAt(41.89);
    await pumpTaker(tester);
    await tapGo(tester);

    final photo = (await stored()).single;
    expect(photo.lat, closeTo(53.55, 0.0001));
    expect(photo.positionSource, AttachmentPositionSource.exif);
  });

  testWidgets('with location switched off it is stored without a place', (
    tester,
  ) async {
    receiver.serviceEnabled = false;
    await pumpTaker(tester);
    await tapGo(tester);

    expect((await stored()).single.lat, isNull);
    // Not asked about either: the dialog would not have helped.
    expect(receiver.permissionRequests, 0);
    expect(receiver.streamRequested, isFalse);
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('a refused permission keeps the place out, the file\'s too', (
    tester,
  ) async {
    receiver.permission = LocationPermission.denied;
    camera.photo = _photo(withPlace: true);
    await pumpTaker(tester);
    await tapGo(tester);

    expect(receiver.permissionRequests, 1);
    expect((await stored()).single.lat, isNull);
  });

  testWidgets('a receiver that finds nothing is reported, the photo kept', (
    tester,
  ) async {
    camera.whileOpen = () => receiver.fail(Exception('no signal'));
    await pumpTaker(tester);
    await tapGo(tester);

    expect((await stored()).single.lat, isNull);
    expect(find.text(l10n.attachmentPositionNotFound), findsOneWidget);
  });

  testWidgets('backing out of the camera stores nothing', (tester) async {
    camera.photo = null;
    await pumpTaker(tester);
    await tapGo(tester);

    expect(await stored(), isEmpty);
    expect(find.byType(SnackBar), findsNothing);
    expect(receiver.streamCancelled, isTrue);
    expect(prefs.getString(kPendingPhotoKey), isNull);
  });

  testWidgets('a device without a camera app says so', (tester) async {
    camera.missing = true;
    await pumpTaker(tester);
    await tapGo(tester);

    expect(await stored(), isEmpty);
    expect(find.text(l10n.attachmentsNoCamera), findsOneWidget);
    expect(prefs.getString(kPendingPhotoKey), isNull);
  });

  testWidgets('what the camera is open for is remembered meanwhile', (
    tester,
  ) async {
    String? remembered;
    camera.whileOpen = () {
      remembered = prefs.getString(kPendingPhotoKey);
      standAt(41.89);
    };
    await pumpTaker(tester);
    await tapGo(tester);

    final json = jsonDecode(remembered!) as Map<String, dynamic>;
    expect(json['path'], camera.path);
    expect(json['itemId'], itemId);
  });

  testWidgets('a photo taken while the app was ended is attached on launch', (
    tester,
  ) async {
    final file = File(p.join(cache.path, 'IMG_20260501_120000.jpg'))
      ..writeAsBytesSync(_photo());
    await prefs.setString(
      kPendingPhotoKey,
      jsonEncode({'path': file.path, 'itemId': itemId}),
    );
    // Driven by pumps rather than `tapGo`: the flow waits for a frame.
    await pumpButton(tester, (_, ref) => resumeInterruptedPhoto(ref));
    await tester.tap(find.text('go'));
    for (var i = 0; i < 50 && (await stored()).isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    await tester.pumpAndSettle();

    final photo = (await stored()).single;
    expect(photo.itemId, itemId);
    expect(photo.name, 'IMG_20260501_120000.jpg');
    // Where the device is now says nothing about where that was.
    expect(photo.lat, isNull);
    expect(receiver.streamRequested, isFalse);
    expect(file.existsSync(), isFalse);
    expect(prefs.getString(kPendingPhotoKey), isNull);
    expect(find.text(l10n.attachmentsAddedOne), findsOneWidget);
  });

  testWidgets('a launch with no photo outstanding does nothing', (
    tester,
  ) async {
    await pumpButton(tester, (_, ref) => resumeInterruptedPhoto(ref));
    await tapGo(tester);
    expect(await stored(), isEmpty);
    expect(find.byType(SnackBar), findsNothing);
  });
}

/// A JPEG as a camera writes one, with a position in it or without.
Uint8List _photo({bool withPlace = false}) {
  final image = img.Image(width: 24, height: 18);
  img.fill(image, color: img.ColorRgb8(90, 140, 190));
  if (withPlace) {
    final gps = image.exif.gpsIfd;
    gps['GPSLatitude'] = _degreesMinutes(53, 33);
    gps['GPSLatitudeRef'] = img.IfdValueAscii('N');
    gps['GPSLongitude'] = _degreesMinutes(10, 0);
    gps['GPSLongitudeRef'] = img.IfdValueAscii('E');
  }
  return img.encodeJpg(image);
}

/// Built by hand for the reason `attachment_flow_test.dart` gives.
img.IfdValueRational _degreesMinutes(int degrees, int minutes) {
  final data = ByteData(24);
  for (final (i, value) in [degrees, minutes, 0].indexed) {
    data.setUint32(i * 8, value, Endian.little);
    data.setUint32(i * 8 + 4, 1, Endian.little);
  }
  return img.IfdValueRational.data(
    img.InputBuffer(data.buffer.asUint8List()),
    3,
  );
}

/// The camera app, taking [photo] or, when that is null, being backed out of.
class _FakeCamera extends CameraChannel {
  _FakeCamera(this.photo);

  Uint8List? photo;
  bool missing = false;

  /// What happens while the camera is in front.
  void Function()? whileOpen;

  /// Where the photo was asked for.
  String? path;

  @override
  Future<bool> take(String path) async {
    this.path = path;
    if (missing) throw const NoCameraException();
    whileOpen?.call();
    // A reading reaches its reader through two streams; let it arrive.
    await Future<void>.delayed(const Duration(milliseconds: 20));
    if (photo case final bytes?) {
      await File(path).writeAsBytes(bytes);
      return true;
    }
    return false;
  }
}
