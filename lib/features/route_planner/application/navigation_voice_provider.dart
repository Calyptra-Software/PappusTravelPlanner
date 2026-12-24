import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/settings/locale_provider.dart'
    show sharedPreferencesProvider;

/// Whether navigation says its cues out loud: off until switched on there, and
/// remembered. A setting of the device, as its text-to-speech app is.
final navigationVoiceProvider = NotifierProvider<NavigationVoice, bool>(
  NavigationVoice.new,
);

class NavigationVoice extends Notifier<bool> {
  static const _key = 'navigation_voice';

  @override
  bool build() => ref.read(sharedPreferencesProvider).getBool(_key) ?? false;

  Future<void> set(bool on) async {
    state = on;
    await ref.read(sharedPreferencesProvider).setBool(_key, on);
  }
}
