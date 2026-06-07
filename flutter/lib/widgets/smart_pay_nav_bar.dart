import 'package:flutter/material.dart';
import '../utils/theme.dart';

class SmartPayNavBar extends StatelessWidget {
  final int currentIndex;
  final ValueChanged<int> onTap;

  const SmartPayNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
  });

  static const _items = [
    _NavItem(icon: Icons.home_outlined, label: 'Home'),
    _NavItem(icon: Icons.grid_view_outlined, label: 'Services', hasDot: true),
    _NavItem(icon: Icons.receipt_long_outlined, label: 'History'),
    _NavItem(icon: Icons.smart_toy_outlined, label: 'Smart'),
    _NavItem(icon: Icons.account_circle_outlined, label: 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    final activeColor = isDark ? AppColors.primaryLight : AppColors.primary;
    final surface = isDark ? AppColors.surfaceDark : Colors.white;
    final pillBg = activeColor.withValues(alpha: isDark ? 0.18 : 0.12);
    final inactiveColor =
        isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight;

    return Container(
      margin: EdgeInsets.fromLTRB(16, 0, 16, bottomInset > 0 ? bottomInset : 24),
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.08)
              : Colors.black.withValues(alpha: 0.08),
          width: 0.5,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: List.generate(_items.length, (i) {
          final item = _items[i];
          final active = i == currentIndex;
          return Expanded(
            child: GestureDetector(
              onTap: () => onTap(i),
              behavior: HitTestBehavior.opaque,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOut,
                        width: 36,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: active ? pillBg : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          item.icon,
                          size: 20,
                          color: active ? activeColor : inactiveColor,
                        ),
                      ),
                      if (item.hasDot && !active)
                        Positioned(
                          top: 2,
                          right: 6,
                          child: Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(
                              color: AppColors.success,
                              shape: BoxShape.circle,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    item.label,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w500,
                      color: active ? activeColor : inactiveColor,
                    ),
                  ),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }
}

class _NavItem {
  const _NavItem({
    required this.icon,
    required this.label,
    this.hasDot = false,
  });

  final IconData icon;
  final String label;
  final bool hasDot;
}
