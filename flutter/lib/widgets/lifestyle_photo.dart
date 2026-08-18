import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../constants/marketing_images.dart';
import '../theme/app_theme.dart';

/// Network lifestyle photo with the teal brand fallback if loading fails.
class LifestylePhoto extends StatelessWidget {
  final String url;
  final BoxFit fit;
  final Alignment alignment;

  const LifestylePhoto(
    this.url, {
    super.key,
    this.fit = BoxFit.cover,
    this.alignment = Alignment.center,
  });

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      fit: fit,
      alignment: alignment,
      width: double.infinity,
      height: double.infinity,
      errorBuilder: (_, __, ___) => const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF0F2E2B), Color(0xFF226D64), Color(0xFF99E1D9)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
      ),
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: [Color(0xFF0F2E2B), Color(0xFF226D64)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        );
      },
    );
  }
}

class PhotoScrim extends StatelessWidget {
  final List<Color> colors;
  const PhotoScrim({
    super.key,
    this.colors = const [
      Color(0xE60F2E2B),
      Color(0x8C0F2E2B),
      Color(0x330F2E2B),
    ],
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: colors,
        ),
      ),
    );
  }
}

/// Full-bleed photo intro used on login, register, PIN, and onboarding.
class AuthPhotoBanner extends StatelessWidget {
  final String imageUrl;
  final String kicker;
  final String headline;
  final String? caption;
  final double height;

  const AuthPhotoBanner({
    super.key,
    required this.imageUrl,
    required this.kicker,
    required this.headline,
    this.caption,
    this.height = 260,
  });

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top;
    return SizedBox(
      height: height + top,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          LifestylePhoto(imageUrl),
          const PhotoScrim(),
          Padding(
            padding: EdgeInsets.fromLTRB(24, top + 20, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF99E1D9).withAlpha(50),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    kicker.toUpperCase(),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: const Color(0xFF99E1D9),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  headline,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    height: 1.15,
                  ),
                ),
                if (caption != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    caption!,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      color: Colors.white.withAlpha(217),
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Dashboard CTA matching the web "Need units? Pay a bill now." photo banner.
class HouseholdPayHero extends StatelessWidget {
  final VoidCallback onPayNow;

  const HouseholdPayHero({super.key, required this.onPayNow});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: GestureDetector(
        onTap: onPayNow,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
            height: 148,
            width: double.infinity,
            child: Stack(
              fit: StackFit.expand,
              children: [
                const LifestylePhoto(MarketingImages.heroHome),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0xE60F2E2B), Color(0x8C226D64)],
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(18),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '30-SECOND PAY',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.1,
                                color: const Color(0xFF99E1D9),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Need units? Pay a bill now.',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Electricity, water, or TV — tokens land on your phone.',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                color: Colors.white.withAlpha(210),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(
                          color: const Color(0xFF99E1D9),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          'Pay now',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0F2E2B),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class PhotoServiceCard extends StatelessWidget {
  final String label;
  final String photoUrl;
  final IconData icon;
  final Color accent;
  final VoidCallback onTap;

  const PhotoServiceCard({
    super.key,
    required this.label,
    required this.photoUrl,
    required this.icon,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: AspectRatio(
          aspectRatio: 1.15,
          child: Stack(
            fit: StackFit.expand,
            children: [
              LifestylePhoto(photoUrl),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: const Color(0xFF0F2E2B).withAlpha(140),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: accent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(icon, color: Colors.white, size: 18),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      label,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HouseholdGradient {
  static const LinearGradient card = LinearGradient(
    colors: [Color(0xFF0F2E2B), Color(0xFF226D64), Color(0xFF389F93)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static List<BoxShadow> get glow => [
        BoxShadow(
          color: AppTheme.primaryContainer.withAlpha(90),
          blurRadius: 20,
          offset: const Offset(0, 8),
        ),
      ];
}
