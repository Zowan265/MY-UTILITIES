import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/app_theme.dart';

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
      _ServiceItem('Electricity', Icons.bolt_rounded, const Color(0xFFF59E0B), const Color(0xFFFFFBEB), onElectricityTap),
      _ServiceItem('Water', Icons.water_drop_rounded, const Color(0xFF3B82F6), const Color(0xFFEFF6FF), onWaterTap),
      _ServiceItem('TV', Icons.tv_rounded, const Color(0xFF8B5CF6), const Color(0xFFF5F3FF), onTvTap),
      _ServiceItem('MRA Tax', Icons.account_balance_rounded, const Color(0xFF6366F1), const Color(0xFFEEF2FF), onMraTaxTap ?? () {}),
      _ServiceItem('More', Icons.apps_rounded, const Color(0xFF64748B), const Color(0xFFF8FAFC), onMoreTap ?? () {}),
    ];

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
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
              if (onMoreTap != null)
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
            children: [
              for (var i = 0; i < services.length; i++)
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(right: i < services.length - 1 ? 10 : 0),
                    child: _ServiceCard(item: services[i]),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ServiceItem {
  final String label;
  final IconData icon;
  final Color color;
  final Color bgColor;
  final VoidCallback onTap;

  const _ServiceItem(this.label, this.icon, this.color, this.bgColor, this.onTap);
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
