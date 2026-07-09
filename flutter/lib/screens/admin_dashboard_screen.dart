import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../services/app_unlock_service.dart';
import '../utils/app_error.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import '../widgets/error_states.dart';
import '../widgets/fintech_components.dart';
import 'app_unlock_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  bool _loading = true;
  String? _error;

  Map<String, dynamic>? _analytics;
  List<Map<String, dynamic>> _users = [];
  List<Map<String, dynamic>> _transactions = [];
  Map<String, dynamic>? _earnings;
  bool _earningsLoading = false;
  Map<String, dynamic>? _stuckPayments;
  Map<String, dynamic>? _settlements;
  String _settlementFilter = 'not_settled';
  bool _stuckLoading = false;
  bool _settlementsLoading = false;
  bool _actionLoading = false;

  final _currency = NumberFormat.currency(symbol: 'MK ', decimalDigits: 0);
  final _settlementNoteCtrl = TextEditingController();

  int get _stuckCount =>
      _analytics?['transactions']?['stuck_payments'] as int? ??
      _stuckPayments?['count'] as int? ??
      0;

  int get _notSettledCount =>
      _analytics?['transactions']?['not_settled_bank'] as int? ??
      _settlements?['reconciliation']?['not_settled_count'] as int? ??
      0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
    _tabController.addListener(_onTabChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  void _onTabChanged() {
    if (!_tabController.indexIsChanging) return;
    if (_tabController.index == 1 && _earnings == null) {
      _loadEarnings();
    }
    if (_tabController.index == 4 && _stuckPayments == null) {
      _loadStuck();
    }
    if (_tabController.index == 5 && _settlements == null) {
      _loadSettlements();
    }
  }

  Future<void> _bootstrap() async {
    await AppUnlockService.initialize();
    if (!mounted) return;
    if (AppUnlockService.guardEnabled && !AppUnlockService.isUnlocked) {
      final navigator = Navigator.of(context);
      final unlocked = await AppNavigation.push<bool>(
        context,
        const AppUnlockScreen(),
      );
      if (unlocked != true || !mounted) {
        navigator.pop();
        return;
      }
    }
    await _loadCore();
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _settlementNoteCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCore() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final analytics = await ApiService.getAdminAnalytics();
    final usersRes = await ApiService.getAdminUsers(limit: 100);
    final txRes = await ApiService.getAdminTransactions(limit: 100);
    if (!mounted) return;
    setState(() {
      _analytics = analytics.containsKey('error') ? null : analytics;
      _error = analytics['error']?.toString();
      _users = List<Map<String, dynamic>>.from(usersRes['users'] ?? []);
      _transactions =
          List<Map<String, dynamic>>.from(txRes['transactions'] ?? []);
      _loading = false;
    });
  }

  Future<void> _loadEarnings() async {
    setState(() => _earningsLoading = true);
    final data = await ApiService.getAdminEarnings(limit: 100);
    if (!mounted) return;
    setState(() {
      _earnings = data.containsKey('error') ? null : data;
      _earningsLoading = false;
    });
  }

  Future<void> _loadStuck() async {
    setState(() => _stuckLoading = true);
    final data = await ApiService.getStuckPayments();
    if (!mounted) return;
    setState(() {
      _stuckPayments = data.containsKey('error') ? null : data;
      _stuckLoading = false;
    });
  }

  Future<void> _loadSettlements() async {
    setState(() => _settlementsLoading = true);
    final data = await ApiService.getSettlementReconciliation(
      settlementStatus: _settlementFilter == 'all' ? null : _settlementFilter,
    );
    if (!mounted) return;
    setState(() {
      _settlements = data.containsKey('error') ? null : data;
      _settlementsLoading = false;
    });
  }

  Future<void> _loadAll() async {
    await _loadCore();
    if (_tabController.index == 1) await _loadEarnings();
    if (_tabController.index == 4) await _loadStuck();
    if (_tabController.index == 5) await _loadSettlements();
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: AppColors.error),
    );
  }

  void _showApiError(Map<String, dynamic> result, String fallback) {
    _showError(AppError.fromApiResult(result['error']?.toString(), fallback: fallback).message);
  }

  void _showSuccess(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<bool?> _confirm(String title, String message) {
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
  }

  Future<void> _toggleAdmin(Map<String, dynamic> user) async {
    final id = user['id'] as String?;
    if (id == null) return;
    setState(() => _actionLoading = true);
    final res = await ApiService.toggleUserAdmin(id);
    if (!mounted) return;
    setState(() => _actionLoading = false);
    if (res['success'] == true) {
      _showSuccess(
        res['is_admin'] == true
            ? '${user['full_name']} is now an admin'
            : 'Admin access removed',
      );
      await _loadAll();
    } else {
      _showApiError(res, 'Failed to update user');
    }
  }

  Future<void> _completeOne(String txId) async {
    setState(() => _actionLoading = true);
    final res = await ApiService.completeTransaction(txId);
    if (!mounted) return;
    setState(() => _actionLoading = false);
    if (res['success'] == true) {
      _showSuccess('Token: ${res['token'] ?? 'generated'}');
      await _loadAll();
    } else {
      _showApiError(res, 'Failed to complete');
    }
  }

  Future<void> _completeAllPending() async {
    final pending =
        _transactions.where((t) => t['status'] == 'pending').length;
    if (pending == 0) {
      _showSuccess('No pending transactions');
      return;
    }
    final confirmed = await _confirm(
      'Complete all pending?',
      'Generate tokens for $pending transaction(s).',
    );
    if (confirmed != true) return;
    setState(() => _actionLoading = true);
    final res = await ApiService.completeAllPendingTransactions();
    if (!mounted) return;
    setState(() => _actionLoading = false);
    if (res['success'] == true) {
      _showSuccess('Completed ${res['completed_count'] ?? 0} transaction(s)');
      await _loadAll();
    } else {
      _showApiError(res, 'Failed');
    }
  }

  Future<void> _retryStuck(String txId) async {
    setState(() => _actionLoading = true);
    final res = await ApiService.retryStuckFulfillment(txId);
    if (!mounted) return;
    setState(() => _actionLoading = false);
    if (res['success'] == true) {
      _showSuccess(res['message']?.toString() ?? 'Retry submitted');
      await _loadStuck();
      await _loadCore();
    } else {
      _showApiError(res, 'Retry failed');
    }
  }

  Future<void> _syncStuckToken(String txId) async {
    setState(() => _actionLoading = true);
    final res = await ApiService.syncStuckTokenFromPaychangu(txId);
    if (!mounted) return;
    setState(() => _actionLoading = false);
    if (res['success'] == true) {
      _showSuccess('Token synced');
      await _loadStuck();
    } else {
      _showApiError(res, 'Sync failed');
    }
  }

  Future<void> _closeStuckRefunded(String txId) async {
    final confirmed = await _confirm(
      'Refund to customer wallet?',
      'Credit the customer wallet and close this stuck payment. No token will be issued.',
    );
    if (confirmed != true) return;
    setState(() => _actionLoading = true);
    final res = await ApiService.closeStuckAsRefunded(txId);
    if (!mounted) return;
    setState(() => _actionLoading = false);
    if (res['success'] == true) {
      _showSuccess('Closed as refunded');
      await _loadStuck();
    } else {
      _showApiError(res, 'Failed');
    }
  }

  Future<void> _syncSettlementCharges() async {
    setState(() => _actionLoading = true);
    final res = await ApiService.syncSettlementCharges();
    if (!mounted) return;
    setState(() => _actionLoading = false);
    if (res['success'] == true) {
      _showSuccess('Charges synced from PayChangu');
      await _loadSettlements();
    } else {
      _showApiError(res, 'Sync failed');
    }
  }

  Future<void> _markAllNotSettledSettled() async {
    final txs = List<Map<String, dynamic>>.from(
      _settlements?['transactions'] ?? [],
    );
    if (txs.isEmpty) return;
    final ids = txs.map((t) => t['id'].toString()).toList();
    final confirmed = await _confirm(
      'Mark as settled?',
      'Mark ${ids.length} transaction(s) as bank-settled.',
    );
    if (confirmed != true) return;
    setState(() => _actionLoading = true);
    final res = await ApiService.markSettlements(
      transactionIds: ids,
      settlementStatus: 'settled',
      note: _settlementNoteCtrl.text.trim().isEmpty
          ? null
          : _settlementNoteCtrl.text.trim(),
      settledAt: DateTime.now().toIso8601String(),
    );
    if (!mounted) return;
    setState(() => _actionLoading = false);
    if (res['success'] == true) {
      _showSuccess('Updated ${res['updated_count'] ?? 0} record(s)');
      await _loadSettlements();
      await _loadCore();
    } else {
      _showApiError(res, 'Failed');
    }
  }

  Future<void> _openPaychangu() async {
    final url = Uri.parse(
      _stuckPayments?['paychangu_dashboard_url'] as String? ??
          'https://dashboard.paychangu.com',
    );
    if (await canLaunchUrl(url)) {
      await launchUrl(url, mode: LaunchMode.externalApplication);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor:
          isDark ? AppColors.backgroundDark : AppColors.backgroundLight,
      appBar: AppBar(
        title: const Text('Admin'),
        centerTitle: false,
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabAlignment: TabAlignment.start,
          tabs: [
            const Tab(text: 'Overview'),
            const Tab(text: 'Earnings'),
            const Tab(text: 'Users'),
            const Tab(text: 'Txns'),
            Tab(
              text: _stuckCount > 0 ? 'Stuck ($_stuckCount)' : 'Stuck',
            ),
            Tab(
              text: _notSettledCount > 0
                  ? 'Settle ($_notSettledCount)'
                  : 'Settle',
            ),
          ],
        ),
        actions: [
          if (_actionLoading)
            const Padding(
              padding: EdgeInsets.all(16),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else
            IconButton(icon: const Icon(Icons.refresh), onPressed: _loadAll),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _analytics == null
              ? _buildErrorState()
              : TabBarView(
                  controller: _tabController,
                  children: [
                    _buildOverview(isDark),
                    _buildEarnings(isDark),
                    _buildUsers(isDark),
                    _buildTransactions(isDark),
                    _buildStuck(isDark),
                    _buildSettlements(isDark),
                  ],
                ),
    );
  }

  Widget _buildErrorState() {
    final err = AppError.fromApiResult(_error, fallback: 'Could not load admin data.');
    final isLocked = _error!.toLowerCase().contains('locked');
    return AppErrorView(
      error: err,
      onRetry: isLocked
          ? () async {
              final unlocked = await AppNavigation.push<bool>(
                context,
                const AppUnlockScreen(),
              );
              if (unlocked == true && mounted) await _loadAll();
            }
          : _loadAll,
      retryLabel: isLocked ? 'Unlock Admin Access' : 'Try Again',
      secondaryActionLabel: isLocked ? 'Retry' : null,
      onSecondaryAction: isLocked ? _loadAll : null,
    );
  }

  Widget _buildOverview(bool isDark) {
    final users = _analytics?['users'] as Map<String, dynamic>? ?? {};
    final tx = _analytics?['transactions'] as Map<String, dynamic>? ?? {};
    final revenue = _analytics?['revenue'] as Map<String, dynamic>? ?? {};
    final totalRev = (revenue['total'] as num?)?.toDouble() ?? 0;

    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_stuckCount > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: FintechBanner(
                type: FintechBannerType.warning,
                icon: Icons.warning_amber_rounded,
                message: '$_stuckCount paid — token not issued. Open Stuck tab.',
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => _tabController.animateTo(4),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          if (_notSettledCount > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: FintechBanner(
                type: FintechBannerType.info,
                icon: Icons.account_balance_outlined,
                message: '$_notSettledCount awaiting bank settlement. Reconcile.',
                child: Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => _tabController.animateTo(5),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: FintechMetricTile(
                  label: 'Users',
                  value: '${users['total'] ?? 0}',
                  icon: Icons.people,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FintechMetricTile(
                  label: 'Transactions',
                  value: '${tx['total'] ?? 0}',
                  icon: Icons.receipt_long,
                  color: AppColors.info,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FintechMetricTile(
            label: 'Revenue',
            value: totalRev.toStringAsFixed(0),
            icon: Icons.payments,
            color: AppColors.success,
            isMoney: true,
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _actionLoading ? null : _completeAllPending,
              icon: const Icon(Icons.done_all),
              label: const Text('Complete all pending'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.success,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          const SizedBox(height: 20),
          const FintechSectionLabel(title: 'Recent transactions'),
          const SizedBox(height: 8),
          ...(_analytics?['recent_transactions'] as List<dynamic>? ?? [])
              .take(5)
              .map(
                (t) => _transactionTile(
                  Map<String, dynamic>.from(t as Map),
                  isDark,
                  compact: true,
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildEarnings(bool isDark) {
    final summary =
        _earnings?['summary']?['successful_only'] as Map<String, dynamic>? ??
            {};
    final fees = (summary['platform_fees_mwk'] as num?)?.toDouble() ?? 0;
    final volume = (summary['utility_volume_mwk'] as num?)?.toDouble() ?? 0;
    final charged = (summary['total_charged_mwk'] as num?)?.toDouble() ?? 0;
    final txRows = List<Map<String, dynamic>>.from(
      _earnings?['transactions'] ?? [],
    );

    return RefreshIndicator(
      onRefresh: () async {
        await _loadEarnings();
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_earningsLoading && _earnings == null)
            const Center(child: CircularProgressIndicator())
          else ...[
            Row(
              children: [
                Expanded(
                  child: FintechMetricTile(
                    label: 'Platform fees',
                    value: fees.toStringAsFixed(0),
                    icon: Icons.payments_outlined,
                    color: AppColors.success,
                    isMoney: true,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FintechMetricTile(
                    label: 'Utility volume',
                    value: volume.toStringAsFixed(0),
                    icon: Icons.receipt_long,
                    color: AppColors.primary,
                    isMoney: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FintechMetricTile(
              label: 'Total charged',
              value: charged.toStringAsFixed(0),
              icon: Icons.account_balance_wallet_outlined,
              color: AppColors.info,
              isMoney: true,
            ),
            const SizedBox(height: 20),
            const FintechSectionLabel(title: 'All transactions'),
            const SizedBox(height: 8),
            if (txRows.isEmpty)
              const FintechEmptyState(
                icon: Icons.receipt_long_outlined,
                title: 'No transactions in this period',
              )
            else
              ...txRows.map(
                (tx) => Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: FintechCard(
                    child: ListTile(
                      title: Text(tx['provider_code']?.toString() ?? '—'),
                      subtitle: Text(
                        '${tx['reference'] ?? ''}\n'
                        'Utility: ${_currency.format((tx['utility_amount_mwk'] as num?)?.toDouble() ?? 0)} • '
                        'Fee: ${_currency.format((tx['platform_fee_mwk'] as num?)?.toDouble() ?? 0)}',
                      ),
                      isThreeLine: true,
                      trailing: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          FintechMoneyText(
                            amount: ((tx['total_charged_mwk'] as num?)?.toDouble() ?? 0)
                                .toStringAsFixed(0),
                            fontSize: 14,
                          ),
                          FintechStatusBadge(status: tx['status']?.toString() ?? ''),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildUsers(bool isDark) {
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _users.length,
        itemBuilder: (context, index) {
          final u = _users[index];
          final isAdmin = u['is_admin'] == true;
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: FintechCard(
              child: Row(
              children: [
                CircleAvatar(
                  backgroundColor: isAdmin
                      ? AppColors.primary.withValues(alpha: 0.15)
                      : AppColors.info.withValues(alpha: 0.15),
                  child: Icon(
                    isAdmin ? Icons.admin_panel_settings : Icons.person,
                    color: isAdmin ? AppColors.primary : AppColors.info,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        u['full_name']?.toString() ?? 'User',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        (u['phone'] ?? u['email'] ?? '').toString(),
                        style: TextStyle(
                          fontSize: 13,
                          color: isDark
                              ? AppColors.textSecondaryDark
                              : AppColors.textSecondaryLight,
                        ),
                      ),
                    ],
                  ),
                ),
                TextButton(
                  onPressed:
                      _actionLoading ? null : () => _toggleAdmin(u),
                  child: Text(isAdmin ? 'Remove' : 'Make admin'),
                ),
              ],
            ),
          ),
        );
        },
      ),
    );
  }

  Widget _buildTransactions(bool isDark) {
    final pending =
        _transactions.where((t) => t['status'] == 'pending').length;

    return Column(
      children: [
        if (pending > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _actionLoading ? null : _completeAllPending,
                icon: const Icon(Icons.done_all, size: 18),
                label: Text('Complete all pending ($pending)'),
              ),
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadAll,
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _transactions.length,
              itemBuilder: (context, index) =>
                  _transactionTile(_transactions[index], isDark),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStuck(bool isDark) {
    if (_stuckLoading && _stuckPayments == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final wallet = _stuckPayments?['wallet'] as Map<String, dynamic>? ?? {};
    final txs = List<Map<String, dynamic>>.from(
      _stuckPayments?['transactions'] ?? [],
    );

    return RefreshIndicator(
      onRefresh: _loadStuck,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              TextButton.icon(
                onPressed: _openPaychangu,
                icon: const Icon(Icons.open_in_new, size: 16),
                label: const Text('PayChangu'),
              ),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.refresh),
                onPressed: _stuckLoading ? null : _loadStuck,
              ),
            ],
          ),
          if (wallet['success'] == true) ...[
            Row(
              children: [
                Expanded(
                  child: FintechMetricTile(
                    label: 'Main wallet',
                    value: ((wallet['main_balance'] as num?)?.toDouble() ?? 0)
                        .toStringAsFixed(0),
                    icon: Icons.account_balance_wallet,
                    color: wallet['negative_main'] == true
                        ? AppColors.error
                        : AppColors.success,
                    isMoney: true,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FintechMetricTile(
                    label: 'Collection',
                    value: ((wallet['collection_balance'] as num?)?.toDouble() ?? 0)
                        .toStringAsFixed(0),
                    icon: Icons.savings_outlined,
                    color: AppColors.info,
                    isMoney: true,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ],
          FintechSectionLabel(
            title: 'Stuck payments (${_stuckPayments?['count'] ?? txs.length})',
          ),
          const SizedBox(height: 4),
          Text(
            'Paid but token not issued — retry or sync',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          if (txs.isEmpty)
            const FintechEmptyState(
              icon: Icons.check_circle_outline,
              title: 'No stuck payments',
              subtitle: 'All tokens issued.',
            )
          else
            ...txs.map((t) => _stuckTile(t, isDark)),
        ],
      ),
    );
  }

  Widget _stuckTile(Map<String, dynamic> t, bool isDark) {
    final id = t['id']?.toString() ?? '';
    final amount = (t['amount'] as num?)?.toDouble() ?? 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: FintechCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    t['provider_code']?.toString() ?? '',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                FintechStatusBadge(status: t['status']?.toString() ?? 'stuck'),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(child: Text('${t['account_number']}')),
                FintechMoneyText(amount: amount.toStringAsFixed(0), fontSize: 14),
              ],
            ),
          if (t['reference'] != null)
            Text(t['reference'].toString(), style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: _actionLoading ? null : () => _retryStuck(id),
                child: const Text('Retry'),
              ),
              OutlinedButton(
                onPressed: _actionLoading ? null : () => _syncStuckToken(id),
                child: const Text('Sync token'),
              ),
              TextButton(
                onPressed:
                    _actionLoading ? null : () => _closeStuckRefunded(id),
                child: const Text('Close refunded'),
              ),
            ],
          ),
        ],
      ),
    ),
    );
  }

  Widget _buildSettlements(bool isDark) {
    if (_settlementsLoading && _settlements == null) {
      return const Center(child: CircularProgressIndicator());
    }

    final recon =
        _settlements?['reconciliation'] as Map<String, dynamic>? ?? {};
    final txs = List<Map<String, dynamic>>.from(
      _settlements?['transactions'] ?? [],
    );

    return RefreshIndicator(
      onRefresh: _loadSettlements,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const FintechSectionLabel(title: 'Bank settlement'),
          const SizedBox(height: 4),
          Text(
            'Reconcile PayChangu charges with your bank',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FintechMetricTile(
                  label: 'Not settled',
                  value: '${recon['not_settled_count'] ?? 0}',
                  icon: Icons.pending_outlined,
                  color: AppColors.warning,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FintechMetricTile(
                  label: 'Settled',
                  value: '${recon['settled_count'] ?? 0}',
                  icon: Icons.check_circle_outline,
                  color: AppColors.success,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _settlementFilter,
            decoration: const InputDecoration(labelText: 'Filter'),
            items: const [
              DropdownMenuItem(value: 'not_settled', child: Text('Not settled')),
              DropdownMenuItem(value: 'settled', child: Text('Settled')),
              DropdownMenuItem(
                value: 'settlement_failed',
                child: Text('Failed'),
              ),
              DropdownMenuItem(value: 'all', child: Text('All')),
            ],
            onChanged: (v) {
              if (v == null) return;
              setState(() => _settlementFilter = v);
              _loadSettlements();
            },
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _settlementNoteCtrl,
            decoration: const InputDecoration(
              labelText: 'Settlement note (optional)',
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _actionLoading ? null : _syncSettlementCharges,
                  icon: const Icon(Icons.sync, size: 18),
                  label: const Text('Sync charges'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: txs.isEmpty || _actionLoading
                      ? null
                      : _markAllNotSettledSettled,
                  icon: const Icon(Icons.done_all, size: 18),
                  label: const Text('Mark settled'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.success,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (txs.isEmpty)
            const FintechEmptyState(
              icon: Icons.receipt_long_outlined,
              title: 'No transactions for this filter',
            )
          else
            ...txs.map((t) {
              final status = t['settlement_status']?.toString() ?? '';
              return Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: FintechCard(
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t['provider_code']?.toString() ?? '',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    '${t['reference'] ?? t['id']} · ',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                                FintechMoneyText(
                                  amount: ((t['amount'] as num?)?.toDouble() ?? 0)
                                      .toStringAsFixed(0),
                                  fontSize: 12,
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      FintechStatusBadge(status: status),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _transactionTile(
    Map<String, dynamic> t,
    bool isDark, {
    bool compact = false,
  }) {
    final status = t['status']?.toString() ?? '';
    final amount = (t['amount'] as num?)?.toDouble() ?? 0;
    final isPending = status == 'pending';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: FintechCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    t['provider_code']?.toString() ?? '',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                FintechStatusBadge(status: status),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(child: Text('${t['account_number']}')),
                FintechMoneyText(amount: amount.toStringAsFixed(0), fontSize: 14),
              ],
            ),
          if (t['token'] != null) ...[
            const SizedBox(height: 6),
            SelectableText(
              'Token: ${t['token']}',
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.success,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          if (isPending && !compact) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton(
                onPressed: _actionLoading
                    ? null
                    : () => _completeOne(t['id'].toString()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.success,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Complete'),
              ),
            ),
          ],
          ],
        ),
      ),
    );
  }
}
