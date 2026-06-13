import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../utils/theme.dart';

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
          CustomPaint(
            painter: _StaticWallpaperPainter(isDark: isDark, subtle: subtle),
          ),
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
                  const Color(0xFF0C0C0E),
                  AppColors.backgroundDark,
                  const Color(0xFF111118),
                ]
              : [
                  const Color(0xFF120A24),
                  AppColors.backgroundDark,
                  const Color(0xFF0A0F1A),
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
                const Color(0xFFF8F8FA),
                AppColors.backgroundLight,
                const Color(0xFFF4F6FA),
              ]
            : [
                const Color(0xFFEDE4FF),
                AppColors.backgroundLight,
                const Color(0xFFE8F0FF),
              ],
      ),
    );
  }
}

/// Fixed decorative wallpaper — no animated or floating elements.
class _StaticWallpaperPainter extends CustomPainter {
  const _StaticWallpaperPainter({required this.isDark, required this.subtle});

  final bool isDark;
  final bool subtle;

  @override
  void paint(Canvas canvas, Size size) {
    _paintBlooms(canvas, size);
    _paintGrid(canvas, size);
    _paintAccentLines(canvas, size);
  }

  void _paintBlooms(Canvas canvas, Size size) {
    final blooms = [
      (Offset(size.width * 0.85, size.height * 0.08), size.width * 0.55, AppColors.primary),
      (Offset(size.width * 0.05, size.height * 0.35), size.width * 0.45, AppColors.secondary),
      (Offset(size.width * 0.75, size.height * 0.72), size.width * 0.5, AppColors.primaryLight),
      (Offset(size.width * 0.15, size.height * 0.88), size.width * 0.4, AppColors.secondary),
    ];

    for (final (center, radius, color) in blooms) {
      final alpha = isDark ? (subtle ? 0.1 : 0.16) : (subtle ? 0.06 : 0.1);
      final paint = Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: alpha),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, paint);
    }
  }

  void _paintGrid(Canvas canvas, Size size) {
    const spacing = 28.0;
    final dotPaint = Paint()
      ..color = (isDark ? Colors.white : AppColors.primary).withValues(
        alpha: isDark ? 0.04 : 0.06,
      );

    for (var x = 0.0; x < size.width; x += spacing) {
      for (var y = 0.0; y < size.height; y += spacing) {
        canvas.drawCircle(Offset(x, y), 1.0, dotPaint);
      }
    }
  }

  void _paintAccentLines(Canvas canvas, Size size) {
    final linePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = AppColors.primary.withValues(alpha: isDark ? 0.06 : 0.05);

    final path = Path();
    for (var i = 0; i < 6; i++) {
      final startY = size.height * (0.12 + i * 0.14);
      path.moveTo(0, startY);
      path.quadraticBezierTo(
        size.width * 0.5,
        startY + (i.isEven ? 40 : -40),
        size.width,
        startY + (i.isEven ? 20 : -20),
      );
    }
    canvas.drawPath(path, linePaint);

    // Subtle diagonal watermark band
    canvas.save();
    canvas.translate(size.width * 0.5, size.height * 0.42);
    canvas.rotate(-math.pi / 6);
    final bandRect = Rect.fromCenter(
      center: Offset.zero,
      width: size.width * 1.4,
      height: size.height * 0.35,
    );
    final bandPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [
          AppColors.primary.withValues(alpha: isDark ? 0.03 : 0.02),
          AppColors.primary.withValues(alpha: isDark ? 0.08 : 0.05),
          AppColors.primary.withValues(alpha: isDark ? 0.03 : 0.02),
        ],
      ).createShader(bandRect);
    canvas.drawRect(bandRect, bandPaint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _StaticWallpaperPainter oldDelegate) {
    return oldDelegate.isDark != isDark || oldDelegate.subtle != subtle;
  }
}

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
