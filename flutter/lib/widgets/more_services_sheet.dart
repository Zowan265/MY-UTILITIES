import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';
import '../utils/app_navigation.dart';
import '../screens/rewards_tab.dart';
import '../screens/split_bills_tab.dart';
import '../screens/scheduling_tab.dart';
import '../screens/insights_tab.dart';
import '../screens/subscriptions_tab.dart';
import '../screens/organization_tab.dart';
import '../screens/qr_code_tab.dart';
import '../screens/saved_accounts_screen.dart';
import '../screens/smart_assistant_tab.dart';

Future<void> showMoreServicesSheet(BuildContext context) {
  return showModalBottomSheet(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (ctx) => const _MoreServicesSheet(),
  );
}

class _MoreServicesSheet extends StatelessWidget {
  const _MoreServicesSheet();

  @override
  Widget build(BuildContext context) {
    final items = [
      _Item('Rewards & Points', Icons.stars_rounded, const Color(0xFFF59E0B), () => AppNavigation.push(context, const RewardsTab())),
      _Item('Split Bills', Icons.groups_rounded, const Color(0xFF8B5CF6), () => AppNavigation.push(context, const SplitBillsTab())),
      _Item('Schedules', Icons.event_repeat_rounded, const Color(0xFF3B82F6), () => AppNavigation.push(context, const SchedulingTab())),
      _Item('Auto-Pay & Smart', Icons.auto_mode_rounded, AppTheme.primary, () => AppNavigation.push(context, const SmartAssistantTab())),
      _Item('Insights', Icons.insights_rounded, const Color(0xFF6366F1), () => AppNavigation.push(context, const InsightsTab())),
      _Item('Subscriptions', Icons.live_tv_rounded, const Color(0xFF8B5CF6), () => AppNavigation.push(context, const SubscriptionsTab())),
      _Item('Family & teams', Icons.groups_rounded, const Color(0xFF64748B), () => AppNavigation.push(context, const OrganizationTab())),
      _Item('QR Payments', Icons.qr_code_rounded, const Color(0xFF10B981), () => AppNavigation.push(context, const QRCodeTab())),
      _Item('Saved Accounts', Icons.bookmark_rounded, const Color(0xFF1565C0), () => AppNavigation.push(context, const SavedAccountsScreen())),
    ];

    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          Text('More Services', style: GoogleFonts.plusJakartaSans(fontSize: 18, fontWeight: FontWeight.w700)),
          const SizedBox(height: 16),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 12,
            crossAxisSpacing: 12,
            childAspectRatio: 0.95,
            children: items.map((item) {
              return GestureDetector(
                onTap: () {
                  Navigator.pop(context);
                  item.onTap();
                },
                child: Container(
                  decoration: BoxDecoration(
                    color: item.color.withAlpha(20),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(item.icon, color: item.color, size: 26),
                      const SizedBox(height: 6),
                      Text(
                        item.label,
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(fontSize: 10, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ),
    );
  }
}

class _Item {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  const _Item(this.label, this.icon, this.color, this.onTap);
}
