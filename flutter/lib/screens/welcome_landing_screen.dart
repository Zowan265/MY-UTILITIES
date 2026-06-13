import 'package:flutter/material.dart';
import '../utils/theme.dart';
import '../widgets/eco_design_system.dart';
import 'login_screen.dart';

/// EcoCare-style welcome / landing before sign-in.
class WelcomeLandingScreen extends StatelessWidget {
  const WelcomeLandingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;

    final stats = [
      (Icons.people_outline_rounded, '50K+', 'Active members', '+12%'),
      (Icons.receipt_long_rounded, '2M+', 'Bills paid', '+8%'),
      (Icons.bolt_rounded, '4', 'Utility types', 'ESCOM · Water · TV'),
      (Icons.verified_rounded, '99.9%', 'Uptime', 'Always on'),
      (Icons.timer_outlined, '<30s', 'Avg. delivery', 'Instant tokens'),
      (Icons.business_rounded, '500+', 'Businesses', 'Corporate billing'),
    ];

    return Scaffold(
      backgroundColor: EcoColors.canvas(isDark),
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        gradient: EcoColors.brandGradient,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: AppShadows.hero,
                      ),
                      child: const Icon(Icons.bolt_rounded, color: Colors.white, size: 22),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'SmartPay Utilities',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: fg),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const EcoBadge(label: "Malawi's #1 utility platform", brand: true),
                    const SizedBox(height: 14),
                    RichText(
                      text: TextSpan(
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.8,
                          height: 1.1,
                          color: fg,
                        ),
                        children: const [
                          TextSpan(text: 'Pay Your '),
                          TextSpan(
                            text: 'Utility Bills',
                            style: TextStyle(color: AppColors.primary),
                          ),
                          TextSpan(text: ' in Seconds'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Buy electricity tokens, pay water bills, renew TV subscriptions — all from one app.',
                      style: TextStyle(
                        fontSize: 15,
                        height: 1.5,
                        color: isDark ? AppColors.textSecondaryDark : EcoColors.muted,
                      ),
                    ),
                    const SizedBox(height: 24),
                    EcoPrimaryButton(
                      label: 'Get Started',
                      icon: Icons.arrow_forward_rounded,
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(builder: (_) => const LoginScreen(startInRegisterMode: true)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const LoginScreen()),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          side: BorderSide(color: isDark ? AppColors.borderDark : EcoColors.border),
                        ),
                        child: const Text('Sign In', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 36, 20, 12),
                child: Text(
                  'Real Platform Impact',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: fg),
                ),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 1.55,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) {
                    final s = stats[i];
                    return EcoStatCard(
                      icon: s.$1,
                      value: s.$2,
                      label: s.$3,
                      trend: s.$4,
                      isDark: isDark,
                    );
                  },
                  childCount: stats.length,
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Container(
                margin: const EdgeInsets.fromLTRB(20, 32, 20, 32),
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  gradient: EcoColors.brandGradient,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: AppShadows.hero,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Join Our Utility Newsletter',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: 18,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Get updates on new services and bill reminders.',
                      style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 13),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            decoration: InputDecoration(
                              hintText: 'Enter your email',
                              hintStyle: TextStyle(color: Colors.white.withValues(alpha: 0.5)),
                              filled: true,
                              fillColor: Colors.white.withValues(alpha: 0.12),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: Colors.white.withValues(alpha: 0.2)),
                              ),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            ),
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Material(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                          child: InkWell(
                            onTap: () {},
                            borderRadius: BorderRadius.circular(12),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                              child: Text(
                                'Subscribe',
                                style: TextStyle(
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
