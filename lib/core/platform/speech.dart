import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// What came of starting the device's speech output.
enum SpeechStatus {
  ready,

  /// The device has no text-to-speech app, or it did not start.
  noEngine,

  /// It has no voice for the language that works offline.
  noVoice,

  /// Closed, or started anew, before it answered.
  closed,
}

/// Says short texts through the text-to-speech app set on the device
/// (`Speech.kt`), on Android only. Needs no permission, and uses only voices
/// that app declares to work offline.
///
/// Never throws: a cue not said is still on the screen.
class Speech {
  const Speech([
    this._channel = const MethodChannel('dev.calyptra.pappus/speech'),
  ]);

  final MethodChannel _channel;

  static bool get supported =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Starts the engine for [languageCode]; to be closed again by [close].
  Future<SpeechStatus> open(String languageCode) async {
    final answer = await _invoke<String>('open', languageCode);
    return SpeechStatus.values.asNameMap()[answer] ?? SpeechStatus.noEngine;
  }

  /// Says [text], in place of what is still being said. False when the engine
  /// is gone and has to be opened again.
  Future<bool> speak(String text) async =>
      await _invoke<bool>('speak', text) ?? false;

  /// Stops speaking and lets the engine go.
  Future<void> close() => _invoke<void>('close');

  /// Opens Android's text-to-speech settings.
  Future<void> openSettings() => _invoke<void>('openSettings');

  Future<T?> _invoke<T>(String method, [Object? arguments]) async {
    if (!supported) return null;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }
}
