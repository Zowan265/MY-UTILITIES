import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

class LanguageProvider extends ChangeNotifier {
  static const String _languageKey = 'language_code';
  
  Locale _locale = const Locale('en');
  bool _initialized = false;

  Locale get locale => _locale;
  bool get initialized => _initialized;

  static const List<Locale> supportedLocales = [
    Locale('en'), // English
    Locale('ny'), // Chichewa
  ];

  static const Map<String, String> languageNames = {
    'en': 'English',
    'ny': 'Chichewa',
  };

  Future<void> initialize() async {
    if (_initialized) return;
    
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString(_languageKey) ?? 'en';
    _locale = Locale(code);
    _initialized = true;
    notifyListeners();
  }

  Future<void> setLocale(Locale locale) async {
    if (!supportedLocales.contains(locale)) return;
    
    _locale = locale;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_languageKey, locale.languageCode);
    notifyListeners();
  }

  String getLanguageName(String code) {
    return languageNames[code] ?? code;
  }

  String get currentLanguageName => languageNames[_locale.languageCode] ?? 'English';
}
