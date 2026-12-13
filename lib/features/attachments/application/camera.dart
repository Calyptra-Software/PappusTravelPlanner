/// The device's camera app, asked for one photograph.
///
/// Android alone. The camera app is started by intent (`CameraCapture.kt`) and
/// holds the `CAMERA` permission itself, so this app needs none. A desktop has
/// no such app to ask, and nothing asks one on iOS or the web yet.
library;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// No app on this device takes a photograph, or none would be started.
class NoCameraException implements Exception {
  const NoCameraException();

  @override
  String toString() => 'No camera app could be started';
}

/// The Android side of *Take photo*. A class so a test can stand in for the
/// camera ([cameraProvider]).
class CameraChannel {
  const CameraChannel([
    this._channel = const MethodChannel('dev.calyptra.pappus/camera'),
  ]);

  final MethodChannel _channel;

  /// Whether to offer *Take photo* at all.
  bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Opens the camera and answers once it is closed: true when it wrote a
  /// photograph to [path], which has to lie in the folder
  /// `opened_documents.xml` names, and false when the user backed out.
  Future<bool> take(String path) async {
    try {
      return await _channel.invokeMethod<bool>('take', {'path': path}) ?? false;
    } on PlatformException {
      throw const NoCameraException();
    } on MissingPluginException {
      throw const NoCameraException();
    }
  }
}

final cameraProvider = Provider<CameraChannel>((ref) => const CameraChannel());
