import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../widgets/fintech_components.dart';

class RewardsTab extends StatefulWidget {
  const RewardsTab({super.key});

  @override
  State<RewardsTab> createState() => _RewardsTabState();
}

class _RewardsTabState extends State<RewardsTab> {
  Map<String, dynamic> _summary = {};
  List<Map<String, dynamic>> _achievements = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final summary = await ApiService.getRewardsSummary();
    final achievements = await ApiService.getRewardsAchievements();
    if (mounted) {
      setState(() {
        _summary = summary;
        _achievements = achievements;
        _loading = false;
      });
    }
  }

  Future<void> _redeem() async {
    final points = (_summary['points'] as num?)?.toInt() ?? 0;
    if (points < 100) {
      _snack('Minimum redemption is 100 points');
      return;
    }
    final result = await ApiService.redeemRewardsPoints(points);
    if (!mounted) return;
    if (result['success'] == true || result['type'] != null) {
      _snack('Redeemed ${NumberFormat('#,##0').format(points)} points!');
      _load();
    } else {
      _snack(result['error']?.toString() ?? 'Redemption failed');
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final points = (_summary['points'] as num?)?.toInt() ?? 0;
    final value = (_summary['points_value_mwk'] as num?)?.toDouble() ?? 0;
    final code = _summary['referral_code']?.toString() ?? '';

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        title: Text('Rewards', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700)),
        backgroundColor: AppTheme.backgroundLight,
        elevation: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
          : RefreshIndicator(
              onRefresh: _load,
              color: AppTheme.primary,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppTheme.primaryDark, AppTheme.primary, Color(0xFF4CAF50)],
                      ),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Your Points', style: GoogleFonts.plusJakartaSans(color: Colors.white70, fontSize: 13)),
                        const SizedBox(height: 8),
                        Text(
                          NumberFormat('#,##0').format(points),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 40,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                        Text(
                          'Worth MWK ${NumberFormat('#,##0').format(value)}',
                          style: GoogleFonts.plusJakartaSans(color: Colors.white.withAlpha(200), fontSize: 14),
                        ),
                        const SizedBox(height: 16),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: points >= 100 ? _redeem : null,
                            style: FilledButton.styleFrom(
                              backgroundColor: Colors.white,
                              foregroundColor: AppTheme.primary,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text('Redeem to Wallet'),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  if (code.isNotEmpty) ...[
                    _card(
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Referral Code', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600)),
                                Text(code, style: GoogleFonts.plusJakartaSans(fontSize: 18, fontWeight: FontWeight.w800, color: AppTheme.primary)),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: code));
                              Share.share('Join SmartPay with my code: $code');
                            },
                            icon: const Icon(Icons.share_rounded, color: AppTheme.primary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                  Text('Achievements', style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  if (_achievements.isEmpty)
                    _card(child: Text('Complete payments to unlock achievements', style: GoogleFonts.plusJakartaSans(color: AppTheme.textMuted)))
                  else
                    ..._achievements.map((a) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _card(
                            child: Row(
                              children: [
                                Text(a['icon']?.toString() ?? '🏆', style: const TextStyle(fontSize: 28)),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(a['name']?.toString() ?? '', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600)),
                                      Text(a['description']?.toString() ?? '', style: GoogleFonts.plusJakartaSans(fontSize: 12, color: AppTheme.textMuted)),
                                    ],
                                  ),
                                ),
                                if (a['earned'] == true) const Icon(Icons.check_circle, color: AppTheme.success),
                              ],
                            ),
                          ),
                        )),
                ],
              ),
            ),
    );
  }

  Widget _card({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withAlpha(13), blurRadius: 10, offset: const Offset(0, 2))],
      ),
      child: child,
    );
  }
}
