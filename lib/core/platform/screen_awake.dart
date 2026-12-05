import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Keeps the screen on while a route is navigated (`ScreenAwake.kt`): a window
/// flag on Android, which needs no permission and ends with the app leaving the
/// front. Elsewhere nothing, the screen keeping its own settings.
///
/// Never throws: a screen that goes dark is an inconvenience, not a failure
/// of the navigation.
class ScreenAwake {
  const ScreenAwake([
    this._channel = const MethodChannel('dev.calyptra.pappus/screen_awake'),
  ]);

  final MethodChannel _channel;

  Future<void> set(bool on) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('set', on);
    } on PlatformException {
      // The screen keeps its own settings.
    } on MissingPluginException {
      // Likewise.
    }
  }
}
