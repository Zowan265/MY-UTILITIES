import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppThemeMode { light, dark, system }

enum AppColorScheme { green, blue, purple, orange }

class ThemeService extends ChangeNotifier {
  static final ThemeService _instance = ThemeService._internal();
  static ThemeService get instance => _instance;
  ThemeService._internal();

  static const _themeModeKey = 'theme_mode';
  static const _colorSchemeKey = 'color_scheme';

  AppThemeMode _themeMode = AppThemeMode.light;
  AppColorScheme _colorScheme = AppColorScheme.green;

  AppThemeMode get themeMode => _themeMode;
  AppColorScheme get colorScheme => _colorScheme;

  ThemeMode get flutterThemeMode {
    switch (_themeMode) {
      case AppThemeMode.dark:
        return ThemeMode.dark;
      case AppThemeMode.system:
        return ThemeMode.system;
      case AppThemeMode.light:
      default:
        return ThemeMode.light;
    }
  }

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    final modeIndex = prefs.getInt(_themeModeKey) ?? 0;
    final schemeIndex = prefs.getInt(_colorSchemeKey) ?? 0;
    _themeMode =
        AppThemeMode.values[modeIndex.clamp(0, AppThemeMode.values.length - 1)];
    _colorScheme = AppColorScheme
        .values[schemeIndex.clamp(0, AppColorScheme.values.length - 1)];
  }

  Future<void> setThemeMode(AppThemeMode mode) async {
    _themeMode = mode;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_themeModeKey, mode.index);
    notifyListeners();
  }

  Future<void> setColorScheme(AppColorScheme scheme) async {
    _colorScheme = scheme;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_colorSchemeKey, scheme.index);
    notifyListeners();
  }

  // Primary colors per scheme
  Color get primaryColor {
    switch (_colorScheme) {
      case AppColorScheme.blue:
        return const Color(0xFF1565C0);
      case AppColorScheme.purple:
        return const Color(0xFF6D28D9);
      case AppColorScheme.orange:
        return const Color(0xFFD97706);
      case AppColorScheme.green:
      default:
        return const Color(0xFF2E7D32);
    }
  }

  Color get primaryDarkColor {
    switch (_colorScheme) {
      case AppColorScheme.blue:
        return const Color(0xFF0D47A1);
      case AppColorScheme.purple:
        return const Color(0xFF4C1D95);
      case AppColorScheme.orange:
        return const Color(0xFF92400E);
      case AppColorScheme.green:
      default:
        return const Color(0xFF1B5E20);
    }
  }

  Color get accentColor {
    switch (_colorScheme) {
      case AppColorScheme.blue:
        return const Color(0xFF42A5F5);
      case AppColorScheme.purple:
        return const Color(0xFF8B5CF6);
      case AppColorScheme.orange:
        return const Color(0xFFF59E0B);
      case AppColorScheme.green:
      default:
        return const Color(0xFF4CAF50);
    }
  }

  String get schemeName {
    switch (_colorScheme) {
      case AppColorScheme.blue:
        return 'Ocean Blue';
      case AppColorScheme.purple:
        return 'Royal Purple';
      case AppColorScheme.orange:
        return 'Amber Gold';
      case AppColorScheme.green:
      default:
        return 'Forest Green';
    }
  }

  String get themeModeName {
    switch (_themeMode) {
      case AppThemeMode.dark:
        return 'Dark';
      case AppThemeMode.system:
        return 'System';
      case AppThemeMode.light:
      default:
        return 'Light';
    }
  }
}
