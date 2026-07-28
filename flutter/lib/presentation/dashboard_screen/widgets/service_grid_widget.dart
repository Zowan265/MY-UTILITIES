import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../theme/app_theme.dart';

class ServiceGridWidget extends StatelessWidget {
  final VoidCallback onElectricityTap;
  final VoidCallback onWaterTap;
  final VoidCallback onTvTap;
  final VoidCallback? onMraTaxTap;
  final VoidCallback? onMoreTap;

  const ServiceGridWidget({
    required this.onElectricityTap,
    required this.onWaterTap,
    required this.onTvTap,
    this.onMraTaxTap,
    this.onMoreTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final services = [
      _ServiceItem(
        label: 'Electricity',
        icon: Icons.bolt_rounded,
        color: const Color(0xFFF59E0B),
        bgColor: const Color(0xFFFFFBEB),
        onTap: onElectricityTap,
      ),
      _ServiceItem(
        label: 'Water',
        icon: Icons.water_drop_rounded,
        color: const Color(0xFF3B82F6),
        bgColor: const Color(0xFFEFF6FF),
        onTap: onWaterTap,
      ),
      _ServiceItem(
        label: 'TV',
        icon: Icons.tv_rounded,
        color: const Color(0xFF8B5CF6),
        bgColor: const Color(0xFFF5F3FF),
        onTap: onTvTap,
      ),
      _ServiceItem(
        label: 'MRA Tax',
        icon: Icons.account_balance_rounded,
        color: const Color(0xFF6366F1),
        bgColor: const Color(0xFFEEF2FF),
        onTap: onMraTaxTap ?? () {},
      ),
      _ServiceItem(
        label: 'More',
        icon: Icons.apps_rounded,
        color: const Color(0xFF64748B),
        bgColor: const Color(0xFFF8FAFC),
        onTap: onMoreTap ?? () {},
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Quick Services',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1A1A1A),
              ),
            ),
            GestureDetector(
              onTap: onMoreTap,
              child: Text(
                'See all',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color: AppTheme.primary,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: services
              .map(
                (s) => Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      right: services.indexOf(s) < services.length - 1 ? 10 : 0,
                    ),
                    child: _ServiceCard(item: s),
                  ),
                ),
              )
              .toList(),
        ),
      ],
    );
  }
}

class _ServiceItem {
  final String label;
  final IconData icon;
  final Color color;
  final Color bgColor;
  final VoidCallback onTap;

  const _ServiceItem({
    required this.label,
    required this.icon,
    required this.color,
    required this.bgColor,
    required this.onTap,
  });
}

class _ServiceCard extends StatelessWidget {
  final _ServiceItem item;
  const _ServiceCard({required this.item});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: item.onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(13),
              blurRadius: 10,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: item.bgColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(item.icon, color: item.color, size: 18),
            ),
            const SizedBox(height: 6),
            Text(
              item.label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 10,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF424242),
              ),
              textAlign: TextAlign.center,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }
}
