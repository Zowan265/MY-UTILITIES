import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// THEME LOCK: light — source: domain signal (consumer fintech, trust, outdoor legibility)
// Scaffold.backgroundColor = AppTheme.backgroundLight — ALL screens

class AppTheme {
  // Turquoise brand #99E1D9 — deep teal is the readable UI primary
  static const Color primary = Color(0xFF226D64);
  static const Color primaryDark = Color(0xFF0F2E2B);
  static const Color primaryContainer = Color(0xFF99E1D9);
  static const Color secondary = Color(0xFF1565C0);
  static const Color secondaryContainer = Color(0xFFBBDEFB);
  static const Color accent = Color(0xFF99E1D9);

  // Semantic colors
  static const Color success = Color(0xFF2D7A4F);
  static const Color warning = Color(0xFFB45309);
  static const Color error = Color(0xFFB91C1C);
  static const Color pending = Color(0xFF1565C0);

  // Light surfaces
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color backgroundLight = Color(0xFFF5F9F9);
  static const Color surfaceVariantLight = Color(0xFFEDF7F6);

  // Dark surfaces
  static const Color surfaceDark = Color(0xFF192423);
  static const Color backgroundDark = Color(0xFF0E1615);

  // Text colors
  static const Color textMuted = Color(0xFF9E9E9E);
  static const Color textSecondary = Color(0xFF616161);

  static ThemeData buildLightTheme(Color primaryColor, Color accentColor) {
    final primaryContainer = Color.alphaBlend(
      primaryColor.withAlpha(51),
      Colors.white,
    );
    final onPrimary = primaryColor.computeLuminance() > 0.45
        ? const Color(0xFF0F2E2B)
        : Colors.white;
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.light(
        primary: primaryColor,
        onPrimary: onPrimary,
        primaryContainer: primaryContainer,
        onPrimaryContainer: primaryColor.withAlpha(220),
        secondary: secondary,
        onSecondary: Colors.white,
        secondaryContainer: secondaryContainer,
        onSecondaryContainer: const Color(0xFF0D47A1),
        surface: surfaceLight,
        onSurface: const Color(0xFF1A1A1A),
        surfaceContainerHighest: surfaceVariantLight,
        onSurfaceVariant: const Color(0xFF424242),
        error: error,
        onError: Colors.white,
        outline: const Color(0xFFBDBDBD),
        outlineVariant: const Color(0xFFE0E0E0),
      ),
      textTheme: GoogleFonts.plusJakartaSansTextTheme(
        TextTheme(
          displayLarge: const TextStyle(
            fontSize: 36,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.5,
          ),
          displayMedium: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.3,
          ),
          displaySmall: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
          headlineLarge: const TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w600,
          ),
          headlineMedium: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
          ),
          headlineSmall: const TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
          titleLarge: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
          titleMedium: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w600,
          ),
          titleSmall: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
          bodyLarge: const TextStyle(fontSize: 14, fontWeight: FontWeight.w400),
          bodyMedium: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w400,
          ),
          bodySmall: const TextStyle(fontSize: 12, fontWeight: FontWeight.w400),
          labelLarge: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.2,
          ),
          labelMedium: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.3,
          ),
          labelSmall: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.4,
          ),
        ),
      ),
      scaffoldBackgroundColor: backgroundLight,
      appBarTheme: AppBarThemeData(
        backgroundColor: surfaceLight,
        elevation: 0,
        scrolledUnderElevation: 1,
        centerTitle: false,
        titleTextStyle: GoogleFonts.plusJakartaSans(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: const Color(0xFF1A1A1A),
        ),
        iconTheme: const IconThemeData(color: Color(0xFF1A1A1A)),
      ),
      cardTheme: CardThemeData(
        color: surfaceLight,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        margin: EdgeInsets.zero,
      ),
      inputDecorationTheme: InputDecorationThemeData(
        filled: true,
        fillColor: const Color(0xFFF5F5F5),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: primaryColor, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: error, width: 2),
        ),
        labelStyle: const TextStyle(color: Color(0xFF757575), fontSize: 14),
        hintStyle: const TextStyle(color: Color(0xFFBDBDBD), fontSize: 14),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primaryColor,
          foregroundColor: onPrimary,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
          padding: const EdgeInsets.symmetric(vertical: 16),
          textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surfaceLight,
        indicatorColor: primaryContainer,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: primaryColor,
            );
          }
          return const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w400,
            color: Color(0xFF9E9E9E),
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: primaryColor, size: 24);
          }
          return const IconThemeData(color: Color(0xFF9E9E9E), size: 24);
        }),
      ),
    );
  }

  static ThemeData buildDarkTheme(Color primaryColor, Color accentColor) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.dark(
        primary: accentColor,
        onPrimary: accentColor.computeLuminance() > 0.45
            ? const Color(0xFF0F2E2B)
            : Colors.white,
        primaryContainer: primaryColor.withAlpha(80),
        onPrimaryContainer: const Color(0xFF0F2E2B),
        secondary: const Color(0xFF42A5F5),
        onSecondary: Colors.white,
        surface: surfaceDark,
        onSurface: const Color(0xFFE6E6E6),
        surfaceContainerHighest: const Color(0xFF202C2B),
        error: const Color(0xFFCF6679),
        onError: Colors.white,
        outline: const Color(0xFF6A6A6A),
        outlineVariant: const Color(0xFF3A3A3A),
      ),
      scaffoldBackgroundColor: backgroundDark,
      textTheme: GoogleFonts.plusJakartaSansTextTheme(),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surfaceDark,
        indicatorColor: primaryColor.withAlpha(80),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: accentColor,
            );
          }
          return const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w400,
            color: Color(0xFF9E9E9E),
          );
        }),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: accentColor, size: 24);
          }
          return const IconThemeData(color: Color(0xFF9E9E9E), size: 24);
        }),
      ),
    );
  }

  // Keep static getters for backward compatibility
  static ThemeData get lightTheme => buildLightTheme(primary, accent);
  static ThemeData get darkTheme => buildDarkTheme(primary, accent);
}
