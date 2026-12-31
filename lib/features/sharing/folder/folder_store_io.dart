import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'folder_store.dart';
import 'saf_folder.dart';

bool get platformSupportsSharedFolders =>
    defaultTargetPlatform == TargetPlatform.linux ||
    defaultTargetPlatform == TargetPlatform.windows ||
    _isAndroid;

bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

Future<String?> pickPlatformFolder() =>
    _isAndroid ? SafFolder.pick() : getDirectoryPath();

FolderStore openPlatformFolder(String location) =>
    _isAndroid ? SafFolder(location) : DiskFolder(location);

String platformFolderLabel(String location) =>
    _isAndroid ? SafFolder(location).label : location;

Future<void> releasePlatformFolder(String location) async {
  if (_isAndroid) await SafFolder(location).release();
}

/// A folder of the file system.
class DiskFolder implements FolderStore {
  const DiskFolder(this.path);

  final String path;

  Future<T> _guard<T>(Future<T> Function() action) async {
    if (!await Directory(path).exists()) {
      throw const FolderUnavailableException();
    }
    return action();
  }

  @override
  Future<List<FolderFile>> list([String folder = '']) => _guard(() async {
    final directory = Directory(p.join(path, folder));
    if (!await directory.exists()) return const [];
    final files = <FolderFile>[];
    await for (final entry in directory.list(followLinks: false)) {
      if (entry is! File) continue;
      final stat = await entry.stat();
      // Gone in the meantime.
      if (stat.type == FileSystemEntityType.notFound) continue;
      files.add(
        FolderFile(
          p.basename(entry.path),
          size: stat.size,
          modified: stat.modified,
        ),
      );
    }
    return files;
  });

  @override
  Future<Uint8List?> read(String name, {String folder = ''}) =>
      _guard(() async {
        try {
          return await File(p.join(path, folder, name)).readAsBytes();
        } on PathNotFoundException {
          return null;
        }
      });

  @override
  Future<void> write(String name, Uint8List bytes, {String folder = ''}) =>
      _guard(() async {
        final directory = p.join(path, folder);
        if (folder.isNotEmpty) await Directory(directory).create();
        // Renamed into place, so that nothing copies half a file.
        final draft = File(p.join(directory, '.$name.tmp'));
        await draft.writeAsBytes(bytes, flush: true);
        await draft.rename(p.join(directory, name));
      });

  @override
  Future<void> delete(String name, {String folder = ''}) => _guard(() async {
    try {
      await File(p.join(path, folder, name)).delete();
    } on PathNotFoundException {
      // Somebody else was faster.
    }
  });
}
