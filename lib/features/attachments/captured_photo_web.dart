import 'dart:typed_data';

/// A browser has no camera app to write a file.
Future<String> newCapturePath(String name) async =>
    throw UnsupportedError('No camera app writes a file on the web.');

/// See [newCapturePath].
Future<Uint8List?> takeCapturedPhoto(String path) async => null;
