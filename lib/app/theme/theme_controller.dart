// lib/app/theme/theme_controller.dart
// Controller tema terpusat BlastSafe 2.0 (Terang, Gelap, Mengikuti Sistem)
// dengan persistensi SharedPreferences.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum BlastThemePreference {
  system,
  light,
  dark;

  String get label {
    switch (this) {
      case BlastThemePreference.system:
        return 'Mengikuti Sistem';
      case BlastThemePreference.light:
        return 'Mode Terang';
      case BlastThemePreference.dark:
        return 'Mode Gelap';
    }
  }

  ThemeMode get themeMode {
    switch (this) {
      case BlastThemePreference.system:
        return ThemeMode.system;
      case BlastThemePreference.light:
        return ThemeMode.light;
      case BlastThemePreference.dark:
        return ThemeMode.dark;
    }
  }
}

class ThemeController extends ChangeNotifier {
  static const String _prefKey = 'blastsafe_theme_preference_v1';

  BlastThemePreference _preference = BlastThemePreference.system;
  bool _initialized = false;

  BlastThemePreference get preference => _preference;
  ThemeMode get themeMode => _preference.themeMode;
  bool get isInitialized => _initialized;

  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      _preference = switch (saved) {
        'light' => BlastThemePreference.light,
        'dark' => BlastThemePreference.dark,
        _ => BlastThemePreference.system,
      };
    } catch (_) {
      _preference = BlastThemePreference.system;
    } finally {
      _initialized = true;
      notifyListeners();
    }
  }

  Future<void> setPreference(BlastThemePreference next) async {
    if (_preference == next) return;
    _preference = next;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, next.name);
    } catch (_) {}
  }
}
