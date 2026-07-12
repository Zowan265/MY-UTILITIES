import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../models/models.dart';
import '../utils/app_error.dart';
import '../utils/app_navigation.dart';
import '../constants/accent_palettes.dart';
import '../utils/theme.dart';
import '../widgets/error_states.dart';
import '../widgets/fintech_components.dart';
import 'buy_token_screen.dart';
import 'wallet_tab.dart';

class HomeTab extends StatefulWidget {
  final Function(int)? onNavigateToTab;

  const HomeTab({super.key, this.onNavigateToTab});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  Map<String, dynamic> _stats = {};
  List<Transaction> _recentTransactions = [];
  List<Provider> _providers = [];
  List<dynamic> _scheduledRules = [];
  double _monthlyBudget = 60000;
  bool _loading = true;
  AppError? _error;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        ApiService.getStats(),
        ApiService.getTransactions(),
        ApiService.getProviders(),
        ApiService.getAutoPayRules(),
        ApiService.getMonthlyBudget(),
      ]);

      if (mounted) {
        setState(() {
          _stats = results[0] as Map<String, dynamic>;
          _recentTransactions = (results[1] as List<Transaction>).take(5).toList();
          _providers = results[2] as List<Provider>;
          _scheduledRules = results[3] as List<dynamic>;
          _monthlyBudget = results[4] as double;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is ApiException ? e.error : AppError.fromException(e);
          _loading = false;
        });
      }
    }
  }


  double get _monthSpent =>
      (_stats['this_month'] as num?)?.toDouble() ??
      (_stats['current_month_total'] as num?)?.toDouble() ??
      (_stats['total_amount'] as num?)?.toDouble() ??
      0;

  int get _budgetPercent =>
      _monthlyBudget <= 0 ? 0 : (_monthSpent / _monthlyBudget * 100).round().clamp(0, 999);

  void _navigateToBuyToken(String type, {String? providerCode}) {
    Provider provider;
    if (providerCode != null) {
      provider = _providers.firstWhere(
        (p) => p.code == providerCode,
        orElse: () => Provider(
          code: providerCode,
          name: providerCode == 'MRA' ? 'Malawi Revenue Authority' : providerCode,
          type: type,
          accountLabel: providerCode == 'MRA' ? 'Duty Payment Reference (PRN)' : null,
        ),
      );
    } else {
      provider = _providers.firstWhere(
        (p) => p.type == type,
        orElse: () => Provider(code: '${type.toUpperCase()}_PREPAID', name: type, type: type),
      );
    }
    AppNavigation.push(context, BuyTokenScreen(provider: provider));
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user ?? ApiService.currentUser;
    final bottomPad = 96 + MediaQuery.of(context).padding.bottom;
    final brand = context.brandAccent;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        onRefresh: _loadData,
        color: brand.main,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ListView(
                    padding: EdgeInsets.fromLTRB(16, 60, 16, bottomPad),
                    children: [
                      SizedBox(
                        height: MediaQuery.of(context).size.height * 0.55,
                        child: AppErrorView(error: _error!, onRetry: _loadData),
                      ),
                    ],
                  )
                : ListView(
                    padding: EdgeInsets.fromLTRB(16, MediaQuery.of(context).padding.top + 8, 16, bottomPad),
                    children: [
                      _buildHeader(user?.fullName, brand),
                      const SizedBox(height: AppSpacing.lg),
                      _buildWelcomeCard(user?.fullName, brand),
                      const SizedBox(height: AppSpacing.xl),
                      _buildQuickPaySection(),
                      const SizedBox(height: AppSpacing.xl),
                      _buildBudgetStrip(brand),
                      if (_scheduledRules.isNotEmpty) ...[
                        const SizedBox(height: AppSpacing.xl),
                        _buildUpcomingSection(),
                      ],
                      const SizedBox(height: AppSpacing.xl),
                      _buildRecentActivity(),
                    ],
                  ),
      ),
    );
  }

  Widget _buildHeader(String? fullName, AccentPalette brand) {
    return Row(
      children: [
        Text(
          'SmartPay',
          style: AppTypography.jakarta(
            fontSize: 26,
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
            color: Theme.of(context).colorScheme.onSurface,
          ),
        ),
        const Spacer(),
        if (ApiService.offlineMode) _demoBadge(),
        IconButton(
          icon: Stack(
            clipBehavior: Clip.none,
            children: [
              const Icon(Icons.notifications_outlined),
              Positioned(
                top: 2,
                right: 2,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: AppColors.error,
                    shape: BoxShape.circle,
                    border: Border.all(color: Theme.of(context).scaffoldBackgroundColor, width: 1.5),
                  ),
                ),
              ),
            ],
          ),
          onPressed: _showNotifications,
        ),
      ],
    );
  }

  Widget _buildWelcomeCard(String? fullName, AccentPalette brand) {
    final totalSpent = (_stats['total_spent'] as num?)?.toDouble() ?? 0;
    final txCount = (_stats['total_tokens'] as num?)?.toInt() ?? 0;
    final savedCount = (_stats['saved_accounts'] as num?)?.toInt() ?? 0;

    return FintechHeroCard(
      greeting: 'Welcome back,',
      name: (fullName != null && fullName.isNotEmpty)
          ? fullName.trim().split(RegExp(r'\s+')).first
          : 'User',
      avatar: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.2),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.35)),
        ),
        child: Icon(Icons.person, color: Colors.white.withValues(alpha: 0.95), size: 28),
      ),
      stats: [
        FintechHeroStat(
          label: 'Total Spent',
          value: NumberFormat('#,##0').format(totalSpent),
          isMoney: true,
          icon: Icons.account_balance_wallet_outlined,
        ),
        FintechHeroStat(
          label: 'Transactions',
          value: '$txCount',
          icon: Icons.receipt_long_outlined,
        ),
        FintechHeroStat(
          label: 'Saved',
          value: '$savedCount',
          icon: Icons.bookmark_outline,
        ),
      ],
    );
  }

  Widget _buildQuickPaySection() {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Quick Pay',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            TextButton(
              onPressed: () => widget.onNavigateToTab?.call(1),
              child: const Text('All services'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(child: _quickPayTile('Electricity', Icons.bolt, AppColors.electricity, () => _navigateToBuyToken('electricity'))),
            const SizedBox(width: 8),
            Expanded(child: _quickPayTile('Water', Icons.water_drop, AppColors.water, () => _navigateToBuyToken('water'))),
            const SizedBox(width: 8),
            Expanded(child: _quickPayTile('TV', Icons.live_tv, AppColors.tv, () => _navigateToBuyToken('tv'))),
            const SizedBox(width: 8),
            Expanded(child: _quickPayTile('MRA Duty', Icons.account_balance, AppColors.tax, () => _navigateToBuyToken('tax', providerCode: 'MRA'))),
          ],
        ),
      ],
    );
  }

  Widget _quickPayTile(String label, IconData icon, Color color, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          AspectRatio(
            aspectRatio: 1,
            child: Container(
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Icon(icon, color: color, size: 26),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            textAlign: TextAlign.center,
            style: AppTypography.jakarta(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: Theme.of(context).textTheme.bodySmall?.color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBudgetStrip(AccentPalette brand) {
    final left = (_monthlyBudget - _monthSpent).clamp(0, _monthlyBudget);
    final pct = _budgetPercent.clamp(0, 100);
    const ringSize = 64.0;
    const stroke = 12.0;

    return FintechCard(
      onTap: () => widget.onNavigateToTab?.call(2),
      interactive: true,
      accentColor: brand.main,
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          SizedBox(
            width: ringSize,
            height: ringSize,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: ringSize,
                  height: ringSize,
                  child: CircularProgressIndicator(
                    value: pct / 100,
                    strokeWidth: stroke,
                    backgroundColor: Theme.of(context).dividerColor.withValues(alpha: 0.3),
                    color: brand.main,
                    strokeCap: StrokeCap.round,
                  ),
                ),
                Text('$pct%', style: AppTypography.jakarta(fontSize: 14, fontWeight: FontWeight.w800)),
              ],
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Monthly Budget',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 13.5),
                ),
                const SizedBox(height: 2),
                RichText(
                  text: TextSpan(
                    style: Theme.of(context).textTheme.bodySmall,
                    children: [
                      const TextSpan(text: 'MWK '),
                      TextSpan(
                        text: NumberFormat('#,##0').format(left),
                        style: AppTypography.mono(fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      TextSpan(text: ' left of ${NumberFormat('#,##0').format(_monthlyBudget)}'),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: LinearProgressIndicator(
                    value: pct / 100,
                    minHeight: 6,
                    backgroundColor: Theme.of(context).dividerColor.withValues(alpha: 0.3),
                    color: brand.main,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: Theme.of(context).textTheme.bodySmall?.color),
        ],
      ),
    );
  }

  Widget _buildUpcomingSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Upcoming Payments',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            Icon(Icons.event_repeat, color: context.brandAccent.main, size: 18),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 130,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: _scheduledRules.length.clamp(0, 5),
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final rule = _scheduledRules[index] as Map<String, dynamic>;
              final active = rule['is_active'] == true;
              return SizedBox(
                width: 210,
                child: FintechCard(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: AppColors.electricity.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(Icons.bolt, color: AppColors.electricity, size: 20),
                          ),
                          FintechStatusBadge(status: active ? 'AUTO-PAY ON' : 'MANUAL'),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        rule['rule_name']?.toString() ?? 'Scheduled',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 13.5),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        rule['provider_code']?.toString() ?? '',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const Spacer(),
                      FintechMoneyText(
                        amount: (rule['payment_amount'] as num?)?.toStringAsFixed(0) ?? '0',
                        fontSize: 16,
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildRecentActivity() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Recent Activity',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            TextButton(
              onPressed: () => openWalletScreen(context),
              child: const Text('See all'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (_recentTransactions.isEmpty)
          const FintechEmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'No transactions yet',
            subtitle: 'Pay your first bill to get started',
          )
        else
          FintechCard(
            padding: EdgeInsets.zero,
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _recentTransactions.length,
              separatorBuilder: (_, __) => Divider(height: 1, indent: 72, color: Theme.of(context).dividerColor),
              itemBuilder: (context, index) => _buildTransactionItem(_recentTransactions[index]),
            ),
          ),
      ],
    );
  }

  Widget _buildTransactionItem(Transaction txn) {
    late final IconData icon;
    late final Color color;

    if (txn.providerCode.contains('ESCOM')) {
      icon = Icons.bolt;
      color = AppColors.electricity;
    } else if (txn.providerCode.contains('WATER') || txn.providerCode.contains('LWB')) {
      icon = Icons.water_drop;
      color = AppColors.water;
    } else if (txn.providerCode.contains('MRA')) {
      icon = Icons.account_balance;
      color = AppColors.tax;
    } else {
      icon = Icons.tv;
      color = AppColors.tv;
    }

    return ListTile(
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(icon, color: color, size: 21),
      ),
      title: Text(txn.providerCode.replaceAll('_', ' ')),
      subtitle: Text(txn.accountNumber),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          FintechMoneyText(amount: txn.amount.toStringAsFixed(0), fontSize: 14),
          const SizedBox(height: 4),
          FintechStatusBadge(status: txn.status),
        ],
      ),
    );
  }

  Widget _demoBadge() {
    return Container(
      margin: const EdgeInsets.only(right: 8),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        'DEMO',
        style: AppTypography.jakarta(fontSize: 10, fontWeight: FontWeight.w700, color: AppColors.warning),
      ),
    );
  }

  void _showNotifications() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Theme.of(context).dividerColor,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Icon(Icons.notifications_none_outlined, size: 48, color: Theme.of(context).textTheme.bodySmall?.color),
            const SizedBox(height: AppSpacing.lg),
            Text('No new notifications', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }
}
