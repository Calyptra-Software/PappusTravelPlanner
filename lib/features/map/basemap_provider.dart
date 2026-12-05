import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/settings/locale_provider.dart'
    show sharedPreferencesProvider;
import 'basemap.dart';

/// The style every map is drawn in, remembered across launches.
///
/// One answer for the whole app, like the theme: it says how this person likes
/// their maps, and belongs to the device rather than to a trip, so it stays out
/// of the database and out of a `.tpt`. Stored by [Basemap.id].
final basemapProvider = NotifierProvider<BasemapController, Basemap>(
  BasemapController.new,
);

class BasemapController extends Notifier<Basemap> {
  static const _key = 'map_basemap';

  @override
  Basemap build() => basemapById(
    ref.read(sharedPreferencesProvider).getString(_key),
    web: kIsWeb,
    custom: ref.watch(customTileServerProvider),
  );

  Future<void> set(Basemap basemap) async {
    if (basemap == state) return;
    state = basemap;
    await ref.read(sharedPreferencesProvider).setString(_key, basemap.id);
  }
}

/// The style drawn from the user's own tile server, or null while none is set;
/// remembered like the style, by its address.
///
/// The one setting that frees the map from every server the app names: a tile
/// server is self-hostable, and with one set here no map needs any of them.
final customTileServerProvider =
    NotifierProvider<CustomTileServerController, RasterBasemap?>(
      CustomTileServerController.new,
    );

class CustomTileServerController extends Notifier<RasterBasemap?> {
  static const _key = 'map_tile_server';

  @override
  RasterBasemap? build() {
    final stored = parseTileTemplate(
      ref.read(sharedPreferencesProvider).getString(_key) ?? '',
    );
    return stored == null ? null : customBasemap(stored);
  }

  /// Draws the style from [urlTemplate], as [parseTileTemplate] accepted it,
  /// from now on; null removes it, and the map goes back to the default style
  /// if it was on it. Picking it is [BasemapController.set]'s, which depends
  /// on this.
  Future<void> set(String? urlTemplate) async {
    final prefs = ref.read(sharedPreferencesProvider);
    if (urlTemplate == null) {
      state = null;
      await prefs.remove(_key);
      return;
    }
    if (urlTemplate == state?.urlTemplate) return;
    state = customBasemap(urlTemplate);
    await prefs.setString(_key, urlTemplate);
  }
}

/// The overlays drawn on every map, in drawing order, remembered like the style.
final mapOverlaysProvider =
    NotifierProvider<MapOverlaysController, List<MapOverlay>>(
      MapOverlaysController.new,
    );

class MapOverlaysController extends Notifier<List<MapOverlay>> {
  static const _key = 'map_overlays';

  @override
  List<MapOverlay> build() => mapOverlaysByIds(
    ref.read(sharedPreferencesProvider).getStringList(_key) ?? const [],
  );

  Future<void> set(MapOverlay overlay, {required bool on}) async {
    final ids = {for (final current in state) current.id};
    on ? ids.add(overlay.id) : ids.remove(overlay.id);
    state = mapOverlaysByIds(ids);
    await ref.read(sharedPreferencesProvider).setStringList(_key, [
      for (final current in state) current.id,
    ]);
  }
}
