import 'package:flutter/services.dart';

import 'folder_store.dart';

/// A folder on Android, picked in the system's dialog and reached through
/// `SharedFolderBridge.kt`.
///
/// Its location is the URI Android knows it by. That says nothing to the user,
/// so the name follows after a `#`, percent-encoded.
class SafFolder implements FolderStore {
  const SafFolder(this.location);

  static const _channel = MethodChannel('dev.calyptra.pappus/shared_folder');

  final String location;

  String get _tree => location.split('#').first;

  String get label => location.contains('#')
      ? Uri.decodeComponent(location.split('#').last)
      : location;

  /// The location of the folder the user picks, or null.
  static Future<String?> pick() async {
    final picked = await _channel.invokeMapMethod<String, String>('pick');
    if (picked == null) return null;
    return '${picked['tree']}#${Uri.encodeComponent(picked['name']!)}';
  }

  Future<void> release() =>
      _channel.invokeMethod<void>('release', {'tree': _tree});

  Future<T> _guard<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on PlatformException catch (e) {
      if (e.code == 'unavailable') throw const FolderUnavailableException();
      rethrow;
    }
  }

  @override
  Future<List<FolderFile>> list([String folder = '']) => _guard(() async {
    final files = await _channel.invokeListMethod<Map<Object?, Object?>>(
      'list',
      {'tree': _tree, 'folder': folder},
    );
    return [
      for (final file in files!)
        FolderFile(
          file['name']! as String,
          size: file['size']! as int,
          modified: DateTime.fromMillisecondsSinceEpoch(
            file['modified']! as int,
          ),
        ),
    ];
  });

  @override
  Future<Uint8List?> read(String name, {String folder = ''}) => _guard(
    () => _channel.invokeMethod<Uint8List>('read', {
      'tree': _tree,
      'folder': folder,
      'name': name,
    }),
  );

  @override
  Future<void> write(String name, Uint8List bytes, {String folder = ''}) =>
      _guard(
        () => _channel.invokeMethod<void>('write', {
          'tree': _tree,
          'folder': folder,
          'name': name,
          'bytes': bytes,
        }),
      );

  @override
  Future<void> delete(String name, {String folder = ''}) => _guard(
    () => _channel.invokeMethod<void>('delete', {
      'tree': _tree,
      'folder': folder,
      'name': name,
    }),
  );
}
