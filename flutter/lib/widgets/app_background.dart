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

  /// Lighter treatment for tab screens (less contrast than login).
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
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: subtle
              ? [
                  const Color(0xFF12101A),
                  AppColors.backgroundDark,
                  const Color(0xFF0D1117),
                ]
              : [
                  const Color(0xFF1A1033),
                  AppColors.backgroundDark,
                  const Color(0xFF0F172A),
                ],
        ),
      );
    }

    return BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: subtle
            ? [
                const Color(0xFFFAFAFC),
                AppColors.backgroundLight,
                const Color(0xFFF8FAFC),
              ]
            : [
                const Color(0xFFF3E8FF),
                AppColors.backgroundLight,
                const Color(0xFFEFF6FF),
              ],
      ),
    );
  }

  static List<Widget> _accentOrbs({required bool isDark, required bool subtle}) {
    final primary = AppColors.primary.withValues(
      alpha: isDark ? (subtle ? 0.14 : 0.22) : (subtle ? 0.08 : 0.14),
    );
    final secondary = AppColors.secondary.withValues(
      alpha: isDark ? (subtle ? 0.1 : 0.16) : (subtle ? 0.06 : 0.1),
    );

    return [
      Positioned(
        top: -80,
        right: -40,
        child: _Orb(size: 220, color: primary),
      ),
      Positioned(
        top: 120,
        left: -60,
        child: _Orb(size: 160, color: secondary),
      ),
      Positioned(
        bottom: -100,
        right: -20,
        child: _Orb(size: 200, color: secondary),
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
          color: color,
          boxShadow: [
            BoxShadow(
              color: color,
              blurRadius: size * 0.45,
              spreadRadius: size * 0.05,
            ),
          ],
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
    this.padding = const EdgeInsets.all(20),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: Container(
        width: double.infinity,
        padding: padding,
        decoration: BoxDecoration(
          color: isDark
              ? AppColors.cardDark.withValues(alpha: 0.92)
              : Colors.white.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isDark
                ? AppColors.borderDark.withValues(alpha: 0.8)
                : Colors.white.withValues(alpha: 0.9),
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: isDark ? 0.12 : 0.06),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: child,
      ),
    );
  }
}
