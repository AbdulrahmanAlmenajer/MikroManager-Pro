import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const _kThemeKey = 'user_theme_mode';
const _kBrandPresetKey = 'user_brand_preset';

/// Dynamic brand color themes inspired by modern operator dashboards
/// (Teal default, Burgundy/Maroon, Royal Blue, Emerald, Purple, Slate).
enum AppBrandPreset {
  teal(
    id: 'teal',
    label: 'تيركوازي ملكي',
    primary: Color(0xFF0E6E74),
    secondary: Color(0xFF10B981),
    gradientColors: [Color(0xFF0F766E), Color(0xFF155E75), Color(0xFF1D64D8)],
  ),
  burgundy(
    id: 'burgundy',
    label: 'عنابي فاخر',
    primary: Color(0xFF7C1D3F),
    secondary: Color(0xFFBE185D),
    gradientColors: [Color(0xFF6B1535), Color(0xFF831843), Color(0xFF9D174D)],
  ),
  royalBlue(
    id: 'royalBlue',
    label: 'أزرق بحري',
    primary: Color(0xFF1D4ED8),
    secondary: Color(0xFF0284C7),
    gradientColors: [Color(0xFF1E3A8A), Color(0xFF1D4ED8), Color(0xFF0284C7)],
  ),
  emerald(
    id: 'emerald',
    label: 'زمردي داكن',
    primary: Color(0xFF047857),
    secondary: Color(0xFF10B981),
    gradientColors: [Color(0xFF064E3B), Color(0xFF047857), Color(0xFF0D9488)],
  ),
  purple(
    id: 'purple',
    label: 'بنفسجي عصري',
    primary: Color(0xFF6D28D9),
    secondary: Color(0xFF8B5CF6),
    gradientColors: [Color(0xFF4C1D95), Color(0xFF6D28D9), Color(0xFF7C3AED)],
  ),
  slate(
    id: 'slate',
    label: 'كحلي احترافي',
    primary: Color(0xFF1E293B),
    secondary: Color(0xFF0EA5E9),
    gradientColors: [Color(0xFF0F172A), Color(0xFF1E293B), Color(0xFF334155)],
  );

  final String id;
  final String label;
  final Color primary;
  final Color secondary;
  final List<Color> gradientColors;

  const AppBrandPreset({
    required this.id,
    required this.label,
    required this.primary,
    required this.secondary,
    required this.gradientColors,
  });

  static AppBrandPreset fromId(String? id) {
    return AppBrandPreset.values.firstWhere(
      (p) => p.id == id,
      orElse: () => AppBrandPreset.teal,
    );
  }
}

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  final FlutterSecureStorage _storage;

  ThemeModeNotifier(this._storage) : super(ThemeMode.system) {
    _loadTheme();
  }

  Future<void> _loadTheme() async {
    try {
      final saved = await _storage.read(key: _kThemeKey);
      if (saved == 'dark') {
        state = ThemeMode.dark;
      } else if (saved == 'light') {
        state = ThemeMode.light;
      } else {
        state = ThemeMode.system;
      }
    } on Object catch (_) {}
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    try {
      final val = mode == ThemeMode.dark
          ? 'dark'
          : mode == ThemeMode.light
              ? 'light'
              : 'system';
      await _storage.write(key: _kThemeKey, value: val);
    } on Object catch (_) {}
  }

  void toggleTheme() {
    if (state == ThemeMode.dark) {
      setThemeMode(ThemeMode.light);
    } else {
      setThemeMode(ThemeMode.dark);
    }
  }
}

class BrandPresetNotifier extends StateNotifier<AppBrandPreset> {
  final FlutterSecureStorage _storage;

  BrandPresetNotifier(this._storage) : super(AppBrandPreset.teal) {
    _load();
  }

  Future<void> _load() async {
    try {
      final saved = await _storage.read(key: _kBrandPresetKey);
      state = AppBrandPreset.fromId(saved);
    } on Object catch (_) {}
  }

  Future<void> setPreset(AppBrandPreset preset) async {
    state = preset;
    try {
      await _storage.write(key: _kBrandPresetKey, value: preset.id);
    } on Object catch (_) {}
  }
}

final themeModeProvider =
    StateNotifierProvider<ThemeModeNotifier, ThemeMode>((ref) {
  const storage = FlutterSecureStorage();
  return ThemeModeNotifier(storage);
});

final brandPresetProvider =
    StateNotifierProvider<BrandPresetNotifier, AppBrandPreset>((ref) {
  const storage = FlutterSecureStorage();
  return BrandPresetNotifier(storage);
});
