import 'package:flutter/material.dart';
import '../constants/app_branding.dart';
import '../utils/theme.dart';

/// Gradient brand mark used on login, splash, and other auth surfaces.
class AppBrandLogo extends StatelessWidget {
  const AppBrandLogo({
    super.key,
    this.banner = false,
  });

  /// Full-width banner (login) vs compact square (splash).
  final bool banner;

  @override
  Widget build(BuildContext context) {
    final label = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          AppBranding.primaryLine,
          style: TextStyle(
            fontSize: banner ? 22 : 18,
            fontWeight: FontWeight.w800,
            color: AppColors.primaryDeep,
            letterSpacing: 1.4,
            height: 1.1,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          AppBranding.secondaryLine,
          style: TextStyle(
            fontSize: banner ? 18 : 15,
            fontWeight: FontWeight.w600,
            color: AppColors.primaryDeep.withValues(alpha: 0.8),
            letterSpacing: 2.2,
            height: 1.1,
          ),
        ),
      ],
    );

    final decoration = BoxDecoration(
      gradient: const LinearGradient(
        colors: [AppColors.primaryLight, Color(0xFFC9EDE9)],
      ),
      borderRadius: BorderRadius.circular(banner ? 20 : 20),
      boxShadow: [
        BoxShadow(
          color: AppColors.primaryLight.withAlpha(90),
          blurRadius: 20,
          offset: const Offset(0, 8),
        ),
      ],
    );

    if (banner) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        decoration: decoration,
        child: Center(child: label),
      );
    }

    return Container(
      width: 120,
      height: 120,
      decoration: decoration,
      alignment: Alignment.center,
      child: label,
    );
  }
}
