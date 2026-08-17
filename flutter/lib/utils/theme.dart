import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../constants/accent_palettes.dart';

class AppColors {
  // SmartPay turquoise brand — #99E1D9 identity, deep teal for UI contrast.
  static const Color primary = Color(0xFF226D64);
  static const Color primaryLight = Color(0xFF99E1D9);
  static const Color primaryDeep = Color(0xFF0F2E2B);
  static const Color secondary = Color(0xFF1565C0);

  static const Color electricity = Color(0xFFF59E0B);
  static const Color water = Color(0xFF3B82F6);
  static const Color tv = Color(0xFF8B5CF6);
  static const Color tax = Color(0xFF6366F1);

  static const Color success = Color(0xFF2D7A4F);
  static const Color warning = Color(0xFFB45309);
  static const Color error = Color(0xFFB91C1C);
  static const Color info = Color(0xFF1565C0);

  static const Color backgroundLight = Color(0xFFF5F9F9);
  static const Color surfaceLight = Color(0xFFFFFFFF);
  static const Color cardLight = Color(0xFFFFFFFF);
  static const Color textPrimaryLight = Color(0xFF0F2E2B);
  static const Color textSecondaryLight = Color(0xFF5B716E);
  static const Color borderLight = Color(0xFFD5E8E5);
  static const Color inputLight = Color(0xFFEDF7F6);

  static const Color backgroundDark = Color(0xFF0E1615);
  static const Color surfaceDark = Color(0xFF192423);
  static const Color cardDark = Color(0xFF192423);
  static const Color textPrimaryDark = Color(0xFFEDF7F6);
  static const Color textSecondaryDark = Color(0xFF95B4B0);
  static const Color borderDark = Color(0xFF2A3C3A);
  static const Color inputDark = Color(0xFF13201F);
}

class AppRadius {
  static const double sm = 10;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
}

class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
}

class AppTypography {
  static TextStyle jakarta({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? letterSpacing,
    double? height,
  }) {
    return GoogleFonts.plusJakartaSans(
      fontSize: fontSize,
      fontWeight: fontWeight,
      color: color,
      letterSpacing: letterSpacing,
      height: height,
    );
  }

  /// Legacy alias — UI font is Plus Jakarta Sans in the redesign.
  static TextStyle inter({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? letterSpacing,
    double? height,
  }) =>
      jakarta(
        fontSize: fontSize,
        fontWeight: fontWeight,
        color: color,
        letterSpacing: letterSpacing,
        height: height,
      );

  static TextStyle mono({
    double? fontSize,
    FontWeight? fontWeight,
    Color? color,
    double? letterSpacing,
  }) {
    return GoogleFonts.jetBrainsMono(
      fontSize: fontSize,
      fontWeight: fontWeight ?? FontWeight.w500,
      color: color,
      letterSpacing: letterSpacing ?? -0.02,
    );
  }

  static TextTheme textTheme(Brightness brightness) {
    final primary =
        brightness == Brightness.dark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final secondary = brightness == Brightness.dark
        ? AppColors.textSecondaryDark
        : AppColors.textSecondaryLight;

    return TextTheme(
      headlineLarge: jakarta(
        fontSize: 28,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
        color: primary,
      ),
      headlineMedium: jakarta(
        fontSize: 22,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.4,
        color: primary,
      ),
      titleLarge: jakarta(
        fontSize: 18,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.3,
        color: primary,
      ),
      titleMedium: jakarta(
        fontSize: 16,
        fontWeight: FontWeight.w600,
        color: primary,
      ),
      bodyLarge: jakarta(fontSize: 16, fontWeight: FontWeight.w400, color: primary),
      bodyMedium: jakarta(fontSize: 14, fontWeight: FontWeight.w400, color: primary),
      bodySmall: jakarta(fontSize: 12, fontWeight: FontWeight.w400, color: secondary),
      labelLarge: jakarta(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.8,
        color: secondary,
      ),
      labelSmall: jakarta(
        fontSize: 11,
        fontWeight: FontWeight.w500,
        letterSpacing: 1.2,
        color: secondary,
      ),
    );
  }
}

