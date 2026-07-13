import 'dart:ui';

import 'package:flutter/material.dart';
import '../constants/accent_palettes.dart';
import '../utils/theme.dart';

/// Floating pill nav with center Pay FAB — matches SmartPay redesign prototype.
class SmartPayNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;
  final VoidCallback onPayTap;

  const SmartPayNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.onPayTap,
  });

  static const _leftItems = [
    _NavItem(icon: Icons.home_outlined, activeIcon: Icons.home, label: 'Home', index: 0),
    _NavItem(icon: Icons.account_balance_wallet_outlined, activeIcon: Icons.account_balance_wallet, label: 'Wallet', index: 1),
  ];

  static const _rightItems = [
    _NavItem(icon: Icons.monitor_heart_outlined, activeIcon: Icons.monitor_heart, label: 'Monitor', index: 2),
    _NavItem(
      icon: Icons.account_circle_outlined,
      activeIcon: Icons.account_circle,
      label: 'Profile',
      index: 3,
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final brand = context.brandAccent;
    final activeColor = brand.main;
    final inactiveColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Container(
      margin: EdgeInsets.fromLTRB(16, 0, 16, bottomInset > 0 ? bottomInset : 20),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            decoration: BoxDecoration(
              color: isDark
                  ? AppColors.surfaceDark.withValues(alpha: 0.88)
                  : Colors.white.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.08)
                    : Colors.black.withValues(alpha: 0.06),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                for (final item in _leftItems)
                  Expanded(child: _NavSlot(item: item, active: currentIndex == item.index, activeColor: activeColor, inactiveColor: inactiveColor, onTap: () => onTap(item.index))),
                _CenterPayFab(onTap: onPayTap, brand: brand),
                for (final item in _rightItems)
                  Expanded(child: _NavSlot(item: item, active: currentIndex == item.index, activeColor: activeColor, inactiveColor: inactiveColor, onTap: () => onTap(item.index))),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CenterPayFab extends StatelessWidget {
  const _CenterPayFab({required this.onTap, required this.brand});

  final VoidCallback onTap;
  final AccentPalette brand;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 64,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: Container(
            width: 52,
            height: 52,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: brand.gradient,
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: brand.main.withValues(alpha: 0.4),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: const Icon(Icons.bolt, color: Colors.white, size: 26),
          ),
        ),
      ),
    );
  }
}

class _NavSlot extends StatelessWidget {
  const _NavSlot({
    required this.item,
    required this.active,
    required this.activeColor,
    required this.inactiveColor,
    required this.onTap,
  });

  final _NavItem item;
  final bool active;
  final Color activeColor;
  final Color inactiveColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            width: 40,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active ? activeColor.withValues(alpha: 0.12) : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              active ? item.activeIcon : item.icon,
              size: 20,
              color: active ? activeColor : inactiveColor,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            item.label,
            style: AppTypography.jakarta(
              fontSize: 10,
              fontWeight: active ? FontWeight.w600 : FontWeight.w500,
              color: active ? activeColor : inactiveColor,
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final int index;
  const _NavItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.index,
  });
}
