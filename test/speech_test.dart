import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:travelplanner/core/platform/speech.dart';

/// The bridge's Dart half: nothing said off Android, and a failing bridge is an
/// answer rather than an error.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('dev.calyptra.pappus/speech');
  const speech = Speech();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('on Android the bridge answers', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    final calls = <(String, Object?)>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add((call.method, call.arguments));
      return switch (call.method) {
        'open' => 'noVoice',
        'speak' => true,
        _ => null,
      };
    });

    expect(await speech.open('de'), SpeechStatus.noVoice);
    expect(await speech.speak('Links abbiegen'), isTrue);
    await speech.close();
    expect(calls, [
      ('open', 'de'),
      ('speak', 'Links abbiegen'),
      ('close', null),
    ]);
  });

  test('off Android nothing is asked', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    var called = false;
    messenger.setMockMethodCallHandler(channel, (_) async {
      called = true;
      return null;
    });

    expect(Speech.supported, isFalse);
    expect(await speech.open('de'), SpeechStatus.noEngine);
    expect(await speech.speak('Links abbiegen'), isFalse);
    await speech.close();
    expect(called, isFalse);
  });

  test('a missing or failing bridge does not throw', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(await speech.open('de'), SpeechStatus.noEngine);

    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'failed'),
    );
    expect(await speech.open('de'), SpeechStatus.noEngine);
    expect(await speech.speak('Links abbiegen'), isFalse);
    await speech.close();
  });
}
