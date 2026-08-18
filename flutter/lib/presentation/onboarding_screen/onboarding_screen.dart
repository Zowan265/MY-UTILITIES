import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../constants/marketing_images.dart';
import '../../widgets/lifestyle_photo.dart';

class OnboardingService {
  static const _key = 'onboarding_completed';

  static Future<bool> isCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_key) ?? false;
  }

  static Future<void> markCompleted() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, true);
  }

  static Future<void> reset() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}

class OnboardingScreen extends StatefulWidget {
  final VoidCallback onComplete;
  const OnboardingScreen({super.key, required this.onComplete});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  static const _pages = [
    _OnboardingPage(
      imageUrl: MarketingImages.heroHome,
      kicker: "Malawi's household bill app",
      title: 'Keep the lights on — in seconds.',
      subtitle:
          'Buy electricity, pay water, renew DStv from the couch. No queues. No paperwork. Just a home that stays on.',
    ),
    _OnboardingPage(
      imageUrl: MarketingImages.phonePay,
      kicker: 'How it works',
      title: 'Three taps. Home stays on.',
      subtitle:
          'Pick what you need, enter your meter, pay. Tokens typically land on your phone in about 30 seconds.',
    ),
    _OnboardingPage(
      imageUrl: MarketingImages.livingRoom,
      kicker: 'Made for real homes',
      title: 'Bills should feel easy — not like a chore.',
      subtitle:
          'We speak household, not boardroom. Saved meters, expiry nudges, and help on WhatsApp.',
    ),
    _OnboardingPage(
      imageUrl: MarketingImages.nightCity,
      kicker: 'Ready when you are',
      title: 'Pay at 6am or midnight.',
      subtitle:
          'Create a free account and pay your first bill in under a minute. Loved by 50,000+ households.',
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _nextPage() {
    if (_currentPage < _pages.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeInOut,
      );
    } else {
      _complete();
    }
  }

  Future<void> _complete() async {
    await OnboardingService.markCompleted();
    widget.onComplete();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).padding.bottom;
    return Scaffold(
      body: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            onPageChanged: (idx) => setState(() => _currentPage = idx),
            itemCount: _pages.length,
            itemBuilder: (context, index) {
              final p = _pages[index];
              return Stack(
                fit: StackFit.expand,
                children: [
                  LifestylePhoto(p.imageUrl),
                  const PhotoScrim(
                    colors: [
                      Color(0xF20F2E2B),
                      Color(0x990F2E2B),
                      Color(0x330F2E2B),
                    ],
                  ),
                ],
              );
            },
          ),
          SafeArea(
            child: Align(
              alignment: Alignment.topRight,
              child: TextButton(
                onPressed: _complete,
                child: Text(
                  'Skip',
                  style: GoogleFonts.plusJakartaSans(
                    color: Colors.white.withAlpha(200),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 24,
            right: 24,
            bottom: 28 + bottom,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF99E1D9).withAlpha(50),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    _pages[_currentPage].kicker.toUpperCase(),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: const Color(0xFF99E1D9),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: Column(
                    key: ValueKey(_currentPage),
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _pages[_currentPage].title,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 30,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                          height: 1.12,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        _pages[_currentPage].subtitle,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 15,
                          color: Colors.white.withAlpha(217),
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                Row(
                  children: List.generate(_pages.length, (i) {
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      margin: const EdgeInsets.only(right: 6),
                      width: i == _currentPage ? 24 : 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: i == _currentPage
                            ? const Color(0xFF99E1D9)
                            : Colors.white.withAlpha(77),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _nextPage,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF99E1D9),
                      foregroundColor: const Color(0xFF0F2E2B),
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      _currentPage == _pages.length - 1
                          ? 'Get started free'
                          : 'Next',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OnboardingPage {
  final String imageUrl;
  final String kicker;
  final String title;
  final String subtitle;

  const _OnboardingPage({
    required this.imageUrl,
    required this.kicker,
    required this.title,
    required this.subtitle,
  });
}
