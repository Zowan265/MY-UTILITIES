import 'dart:ui';

import 'package:flutter/material.dart';
import '../utils/theme.dart';

/// Soft branded backdrop for auth flows and main shell.
class AppBackground extends StatelessWidget {
  const AppBackground({
    super.key,
    required this.child,
    this.subtle = false,
  });

  final Widget child;
  final bool subtle;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return DecoratedBox(
      decoration: boxDecoration(isDark: isDark, subtle: subtle),
      child: Stack(
        fit: StackFit.expand,
        children: [
          ..._accentOrbs(isDark: isDark, subtle: subtle),
          child,
        ],
      ),
    );
  }

  static BoxDecoration boxDecoration({
    required bool isDark,
    bool subtle = false,
  }) {
    if (isDark) {
      return BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: subtle
              ? [
                  const Color(0xFF0F0D14),
                  AppColors.backgroundDark,
                  AppColors.backgroundDark,
                ]
              : [
                  const Color(0xFF151022),
                  AppColors.backgroundDark,
                  const Color(0xFF0A0A0F),
                ],
        ),
      );
    }

    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: subtle
            ? [
                const Color(0xFFFAFAFC),
                AppColors.backgroundLight,
              ]
            : [
                const Color(0xFFF5F0FF),
                AppColors.backgroundLight,
                const Color(0xFFF8FAFC),
              ],
      ),
    );
  }

  static List<Widget> _accentOrbs({required bool isDark, required bool subtle}) {
    final primaryAlpha = isDark ? (subtle ? 0.1 : 0.16) : (subtle ? 0.05 : 0.08);
    final utilityAlpha = isDark ? (subtle ? 0.06 : 0.1) : (subtle ? 0.04 : 0.06);

    return [
      Positioned(
        top: -100,
        right: -60,
        child: _Orb(size: 240, color: AppColors.primary.withValues(alpha: primaryAlpha)),
      ),
      Positioned(
        top: 180,
        left: -80,
        child: _Orb(size: 180, color: AppColors.electricity.withValues(alpha: utilityAlpha)),
      ),
      if (!subtle)
        Positioned(
          bottom: 120,
          right: -40,
          child: _Orb(size: 200, color: AppColors.water.withValues(alpha: utilityAlpha)),
        ),
    ];
  }
}

class _Orb extends StatelessWidget {
  const _Orb({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }
}

/// Transparent scaffold on top of [AppBackground] for auth-style pages.
class AuthScreenShell extends StatelessWidget {
  const AuthScreenShell({
    super.key,
    required this.child,
    this.appBar,
  });

  final Widget child;
  final PreferredSizeWidget? appBar;

  @override
  Widget build(BuildContext context) {
    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: true,
        appBar: appBar,
        body: child,
      ),
    );
  }
}

/// Frosted card for forms on gradient backgrounds.
class AuthFormCard extends StatelessWidget {
  const AuthFormCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(24),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          width: double.infinity,
          padding: padding,
          decoration: BoxDecoration(
            color: isDark
                ? AppColors.cardDark.withValues(alpha: 0.85)
                : Colors.white.withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.08)
                  : Colors.white.withValues(alpha: 0.9),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: isDark ? 0.08 : 0.05),
                blurRadius: 32,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}
