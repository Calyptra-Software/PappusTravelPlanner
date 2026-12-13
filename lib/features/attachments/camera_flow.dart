/// Taking a photo from inside the app and hanging it on part of the plan.
///
/// The third door beside *Add photo* and *Add file* (`attachment_flow.dart`),
/// and from the moment there is a picture it is the first one: the same
/// re-encoding, the same stripped metadata. What differs is where the file
/// comes from and where its place does.
///
/// **The place follows the location permission, not the switch in settings.**
/// That switch is about photographs Android redacts on the way out of the
/// shared collection, and this file never was in it. So a photo taken here gets
/// a position exactly when the app may read the device's: the one the camera
/// wrote into the file, else the device's own ([PhotoFix]). With location
/// switched off or refused it gets none, whatever the file carries.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../../core/providers.dart';
import '../../core/router/app_router.dart';
import '../../core/settings/locale_provider.dart'
    show sharedPreferencesProvider;
import '../../data/database/tables.dart';
import '../../l10n/app_localizations.dart';
import '../map/location/device_location.dart' show checkLocationAccess;
import '../map/location/position_feed.dart';
import 'application/camera.dart';
import 'application/media_location.dart';
import 'application/photo_fix.dart';
import 'attachment_flow.dart';
import 'captured_photo.dart';

/// The photo the camera has been asked for and not yet answered, as JSON: its
/// path and what it hangs on. See [resumeInterruptedPhoto].
const kPendingPhotoKey = 'camera_pending_photo';

/// Whether a capture is under way. A second press while the permission dialog
/// or the camera is opening would overwrite [kPendingPhotoKey] and the file.
bool _taking = false;

/// Opens the camera and hangs the photo on [itemId], [groupId] or [tripId] —
/// exactly one of the three. Returns whether one was attached.
///
/// The location permission is asked for here, on the press, and a refusal
/// changes nothing but the place. The photo is stored before its position is
/// waited for, so a receiver that takes its time never holds up the picture.
Future<bool> takePhoto(
  BuildContext context,
  WidgetRef ref, {
  int? itemId,
  int? groupId,
  int? tripId,
}) async {
  if (_taking) return false;
  _taking = true;
  // Everything is read before the first wait: the sheet this was pressed in may
  // be closed by the time the camera or the receiver answers.
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final repo = ref.read(repositoryProvider);
  final camera = ref.read(cameraProvider);
  final locator = ref.read(mediaLocationProvider);
  final feed = ref.read(positionFeedProvider);
  final prefs = ref.read(sharedPreferencesProvider);

  PhotoFix? fix;
  try {
    final String path;
    final bool mayLocate;
    final bool taken;
    try {
      mayLocate = await checkLocationAccess(mayAsk: true) == null;
      if (mayLocate) fix = PhotoFix(feed);
      path = await newCapturePath(_photoName(DateTime.now()));
      await prefs.setString(
        kPendingPhotoKey,
        jsonEncode({
          'path': path,
          'itemId': itemId,
          'groupId': groupId,
          'tripId': tripId,
        }),
      );
      taken = await camera.take(path);
    } on NoCameraException {
      messenger.showSnackBar(SnackBar(content: Text(l10n.attachmentsNoCamera)));
      return false;
    } finally {
      _taking = false;
      await prefs.remove(kPendingPhotoKey);
    }

    final bytes = await takeCapturedPhoto(path);
    if (!taken || bytes == null) return false;
    final result = await storePicked(
      [PickedAttachment(bytes: bytes, name: p.basename(path))],
      repo: repo,
      locator: locator,
      messenger: messenger,
      l10n: l10n,
      itemId: itemId,
      groupId: groupId,
      tripId: tripId,
      kind: AttachmentKind.photo,
      place: mayLocate ? PhotoPlaceUse.unguarded : PhotoPlaceUse.withheld,
    );
    messenger.hideCurrentSnackBar();
    if (result.refusal case final refusal?) {
      messenger.showSnackBar(SnackBar(content: Text(refusal)));
    }
    if (result.ids.isEmpty) return false;

    final id = result.ids.single;
    if (fix == null || (await repo.attachment(id))?.lat != null) return true;
    final at = await fix.settle();
    // Placed by hand, or deleted, while the receiver was looking.
    final stored = await repo.attachment(id);
    if (stored == null || stored.lat != null) return true;
    if (at == null) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.attachmentPositionNotFound)),
      );
    } else {
      await repo.setAttachmentPosition(
        id,
        at,
        source: AttachmentPositionSource.device,
      );
    }
    return true;
  } finally {
    fix?.cancel();
  }
}

/// Attaches a photo whose capture outlived the app. Call once at startup.
///
/// Android may end this app while the camera is in front of it, to free memory.
/// The photo is then written, and the app starts afresh with nobody waiting for
/// it. The camera app keeps no copy of a picture it took for another app, so
/// dropping it here would lose it.
///
/// Only a position in the file itself is kept: there is no telling how long ago
/// the photo was taken, so where the device is now is not where it was.
Future<void> resumeInterruptedPhoto(WidgetRef ref) async {
  final prefs = ref.read(sharedPreferencesProvider);
  final pending = prefs.getString(kPendingPhotoKey);
  if (pending == null) return;
  final repo = ref.read(repositoryProvider);
  final locator = ref.read(mediaLocationProvider);
  final router = ref.read(routerProvider);
  await prefs.remove(kPendingPhotoKey);

  final json = jsonDecode(pending) as Map<String, dynamic>;
  final path = json['path'] as String;
  final bytes = await takeCapturedPhoto(path);
  if (bytes == null) return;
  final mayLocate = await checkLocationAccess(mayAsk: false) == null;

  // The first frame is what puts a navigator, and with it a messenger, there.
  await WidgetsBinding.instance.endOfFrame;
  final context = router.routerDelegate.navigatorKey.currentContext;
  if (context == null || !context.mounted) return;
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final result = await storePicked(
    [PickedAttachment(bytes: bytes, name: p.basename(path))],
    repo: repo,
    locator: locator,
    messenger: messenger,
    l10n: l10n,
    itemId: json['itemId'] as int?,
    groupId: json['groupId'] as int?,
    tripId: json['tripId'] as int?,
    kind: AttachmentKind.photo,
    place: mayLocate ? PhotoPlaceUse.unguarded : PhotoPlaceUse.withheld,
  );
  messenger.hideCurrentSnackBar();
  // Said even on success, unlike after a press: the app has just opened on its
  // first screen, where nothing shows the photo arriving.
  messenger.showSnackBar(
    SnackBar(content: Text(result.refusal ?? l10n.attachmentsAddedOne)),
  );
}

/// What a photo taken at [at] is called, the way camera apps name theirs.
String _photoName(DateTime at) =>
    'IMG_${DateFormat('yyyyMMdd_HHmmss', 'en').format(at)}.jpg';
