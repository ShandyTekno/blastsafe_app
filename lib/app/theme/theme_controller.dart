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

enum BlastFontFamilyPreference {
  plusJakartaSans,
  roboto,
  inter,
  system;

  String get label {
    switch (this) {
      case BlastFontFamilyPreference.plusJakartaSans:
        return 'Plus Jakarta Sans';
      case BlastFontFamilyPreference.roboto:
        return 'Roboto';
      case BlastFontFamilyPreference.inter:
        return 'Inter';
      case BlastFontFamilyPreference.system:
        return 'Font Sistem';
    }
  }

  String? get fontFamily {
    switch (this) {
      case BlastFontFamilyPreference.plusJakartaSans:
        return 'PlusJakartaSans';
      case BlastFontFamilyPreference.roboto:
        return 'Roboto';
      case BlastFontFamilyPreference.inter:
        return 'Inter';
      case BlastFontFamilyPreference.system:
        return null;
    }
  }
}

enum BlastTextSizePreference {
  small,
  standard,
  large,
  extraLarge;

  String get label {
    switch (this) {
      case BlastTextSizePreference.small:
        return 'Kecil';
      case BlastTextSizePreference.standard:
        return 'Standar';
      case BlastTextSizePreference.large:
        return 'Besar';
      case BlastTextSizePreference.extraLarge:
        return 'Sangat Besar';
    }
  }

  double get scaleFactor {
    switch (this) {
      case BlastTextSizePreference.small:
        return 0.90;
      case BlastTextSizePreference.standard:
        return 1.00;
      case BlastTextSizePreference.large:
        return 1.12;
      case BlastTextSizePreference.extraLarge:
        return 1.24;
    }
  }
}

class ThemeController extends ChangeNotifier {
  static const String _prefKey = 'blastsafe_theme_preference_v1';
  static const String _fontPrefKey = 'blastsafe_font_family_v1';
  static const String _textSizePrefKey = 'blastsafe_text_size_v1';

  BlastThemePreference _preference = BlastThemePreference.light;
  BlastFontFamilyPreference _fontFamily =
      BlastFontFamilyPreference.plusJakartaSans;
  BlastTextSizePreference _textSize = BlastTextSizePreference.standard;
  bool _initialized = false;

  BlastThemePreference get preference => _preference;
  BlastFontFamilyPreference get fontFamily => _fontFamily;
  BlastTextSizePreference get textSize => _textSize;
  double get textScaleFactor => _textSize.scaleFactor;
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
      final savedFont = prefs.getString(_fontPrefKey);
      _fontFamily = BlastFontFamilyPreference.values.firstWhere(
        (f) => f.name == savedFont,
        orElse: () => BlastFontFamilyPreference.plusJakartaSans,
      );
      final savedSize = prefs.getString(_textSizePrefKey);
      _textSize = BlastTextSizePreference.values.firstWhere(
        (s) => s.name == savedSize,
        orElse: () => BlastTextSizePreference.standard,
      );
    } catch (_) {
      _preference = BlastThemePreference.light;
      _fontFamily = BlastFontFamilyPreference.plusJakartaSans;
      _textSize = BlastTextSizePreference.standard;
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

  Future<void> setFontFamily(BlastFontFamilyPreference next) async {
    if (_fontFamily == next) return;
    _fontFamily = next;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_fontPrefKey, next.name);
    } catch (_) {}
  }

  Future<void> setTextSize(BlastTextSizePreference next) async {
    if (_textSize == next) return;
    _textSize = next;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_textSizePrefKey, next.name);
    } catch (_) {}
  }

  Future<void> resetToDefaults() async {
    _preference = BlastThemePreference.light;
    _fontFamily = BlastFontFamilyPreference.plusJakartaSans;
    _textSize = BlastTextSizePreference.standard;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, _preference.name);
      await prefs.setString(_fontPrefKey, _fontFamily.name);
      await prefs.setString(_textSizePrefKey, _textSize.name);
    } catch (_) {}
  }

  Future<void> toggleDarkMode(bool enabled) {
    return setPreference(
      enabled ? BlastThemePreference.dark : BlastThemePreference.light,
    );
  }
}
