import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../constants/marketing_images.dart';
import '../../theme/app_theme.dart';
import '../lifestyle_photo.dart';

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
        'Electricity',
        MarketingImages.heroPower,
        Icons.bolt_rounded,
        const Color(0xFFF59E0B),
        onElectricityTap,
      ),
      _ServiceItem(
        'Water',
        MarketingImages.water,
        Icons.water_drop_rounded,
        const Color(0xFF06B6D4),
        onWaterTap,
      ),
      _ServiceItem(
        'TV packages',
        MarketingImages.tv,
        Icons.tv_rounded,
        const Color(0xFF3B82F6),
        onTvTap,
      ),
      _ServiceItem(
        'Tax & more',
        MarketingImages.kitchen,
        Icons.receipt_long_rounded,
        AppTheme.primary,
        onMraTaxTap ?? onMoreTap ?? () {},
      ),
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
                'What should we keep running?',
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
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 1.15,
            children: [
              for (final item in services)
                PhotoServiceCard(
                  label: item.label,
                  photoUrl: item.photo,
                  icon: item.icon,
                  accent: item.accent,
                  onTap: item.onTap,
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
  final String photo;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;

  const _ServiceItem(this.label, this.photo, this.icon, this.accent, this.onTap);
}
