// lib/app/theme/theme_controller.dart
// Controller tema mandiri BlastSafe 2.0: hanya mendukung Mode Terang (default)
// dan Mode Gelap, tanpa mengikuti tema sistem perangkat Android.

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum BlastThemePreference {
  light,
  dark,
  system;

  String get label {
    switch (this) {
      case BlastThemePreference.light:
        return 'Mode Terang';
      case BlastThemePreference.dark:
        return 'Mode Gelap';
      case BlastThemePreference.system:
        return 'Mengikuti Sistem';
    }
  }

  ThemeMode get themeMode {
    switch (this) {
      case BlastThemePreference.light:
        return ThemeMode.light;
      case BlastThemePreference.dark:
        return ThemeMode.dark;
      case BlastThemePreference.system:
        return ThemeMode.system;
    }
  }
}

class ThemeController extends ChangeNotifier {
  static const String _prefKey = 'blastsafe_theme_preference_v1';

  BlastThemePreference _preference = BlastThemePreference.light;
  bool _initialized = false;

  BlastThemePreference get preference => _preference;
  ThemeMode get themeMode => _preference.themeMode;
  bool get isDark => _preference == BlastThemePreference.dark;
  bool get isInitialized => _initialized;

  Future<void> initialize() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefKey);
      _preference = switch (saved) {
        'dark' => BlastThemePreference.dark,
        'system' => BlastThemePreference.system,
        _ => BlastThemePreference.light,
      };
    } catch (_) {
      _preference = BlastThemePreference.light;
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

  Future<void> toggleDarkMode(bool enabled) {
    return setPreference(
      enabled ? BlastThemePreference.dark : BlastThemePreference.light,
    );
  }
}
