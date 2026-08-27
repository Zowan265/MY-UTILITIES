import 'package:flutter/material.dart';
import '../utils/theme.dart';

/// Brand mark used on login, splash, and other auth surfaces.
class AppBrandLogo extends StatelessWidget {
  const AppBrandLogo({
    super.key,
    this.banner = false,
  });

  /// Full-width lockup (login) vs compact app icon (splash).
  final bool banner;

  @override
  Widget build(BuildContext context) {
    if (banner) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: AppColors.primaryLight.withAlpha(90),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: Image.asset(
          'assets/icon/logo_lockup.png',
          height: 168,
          fit: BoxFit.contain,
        ),
      );
    }

    return Container(
      width: 120,
      height: 120,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryLight.withAlpha(90),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: Image.asset(
          'assets/icon/app_icon.png',
          width: 120,
          height: 120,
          fit: BoxFit.cover,
        ),
      ),
    );
  }
}
