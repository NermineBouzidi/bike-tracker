import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Map looks shared by the Map tab and the trip detail screen.
/// 0 = Standard (streets, labels in Latin letters), 1 = Satellite, 2 = Terrain.
class MapTiles {
  static const names = ['Standard', 'Satellite', 'Terrain'];
  static const _key = 'pref_map_style';

  static final ValueNotifier<int> style = ValueNotifier<int>(0);
  static bool _loaded = false;

  /// Reads the saved choice once.
  static Future<void> ensureLoaded() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final p = await SharedPreferences.getInstance();
      style.value = (p.getInt(_key) ?? 0).clamp(0, 2);
    } catch (_) {}
  }

  /// Changes the look everywhere and remembers it.
  static Future<void> setStyle(int v) async {
    _loaded = true;
    style.value = v.clamp(0, 2);
    try {
      (await SharedPreferences.getInstance()).setInt(_key, style.value);
    } catch (_) {}
  }

  static TileLayer layer(BuildContext context, int s) {
    switch (s) {
      case 1:
        return TileLayer(
          urlTemplate:
              'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
          userAgentPackageName: 'com.example.bike_tracker',
          maxNativeZoom: 18,
        );
      case 2:
        return TileLayer(
          urlTemplate:
              'https://server.arcgisonline.com/ArcGIS/rest/services/World_Topo_Map/MapServer/tile/{z}/{y}/{x}',
          userAgentPackageName: 'com.example.bike_tracker',
          maxNativeZoom: 18,
        );
      default:
        // Esri World Street Map: free to display, no key, names in Latin letters.
        return TileLayer(
          urlTemplate:
              'https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}',
          userAgentPackageName: 'com.example.bike_tracker',
          maxNativeZoom: 19,
        );
    }
  }

  static List<SourceAttribution> attribution(int s) =>
      [const TextSourceAttribution('Tiles © Esri')];
}