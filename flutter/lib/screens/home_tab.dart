import 'package:flutter/material.dart';
import 'package:provider/provider.dart' as app_provider;
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../models/models.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import '../utils/balance_estimate.dart';
import 'monitoring_tab.dart';
import '../utils/admin_navigation.dart';
import '../widgets/eco_design_system.dart';
import '../widgets/utility_design_system.dart';
import '../widgets/smart_pay_nav_bar.dart';
import '../widgets/smart_pay_ui.dart';
import 'buy_token_screen.dart';
import 'emergency_credit_screen.dart';

class HomeTab extends StatefulWidget {
  final Function(int)? onNavigateToTab;

  const HomeTab({super.key, this.onNavigateToTab});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  Map<String, dynamic> _stats = {};
  List<Transaction> _recentTransactions = [];
  List<Transaction> _pendingTransactions = [];
  List<Provider> _providers = [];
  Map<String, dynamic>? _meterDashboard;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);

    final results = await Future.wait([
      ApiService.getStats(),
      ApiService.getTransactions(),
      ApiService.getProviders(),
      ApiService.getMonitoringDashboard(),
    ]);

    if (mounted) {
      setState(() {
        _stats = results[0] as Map<String, dynamic>;
        final allTxns = results[1] as List<Transaction>;
        _recentTransactions = allTxns.take(6).toList();
        _pendingTransactions = allTxns.where((t) => t.status == 'pending').toList();
        _providers = results[2] as List<Provider>;
        _meterDashboard = results[3] as Map<String, dynamic>;
        _loading = false;
      });
    }
  }

  void _navigateToBuyToken(String type) {
    final provider = _providers.firstWhere(
      (p) => p.type == type,
      orElse: () => Provider(code: '${type.toUpperCase()}_PREPAID', name: type, type: type),
    );
    AppNavigation.push(context, BuyTokenScreen(provider: provider));
  }

  void _navigateToProviderCode(String code) {
    final provider = _providers.firstWhere(
      (p) => p.code == code,
      orElse: () => Provider(
        code: code,
        name: code == 'MRA' ? 'Malawi Revenue Authority' : code,
        type: code == 'MRA' ? 'tax' : 'electricity',
        accountLabel: code == 'MRA' ? 'TPIN' : null,
      ),
    );
    AppNavigation.push(context, BuyTokenScreen(provider: provider));
  }

  List<({String title, String amount, String due})> get _upcomingItems {
    if (_pendingTransactions.isNotEmpty) {
      return _pendingTransactions
          .map(
            (t) => (
              title: t.providerCode.replaceAll('_', ' '),
              amount: 'MWK ${t.amount.toStringAsFixed(0)}',
              due: 'Pending payment',
            ),
          )
          .toList();
    }
    // Demo upcoming bills so the section is always visible (MyAirtel-style)
    return const [
      (title: 'ESCOM Prepaid', amount: 'MWK 5,000', due: 'Est. in 3 days'),
      (title: 'LWB Water', amount: 'MWK 2,500', due: 'Est. in 7 days'),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final user = app_provider.Provider.of<AuthProvider>(context).user ??
        ApiService.currentUser;
    final bottomPad = SmartPayNavBar.totalHeight(context);
    final firstName = (user?.fullName ?? 'User').split(' ').first;
    final monthSpend = (_stats['this_month'] ?? _stats['total_amount'] ?? 0) as num;
    final lastMonth = (_stats['last_month'] ?? 0) as num;
    final changePct = lastMonth > 0 ? ((monthSpend - lastMonth) / lastMonth * 100) : 0;

    return Scaffold(
      backgroundColor: EcoColors.canvas(isDark),
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _loadData,
          color: AppColors.primary,
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : ListView(
                  padding: EdgeInsets.only(bottom: bottomPad),
                  children: [
                    EcoPageHeader(
                      title: '${_greeting()}, $firstName',
                      subtitle: 'Track spending, pay bills, and manage all your utility accounts.',
                      badges: [
                        'Your dashboard',
                        if (ApiService.offlineMode) 'Demo mode' else 'All services active',
                      ],
                      trailing: IconButton(
                        onPressed: _showNotifications,
                        icon: const Icon(Icons.notifications_none_rounded),
                      ),
                    ),
                    const SizedBox(height: 8),
                    EcoHeroPanel(
                      label: 'Monthly spending',
                      amount: 'MWK ${monthSpend.toStringAsFixed(0)}',
                      subtitle: changePct >= 0
                          ? '↑ ${changePct.abs().toStringAsFixed(0)}% vs last month'
                          : '↓ ${changePct.abs().toStringAsFixed(0)}% vs last month',
                      actions: [
                        EcoHeroButton(
                          label: 'Pay now',
                          icon: Icons.bolt_rounded,
                          onTap: () => _navigateToBuyToken('electricity'),
                        ),
                        EcoHeroButton(
                          label: 'View bills',
                          onTap: () => widget.onNavigateToTab?.call(2),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: Row(
                        children: [
                          Expanded(
                            child: EcoStatCard(
                              icon: Icons.payments_outlined,
                              value: '${_stats['completed'] ?? _stats['total_transactions'] ?? 0}',
                              label: 'Payments made',
                              isDark: isDark,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: EcoStatCard(
                              icon: Icons.speed_rounded,
                              value: '${_stats['saved_meters'] ?? _providers.length}',
                              label: 'Saved meters',
                              isDark: isDark,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),
                    _buildMeterBalancesPanel(isDark),
                    const SizedBox(height: 24),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: UtilitySectionHeader(title: 'Quick pay', isDark: isDark),
                    ),
                    QuickActionScroller(
                      actions: [
                        QuickActionItem(
                          label: 'Electricity',
                          icon: Icons.bolt_rounded,
                          color: AppColors.electricity,
                          onTap: () => _navigateToBuyToken('electricity'),
                        ),
                        QuickActionItem(
                          label: 'Water',
                          icon: Icons.water_drop_rounded,
                          color: AppColors.water,
                          onTap: () => _navigateToBuyToken('water'),
                        ),
                        QuickActionItem(
                          label: 'TV',
                          icon: Icons.tv_rounded,
                          color: AppColors.tv,
                          onTap: () => _navigateToBuyToken('tv'),
                        ),
                        QuickActionItem(
                          label: 'MRA Tax',
                          icon: Icons.receipt_long_rounded,
                          color: AppColors.tax,
                          onTap: () => _navigateToProviderCode('MRA'),
                        ),
                        QuickActionItem(
                          label: 'Emergency',
                          icon: Icons.emergency_rounded,
                          color: AppColors.warning,
                          onTap: () => openEmergencyCreditScreen(context),
                        ),
                        QuickActionItem(
                          label: 'All services',
                          icon: Icons.apps_rounded,
                          color: AppColors.primary,
                          onTap: () => widget.onNavigateToTab?.call(1),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    UpcomingBillsPanel(
                      items: _upcomingItems,
                      isDark: isDark,
                      onPayAll: () => _navigateToBuyToken('electricity'),
                      onViewAll: () => widget.onNavigateToTab?.call(2),
                    ),
                    if (user?.isAdmin == true) ...[
                      const SizedBox(height: 16),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: _adminTile(isDark),
                      ),
                    ],
                    const SizedBox(height: 28),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: UtilitySectionHeader(
                        title: 'My utilities',
                        isDark: isDark,
                        trailing: TextButton(
                          onPressed: () => widget.onNavigateToTab?.call(1),
                          child: const Text('Manage'),
                        ),
                      ),
                    ),
                    EcoListCard(
                      isDark: isDark,
                      children: [
                        _utilityRow(
                          isDark: isDark,
                          title: 'Electricity',
                          subtitle: 'ESCOM · Prepaid & postpaid',
                          icon: Icons.bolt_rounded,
                          color: AppColors.electricity,
                          onTap: () => _navigateToBuyToken('electricity'),
                        ),
                        _utilityRow(
                          isDark: isDark,
                          title: 'Water',
                          subtitle: 'Pay bills & buy tokens',
                          icon: Icons.water_drop_rounded,
                          color: AppColors.water,
                          onTap: () => _navigateToBuyToken('water'),
                        ),
                        _utilityRow(
                          isDark: isDark,
                          title: 'TV & Internet',
                          subtitle: 'DStv · GOtv · StarTimes',
                          icon: Icons.tv_rounded,
                          color: AppColors.tv,
                          onTap: () => _navigateToBuyToken('tv'),
                        ),
                        _utilityRow(
                          isDark: isDark,
                          title: 'MRA Tax',
                          subtitle: 'Pay tax via TPIN',
                          icon: Icons.receipt_long_rounded,
                          color: AppColors.tax,
                          onTap: () => _navigateToProviderCode('MRA'),
                          showDivider: false,
                        ),
                      ],
                    ),
                    const SizedBox(height: 28),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: UtilitySectionHeader(
                        title: 'Activity',
                        isDark: isDark,
                        trailing: TextButton(
                          onPressed: () => widget.onNavigateToTab?.call(2),
                          child: const Text('See all'),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _activityFeed(isDark),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  Widget _utilityRow({
    required bool isDark,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    bool showDivider = true,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14, color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight)),
                    Text(subtitle, style: TextStyle(fontSize: 12, color: isDark ? AppColors.textSecondaryDark : EcoColors.muted)),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: const Text('Active', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.success)),
              ),
              const SizedBox(width: 4),
              Icon(Icons.chevron_right_rounded, color: isDark ? AppColors.textTertiaryDark : EcoColors.muted, size: 20),
            ],
          ),
        ),
      ),
    );
  }

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  bool _isUtilityMeter(String? code) {
    final c = (code ?? '').toUpperCase();
    return c.contains('ESCOM') ||
        c.contains('LWB') ||
        c.contains('BWB') ||
        c.contains('NRWB') ||
        c.contains('WATER');
  }

  List<Map<String, dynamic>> get _utilityMeters {
    final meters = List<Map<String, dynamic>>.from(_meterDashboard?['meters'] ?? []);
    return meters.where((m) => _isUtilityMeter(m['provider_code']?.toString())).take(3).toList();
  }

  Widget _buildMeterBalancesPanel(bool isDark) {
    final meters = _utilityMeters;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          UtilitySectionHeader(
            title: 'Units remaining',
            isDark: isDark,
            trailing: TextButton(
              onPressed: () => AppNavigation.push(context, const MonitoringTab()),
              child: const Text('Monitor'),
            ),
          ),
          const SizedBox(height: 10),
          if (meters.isEmpty)
            EcoListCard(
              isDark: isDark,
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'No meters tracked yet',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Buy a token or open Monitoring to start live unit tracking.',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                        ),
                      ),
                      const SizedBox(height: 12),
                      TextButton(
                        onPressed: () => AppNavigation.push(context, const MonitoringTab()),
                        child: const Text('Open Monitoring'),
                      ),
                    ],
                  ),
                ),
              ],
            )
          else
            ...meters.map((meter) => _buildMeterBalanceTile(meter, isDark)),
        ],
      ),
    );
  }

  Widget _buildMeterBalanceTile(Map<String, dynamic> meter, bool isDark) {
    final providerCode = meter['provider_code']?.toString() ?? '';
    final isElectricity = providerCode.toLowerCase().contains('escom');
    final unit = unitLabelForProvider(providerCode);
    final balance = effectiveBalanceFromMeter(meter);
    final estimate = meter['balance_estimate'] as Map<String, dynamic>?;
    final needsRecharge = estimate?['needs_recharge'] == true;
    final daysLeft = estimate?['estimated_days_remaining'];
    final balanceSource = meter['balance_source']?.toString();

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: () => AppNavigation.push(context, const MonitoringTab()),
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: needsRecharge
                    ? AppColors.warning.withValues(alpha: 0.4)
                    : (isDark ? AppColors.borderDark : AppColors.borderLight),
              ),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (isElectricity ? AppColors.electricity : AppColors.water)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    isElectricity ? Icons.bolt_rounded : Icons.water_drop_rounded,
                    color: isElectricity ? AppColors.electricity : AppColors.water,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        providerCode,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                      ),
                      Text(
                        meter['meter_number']?.toString() ?? '',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                        ),
                      ),
                      if (balanceSource == 'estimated')
                        Text(
                          'Estimated from usage',
                          style: TextStyle(fontSize: 10, color: AppColors.info.withValues(alpha: 0.9)),
                        )
                      else if (balanceSource == 'paychangu_live')
                        const Text(
                          'Live via PayChangu',
                          style: TextStyle(fontSize: 10, color: AppColors.success),
                        ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${balance.toStringAsFixed(1)} $unit',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: needsRecharge ? AppColors.warning : AppColors.primary,
                      ),
                    ),
                    if (daysLeft != null)
                      Text(
                        '~$daysLeft days left',
                        style: TextStyle(
                          fontSize: 11,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                        ),
                      ),
                    if (needsRecharge)
                      const Text(
                        'Top up soon',
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.warning),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _adminTile(bool isDark) {
    return Material(
      color: AppColors.primary.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: () => openAdminDashboard(context),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.admin_panel_settings_rounded, color: AppColors.primary, size: 28),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Admin Dashboard',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                  ),
                ),
              ),
              const Icon(Icons.arrow_forward_ios_rounded, color: AppColors.primary, size: 16),
            ],
          ),
        ),
      ),
    );
  }

  Widget _activityFeed(bool isDark) {
    if (_recentTransactions.isEmpty) {
      return EmptyStateCard(
        icon: Icons.receipt_long_outlined,
        title: 'No payments yet',
        subtitle: 'Your bill history will show up here',
        isDark: isDark,
        action: ElevatedButton(
          onPressed: () => _navigateToBuyToken('electricity'),
          child: const Text('Pay a bill'),
        ),
      );
    }

    return Column(
      children: buildGroupedTransactionList(
        transactions: _recentTransactions,
        isDark: isDark,
      ),
    );
  }

  void _showNotifications() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _NotificationsSheet(
        onNotificationTap: (notification) {
          Navigator.pop(sheetContext);
          _showNotificationDetail(notification);
        },
      ),
    );
  }

  void _showNotificationDetail(Map<String, dynamic> notification) {
    final isRead = notification['is_read'] == true || notification['read'] == true;
    if (!isRead && notification['id'] != null) {
      ApiService.markNotificationRead(notification['id'] as String);
    }

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
        title: Text(notification['title'] as String? ?? 'Notification'),
        content: Text(notification['message'] as String? ?? ''),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext), child: const Text('Close')),
        ],
      ),
    );
  }
}

class _NotificationsSheet extends StatefulWidget {
  final void Function(Map<String, dynamic> notification) onNotificationTap;

  const _NotificationsSheet({required this.onNotificationTap});

  @override
  State<_NotificationsSheet> createState() => _NotificationsSheetState();
}

class _NotificationsSheetState extends State<_NotificationsSheet> {
  List<Map<String, dynamic>> _notifications = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadNotifications();
  }

  Future<void> _loadNotifications() async {
    final notifications = await ApiService.getNotifications();
    if (mounted) {
      setState(() {
        _notifications = notifications;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.raised(isDark),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.55,
        builder: (_, controller) => Column(
          children: [
            const SizedBox(height: 12),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.borderLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'Notifications',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
              ),
            ),
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _notifications.isEmpty
                      ? const Center(child: Text('No notifications'))
                      : ListView.builder(
                          controller: controller,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          itemCount: _notifications.length,
                          itemBuilder: (context, i) {
                            final n = _notifications[i];
                            return ListTile(
                              title: Text(n['title'] as String? ?? ''),
                              subtitle: Text(n['message'] as String? ?? ''),
                              onTap: () => widget.onNotificationTap(n),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
