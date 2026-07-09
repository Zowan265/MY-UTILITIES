import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import '../models/models.dart';
import '../utils/app_error.dart';
import '../utils/app_navigation.dart';
import '../constants/accent_palettes.dart';
import '../utils/theme.dart';
import '../widgets/biller_picker_sheet.dart';
import '../widgets/error_states.dart';
import '../widgets/fintech_components.dart';
import '../widgets/wallet_topup_sheet.dart';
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
  Map<String, dynamic>? _wallet;
  List<Transaction> _recentTransactions = [];
  List<Provider> _providers = [];
  List<dynamic> _scheduledRules = [];
  double _monthlyBudget = 60000;
  bool _loading = true;
  bool _hideBalance = false;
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
        ApiService.getWallet(),
        ApiService.getTransactions(),
        ApiService.getProviders(),
        ApiService.getAutoPayRules(),
        ApiService.getMonthlyBudget(),
      ]);

      if (mounted) {
        setState(() {
          _stats = results[0] as Map<String, dynamic>;
          _wallet = results[1] as Map<String, dynamic>;
          _recentTransactions = (results[2] as List<Transaction>).take(5).toList();
          _providers = results[3] as List<Provider>;
          _scheduledRules = results[4] as List<dynamic>;
          _monthlyBudget = results[5] as double;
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

  double get _walletBalance => (_wallet?['balance'] as num?)?.toDouble() ?? 0;

  double get _monthSpent =>
      (_stats['this_month'] ?? _stats['total_amount'] ?? 0).toDouble();

  int get _budgetPercent =>
      _monthlyBudget <= 0 ? 0 : (_monthSpent / _monthlyBudget * 100).round().clamp(0, 999);

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _firstName(String? fullName) {
    if (fullName == null || fullName.isEmpty) return 'there';
    return fullName.split(' ').first;
  }

  String _initials(String? fullName) {
    if (fullName == null || fullName.isEmpty) return 'U';
    final parts = fullName.trim().split(RegExp(r'\s+'));
    if (parts.length == 1) return parts[0].substring(0, 1).toUpperCase();
    return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
  }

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

  Future<void> _openBillerPicker() async {
    if (_providers.isEmpty) return;
    await showBillerPickerSheet(
      context,
      providers: _providers,
      onProviderSelected: (p) => AppNavigation.push(context, BuyTokenScreen(provider: p)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = ApiService.currentUser;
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
                      _buildWalletCard(brand),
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
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [brand.light, brand.deep],
            ),
            borderRadius: BorderRadius.circular(14),
          ),
          alignment: Alignment.center,
          child: Text(
            _initials(fullName),
            style: AppTypography.jakarta(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${_greeting()},', style: Theme.of(context).textTheme.bodySmall),
              Text(
                '${_firstName(fullName)} ${fullName?.split(' ').skip(1).join(' ') ?? ''}'.trim(),
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontSize: 16,
                    ),
              ),
            ],
          ),
        ),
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

  Widget _buildWalletCard(AccentPalette brand) {
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: brand.gradient,
        ),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: brand.main.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.account_balance_wallet, color: Colors.white70, size: 16),
              const SizedBox(width: 7),
              Text(
                'SMARTPAY WALLET',
                style: AppTypography.jakarta(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => setState(() => _hideBalance = !_hideBalance),
                child: Icon(
                  _hideBalance ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                  color: Colors.white.withValues(alpha: 0.85),
                  size: 20,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (_hideBalance)
            Text(
              '••••••',
              style: AppTypography.mono(fontSize: 38, fontWeight: FontWeight.w700, color: Colors.white),
            )
          else
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    'MWK',
                    style: AppTypography.jakarta(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Colors.white.withValues(alpha: 0.75),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  NumberFormat('#,##0').format(_walletBalance),
                  style: AppTypography.mono(
                    fontSize: 38,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                    letterSpacing: -1,
                  ),
                ),
              ],
            ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Material(
                  color: Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    onTap: () async {
                      await showWalletTopUpAmountSheet(context);
                      if (mounted) _loadData();
                    },
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.add, color: Colors.white, size: 18),
                          const SizedBox(width: 7),
                          Text(
                            'Top Up',
                            style: AppTypography.jakarta(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Material(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  child: InkWell(
                    onTap: _openBillerPicker,
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.bolt, color: brand.deep, size: 18),
                          const SizedBox(width: 7),
                          Text(
                            'Pay a Bill',
                            style: AppTypography.jakarta(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: brand.deep,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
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
