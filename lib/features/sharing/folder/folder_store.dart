import 'dart:typed_data';

import 'folder_store_io.dart'
    if (dart.library.js_interop) 'folder_store_web.dart';

/// A file in a [FolderStore].
class FolderFile {
  const FolderFile(this.name, {required this.size, required this.modified});

  final String name;
  final int size;
  final DateTime modified;

  /// The same as long as the file was not written again.
  String get version => '$size@${modified.microsecondsSinceEpoch}';
}

/// A folder outside the app that something else, such as Syncthing or a cloud
/// client, keeps the same on several devices. Files can appear, change and
/// vanish at any time, also between two calls.
///
/// Every method throws a [FolderUnavailableException] when the folder itself
/// cannot be reached.
abstract interface class FolderStore {
  /// The files directly in [folder], a folder in this one or '' for this one.
  /// Empty when there is no such folder.
  Future<List<FolderFile>> list([String folder = '']);

  /// Null when there is no such file.
  Future<Uint8List?> read(String name, {String folder = ''});

  /// Creates or replaces a file, and [folder] if need be. Nobody gets to see
  /// half of it if that can be avoided.
  Future<void> write(String name, Uint8List bytes, {String folder = ''});

  /// Does nothing when there is no such file.
  Future<void> delete(String name, {String folder = ''});
}

class FolderUnavailableException implements Exception {
  const FolderUnavailableException();
}

/// Whether this device can keep a folder open that the user picked.
bool get sharedFoldersSupported => platformSupportsSharedFolders;

/// Lets the user pick a folder. Returns what [openFolder] takes, also after a
/// restart, or null when the user cancels.
Future<String?> pickFolder() => pickPlatformFolder();

FolderStore openFolder(String location) => openPlatformFolder(location);

/// What to call the folder at [location] in front of the user.
String folderLabel(String location) => platformFolderLabel(location);

/// Gives up the access to a folder that [pickFolder] returned.
Future<void> releaseFolder(String location) => releasePlatformFolder(location);
