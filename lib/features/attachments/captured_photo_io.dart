import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// The path for a new photograph called [name], in `<cache>/captured/`.
///
/// The app's own cache, which no other app can read; the camera is granted this
/// one file. Whatever an earlier capture left in the folder is removed first.
Future<String> newCapturePath(String name) async {
  final folder = Directory(
    p.join((await getApplicationCacheDirectory()).path, 'captured'),
  );
  if (await folder.exists()) await folder.delete(recursive: true);
  await folder.create(recursive: true);
  return p.join(folder.path, name);
}

/// Reads the photograph at [path] and deletes the file, or answers null when
/// the camera wrote none.
Future<Uint8List?> takeCapturedPhoto(String path) async {
  final file = File(path);
  if (!await file.exists()) return null;
  final bytes = await file.readAsBytes();
  try {
    await file.delete();
  } on FileSystemException {
    // The next capture clears the folder.
  }
  return bytes.isEmpty ? null : bytes;
}
