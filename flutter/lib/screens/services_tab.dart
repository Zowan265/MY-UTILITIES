import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../models/models.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import 'buy_token_screen.dart';
import 'qr_code_tab.dart';
import 'insights_tab.dart';
import 'subscriptions_tab.dart';
import 'monitoring_tab.dart';
import 'organization_tab.dart';
import 'landlord_tab.dart';
import 'saved_accounts_screen.dart';
import '../widgets/smart_pay_nav_bar.dart';
import '../widgets/smart_pay_ui.dart';

class ServicesTab extends StatefulWidget {
  const ServicesTab({super.key});

  @override
  State<ServicesTab> createState() => _ServicesTabState();
}

class _ServicesTabState extends State<ServicesTab> {
  List<Provider> _providers = [];
  bool _loading = true;
  int _segment = 0; // 0 = Pay, 1 = Tools

  @override
  void initState() {
    super.initState();
    _loadProviders();
  }

  Future<void> _loadProviders() async {
    setState(() => _loading = true);
    final providers = await ApiService.getProviders();
    if (mounted) {
      setState(() {
        _providers = providers;
        _loading = false;
      });
    }
  }

  void _navigateToProvider(Provider provider) {
    AppNavigation.push(context, BuyTokenScreen(provider: provider));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final electricity = _providers.where((p) => p.type == 'electricity').toList();
    final water = _providers.where((p) => p.type == 'water').toList();
    final tv = _providers.where((p) => p.type == 'tv').toList();
    final tax = _providers.where((p) => p.type == 'tax').toList();
    final bottomPad = SmartPayNavBar.totalHeight(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _loadProviders,
          color: AppColors.primary,
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: EdgeInsets.only(bottom: bottomPad),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                      child: Text(
                        'Services',
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -1,
                          color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                      child: Text(
                        'Pay utilities & manage your accounts',
                        style: TextStyle(
                          fontSize: 14,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 100,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        children: [
                          if (electricity.isNotEmpty)
                            _roomChip(
                              'Electricity',
                              Icons.bolt_rounded,
                              AppColors.electricity,
                              isDark,
                              () => _navigateToProvider(electricity.first),
                            ),
                          if (water.isNotEmpty)
                            _roomChip(
                              'Water',
                              Icons.water_drop_rounded,
                              AppColors.water,
                              isDark,
                              () => _navigateToProvider(water.first),
                            ),
                          if (tv.isNotEmpty)
                            _roomChip(
                              'TV',
                              Icons.tv_rounded,
                              AppColors.tv,
                              isDark,
                              () => _navigateToProvider(tv.first),
                            ),
                          if (tax.isNotEmpty)
                            _roomChip(
                              'Tax',
                              Icons.receipt_long_rounded,
                              AppColors.tax,
                              isDark,
                              () => _navigateToProvider(tax.first),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          _segmentBtn('Pay bills', 0, isDark),
                          const SizedBox(width: 8),
                          _segmentBtn('Tools', 1, isDark),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _segment == 0
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _providerSection('Electricity', Icons.bolt_rounded, AppColors.electricity, electricity, isDark),
                                const SizedBox(height: 24),
                                _providerSection('Water', Icons.water_drop_rounded, AppColors.water, water, isDark),
                                const SizedBox(height: 24),
                                _providerSection('TV & Internet', Icons.tv_rounded, AppColors.tv, tv, isDark),
                                if (tax.isNotEmpty) ...[
                                  const SizedBox(height: 24),
                                  _providerSection('Tax', Icons.receipt_long_rounded, AppColors.tax, tax, isDark),
                                ],
                              ],
                            )
                          : _toolsGrid(isDark),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _roomChip(String label, IconData icon, Color color, bool isDark, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(right: 12),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: Ink(
            width: 140,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [color.withValues(alpha: 0.9), color.withValues(alpha: 0.6)],
              ),
              borderRadius: BorderRadius.circular(AppRadius.lg),
              boxShadow: [
                BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4)),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: Colors.white, size: 28),
                const Spacer(),
                Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
                Text(
                  'Online',
                  style: TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 11),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _segmentBtn(String label, int index, bool isDark) {
    final active = _segment == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _segment = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 12),
          decoration: BoxDecoration(
            color: active ? AppColors.primary : AppColors.inset(isDark),
            borderRadius: BorderRadius.circular(12),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: active ? Colors.white : (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
            ),
          ),
        ),
      ),
    );
  }

  Widget _providerSection(String title, IconData icon, Color color, List<Provider> providers, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ReferoSectionTitle(title: title, isDark: isDark),
        if (providers.isEmpty)
          Text(
            'No providers available',
            style: TextStyle(color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight),
          )
        else
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: 0.95,
            ),
            itemCount: providers.length,
            itemBuilder: (context, i) => ProviderGridTile(
              name: providers[i].name,
              icon: icon,
              accent: color,
              isDark: isDark,
              onTap: () => _navigateToProvider(providers[i]),
            ),
          ),
      ],
    );
  }

  Widget _toolsGrid(bool isDark) {
    const tools = [
      ('Saved accounts', Icons.bookmark_outline_rounded, AppColors.primary, 'saved'),
      ('QR payments', Icons.qr_code_rounded, Colors.teal, 'qr'),
      ('Insights', Icons.insights_rounded, Colors.purple, 'insights'),
      ('TV subscriptions', Icons.tv_rounded, Colors.blue, 'subscriptions'),
      ('Monitoring', Icons.monitor_heart_outlined, Colors.red, 'monitoring'),
      ('Corporate', Icons.business_rounded, Colors.indigo, 'organization'),
      ('Landlord', Icons.home_work_rounded, Colors.deepPurple, 'landlord'),
    ];

    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 12,
        mainAxisSpacing: 12,
        childAspectRatio: 1.1,
      ),
      itemCount: tools.length,
      itemBuilder: (context, i) {
        final t = tools[i];
        return ProviderGridTile(
          name: t.$1,
          icon: t.$2,
          accent: t.$3,
          isDark: isDark,
          showPayBadge: false,
          onTap: () => _navigateToScreen(t.$4),
        );
      },
    );
  }

  void _navigateToScreen(String screen) {
    final Widget? page = switch (screen) {
      'qr' => const QRCodeTab(),
      'insights' => const InsightsTab(),
      'subscriptions' => const SubscriptionsTab(),
      'monitoring' => const MonitoringTab(),
      'organization' => const OrganizationTab(),
      'landlord' => const LandlordTab(),
      'saved' => const SavedAccountsScreen(),
      _ => null,
    };
    if (page != null) AppNavigation.push(context, page);
  }
}