class AppTheme {
  static ThemeData lightTheme([AccentPalette? accent]) =>
      _buildTheme(Brightness.light, accent ?? AccentPalettes.byId(AccentPalettes.defaultId));

  static ThemeData darkTheme([AccentPalette? accent]) =>
      _buildTheme(Brightness.dark, accent ?? AccentPalettes.byId(AccentPalettes.defaultId));

  static ThemeData _buildTheme(Brightness brightness, AccentPalette accent) {
    final isDark = brightness == Brightness.dark;
    final primary = isDark ? accent.light : accent.main;
    final onPrimary =
        primary.computeLuminance() > 0.45 ? const Color(0xFF0F2E2B) : Colors.white;
    final bg = isDark ? AppColors.backgroundDark : AppColors.backgroundLight;
    final surface = isDark ? AppColors.surfaceDark : AppColors.surfaceLight;
    final card = isDark ? AppColors.cardDark : AppColors.cardLight;
    final border = isDark ? AppColors.borderDark : AppColors.borderLight;
    final input = isDark ? AppColors.inputDark : AppColors.inputLight;
    final textPrimary =
        isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;
    final textSecondary =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      primaryColor: primary,
      scaffoldBackgroundColor: bg,
      canvasColor: bg,
      textTheme: AppTypography.textTheme(brightness),
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: primary,
        onPrimary: onPrimary,
        secondary: accent.deep,
        onSecondary: Colors.white,
        surface: surface,
        onSurface: textPrimary,
        error: AppColors.error,
        onError: Colors.white,
      ),
      extensions: [BrandThemeExtension(accent: accent)],
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        foregroundColor: textPrimary,
        elevation: 0,
        centerTitle: false,
        scrolledUnderElevation: 0,
        titleTextStyle: AppTypography.jakarta(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.4,
          color: textPrimary,
        ),
      ),
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: border.withValues(alpha: 0.6)),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: primary,
          foregroundColor: onPrimary,
          elevation: 0,
          minimumSize: const Size.fromHeight(52),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          textStyle: AppTypography.jakarta(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ).copyWith(
          shadowColor: WidgetStatePropertyAll(primary.withValues(alpha: 0.35)),
          overlayColor: WidgetStatePropertyAll(Colors.white.withValues(alpha: 0.08)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          side: BorderSide(color: border),
          minimumSize: const Size.fromHeight(52),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          textStyle: AppTypography.jakarta(
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: primary),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: input.withValues(alpha: isDark ? 0.5 : 1),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: BorderSide(color: primary, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
          borderSide: const BorderSide(color: AppColors.error),
        ),
        hintStyle: AppTypography.jakarta(fontSize: 14, color: textSecondary),
        labelStyle: AppTypography.jakarta(fontSize: 14, color: textSecondary),
      ),
      dividerTheme: DividerThemeData(color: border, thickness: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        titleTextStyle: AppTypography.jakarta(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          color: textPrimary,
        ),
        subtitleTextStyle: AppTypography.jakarta(fontSize: 13, color: textSecondary),
      ),
    );
  }
}

class BrandThemeExtension extends ThemeExtension<BrandThemeExtension> {
  const BrandThemeExtension({required this.accent});

  final AccentPalette accent;

  @override
  BrandThemeExtension copyWith({AccentPalette? accent}) =>
      BrandThemeExtension(accent: accent ?? this.accent);

  @override
  BrandThemeExtension lerp(ThemeExtension<BrandThemeExtension>? other, double t) {
    if (other is! BrandThemeExtension) return this;
    return other;
  }
}

extension BrandThemeContext on BuildContext {
  AccentPalette get brandAccent {
    final ext = Theme.of(this).extension<BrandThemeExtension>();
    return ext?.accent ?? AccentPalettes.byId(AccentPalettes.defaultId);
  }
}
