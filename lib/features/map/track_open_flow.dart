import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/app_info.dart';
import '../../core/providers.dart';
import '../attachments/attachment_flow.dart' show openBytesProvider;
import '../sharing/trip_gpx.dart';

/// Hands the lines one entry carries to another program as a GPX file: to the
/// program that opens GPX on this device, or, where none takes it, to the share
/// sheet (a save dialog on desktop, which has no share sheet).
///
/// The trip's *Export lines (GPX)…* narrowed to one entry, so that one leg can
/// be followed in a navigation app. Opened first and shared second, like a
/// document: what is wanted is the line in that app, and the share sheet is the
/// way that always works. Nothing is said afterwards, since this is offered in
/// the item form, a modal sheet, and a snackbar would be drawn behind it; the
/// program that opens, or the share sheet, is answer enough.
Future<void> openItemLines(
  WidgetRef ref, {
  required int tripId,
  required int itemId,
}) async {
  final bundle = await ref.read(repositoryProvider).tripBundle(tripId);
  if (bundle == null) return;
  final item = bundle.items.where((i) => i.localId == itemId).firstOrNull;
  if (item == null) return;
  final gpx = buildTripGpx(
    bundle: bundle,
    itemId: itemId,
    creator: '$kAppName/${ref.read(appVersionProvider)}',
  );
  if (gpx == null) return;
  final bytes = Uint8List.fromList(utf8.encode(gpx));
  final fileName = itemGpxFileName(bundle, item);

  try {
    final opened = await ref.read(openBytesProvider)(
      fileName: fileName,
      bytes: bytes,
      mimeType: tripGpxMimeType,
      slot: 'lines-$itemId',
    );
    if (opened) return;
  } on Exception catch (error) {
    debugPrint('Could not open the lines of item $itemId: $error');
  }

  if (_isDesktop) {
    final location = await getSaveLocation(suggestedName: fileName);
    if (location == null) return;
    await XFile.fromData(bytes).saveTo(location.path);
    return;
  }
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, name: fileName, mimeType: tripGpxMimeType)],
      fileNameOverrides: [fileName],
    ),
  );
}

bool get _isDesktop =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.linux ||
        defaultTargetPlatform == TargetPlatform.windows ||
        defaultTargetPlatform == TargetPlatform.macOS);
