import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../services/app_unlock_service.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import '../widgets/ios_components.dart';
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
    _tabController = TabController(length: 5, vsync: this);
    _tabController.addListener(_onTabChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) return;
    _loadTabDataIfNeeded(_tabController.index);
  }

  void _loadTabDataIfNeeded(int index) {
    if (index == 3 && _stuckPayments == null && !_stuckLoading) {
      _loadStuck();
    }
    if (index == 4 && _settlements == null && !_settlementsLoading) {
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
    if (_tabController.index == 3) await _loadStuck();
    if (_tabController.index == 4) await _loadSettlements();
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: AppColors.error),
    );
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
      _showError(res['error']?.toString() ?? 'Failed to update user');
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
      _showError(res['error']?.toString() ?? 'Failed to complete');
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
      'Retry PayChangu bill pay for paid transaction(s). Unpaid checkouts are skipped.',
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
      _showError(res['error']?.toString() ?? 'Failed');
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
      _showError(res['error']?.toString() ?? 'Retry failed');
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
      _showError(res['error']?.toString() ?? 'Sync failed');
    }
  }

  Future<void> _closeStuckRefunded(String txId) async {
    final confirmed = await _confirm(
      'Close as refunded?',
      'Mark this payment as refunded and close the stuck case.',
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
      _showError(res['error']?.toString() ?? 'Failed');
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
      _showError(res['error']?.toString() ?? 'Sync failed');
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
      _showError(res['error']?.toString() ?? 'Failed');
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
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildOverviewTab(isDark),
          _buildUsersTab(isDark),
          _buildTransactionsTab(isDark),
          _buildStuck(isDark),
          _buildSettlements(isDark),
        ],
      ),
    );
  }

  Widget _buildOverviewTab(bool isDark) {
    if (_loading && _analytics == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null && _analytics == null) {
      return _buildErrorState();
    }
    return _buildOverview(isDark);
  }

  Widget _buildUsersTab(bool isDark) {
    if (_loading && _users.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    return _buildUsers(isDark);
  }

  Widget _buildTransactionsTab(bool isDark) {
    if (_loading && _transactions.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }
    return _buildTransactions(isDark);
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(_error!, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            if (_error!.toLowerCase().contains('locked'))
              ElevatedButton(
                onPressed: () async {
                  final unlocked = await AppNavigation.push<bool>(
                    context,
                    const AppUnlockScreen(),
                  );
                  if (unlocked == true && mounted) await _loadAll();
                },
                child: const Text('Unlock admin access'),
              ),
            const SizedBox(height: 8),
            OutlinedButton(onPressed: _loadAll, child: const Text('Retry')),
          ],
        ),
      ),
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
              child: IosAlertBanner(
                message:
                    '$_stuckCount paid — token not issued. Open Stuck tab.',
                icon: Icons.warning_amber_rounded,
                color: AppColors.warning,
                actionLabel: 'Open',
                onTap: () => _tabController.animateTo(3),
              ),
            ),
          if (_notSettledCount > 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: IosAlertBanner(
                message:
                    '$_notSettledCount awaiting bank settlement. Reconcile.',
                icon: Icons.account_balance_outlined,
                color: AppColors.info,
                actionLabel: 'Open',
                onTap: () => _tabController.animateTo(4),
              ),
            ),
          Row(
            children: [
              Expanded(
                child: IosStatTile(
                  label: 'Users',
                  value: '${users['total'] ?? 0}',
                  subtitle: '${users['admins'] ?? 0} admins',
                  icon: Icons.people,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: IosStatTile(
                  label: 'Transactions',
                  value: '${tx['total'] ?? 0}',
                  subtitle: '${tx['pending'] ?? 0} pending',
                  icon: Icons.receipt_long,
                  color: AppColors.info,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          IosStatTile(
            label: 'Revenue',
            value: _currency.format(totalRev),
            subtitle: '${tx['successful'] ?? 0} successful',
            icon: Icons.payments,
            color: AppColors.success,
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
          const IosSectionHeader(title: 'Recent transactions'),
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

  Widget _buildUsers(bool isDark) {
    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _users.length,
        itemBuilder: (context, index) {
          final u = _users[index];
          final isAdmin = u['is_admin'] == true;
          return IosCard(
            margin: const EdgeInsets.only(bottom: 10),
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
                  child: IosStatTile(
                    label: 'Main wallet',
                    value: _currency.format(
                      (wallet['main_balance'] as num?)?.toDouble() ?? 0,
                    ),
                    icon: Icons.account_balance_wallet,
                    color: wallet['negative_main'] == true
                        ? AppColors.error
                        : AppColors.success,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: IosStatTile(
                    label: 'Collection',
                    value: _currency.format(
                      (wallet['collection_balance'] as num?)?.toDouble() ?? 0,
                    ),
                    icon: Icons.savings_outlined,
                    color: AppColors.info,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
          ] else if (wallet.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                wallet['message']?.toString() ??
                    'Could not load PayChangu wallet balance',
                style: TextStyle(
                  color: AppColors.warning,
                  fontSize: 13,
                ),
              ),
            ),
          ],
          IosSectionHeader(
            title: 'Stuck payments (${_stuckPayments?['count'] ?? txs.length})',
            subtitle: 'Paid but token not issued — retry or sync',
          ),
          const SizedBox(height: 8),
          if (txs.isEmpty)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(
                child: Text('No stuck payments — all tokens issued.'),
              ),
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

    return IosCard(
      margin: const EdgeInsets.only(bottom: 10),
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
              IosStatusChip(
                label: t['status']?.toString() ?? 'stuck',
                color: AppColors.warning,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text('${t['account_number']} · ${_currency.format(amount)}'),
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
          const IosSectionHeader(
            title: 'Bank settlement',
            subtitle: 'Reconcile PayChangu charges with your bank',
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: IosStatTile(
                  label: 'Not settled',
                  value: '${recon['not_settled_count'] ?? 0}',
                  subtitle: _currency.format(
                    (recon['not_settled_charged_mwk'] as num?)?.toDouble() ??
                        0,
                  ),
                  icon: Icons.pending_outlined,
                  color: AppColors.warning,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: IosStatTile(
                  label: 'Settled',
                  value: '${recon['settled_count'] ?? 0}',
                  subtitle: _currency.format(
                    (recon['settled_charged_mwk'] as num?)?.toDouble() ?? 0,
                  ),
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
            const Padding(
              padding: EdgeInsets.all(24),
              child: Center(child: Text('No transactions for this filter.')),
            )
          else
            ...txs.map((t) {
              final status = t['settlement_status']?.toString() ?? '';
              Color c = AppColors.warning;
              if (status == 'settled') c = AppColors.success;
              if (status == 'settlement_failed') c = AppColors.error;
              return IosCard(
                margin: const EdgeInsets.only(bottom: 8),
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
                          Text(
                            '${t['reference'] ?? t['id']} · ${_currency.format((t['amount'] as num?)?.toDouble() ?? 0)}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                    ),
                    IosStatusChip(label: status, color: c),
                  ],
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

    Color statusColor;
    switch (status) {
      case 'success':
        statusColor = AppColors.success;
        break;
      case 'failed':
        statusColor = AppColors.error;
        break;
      default:
        statusColor = AppColors.warning;
    }

    return IosCard(
      margin: const EdgeInsets.only(bottom: 10),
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
              IosStatusChip(label: status, color: statusColor),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${t['account_number']} · ${_currency.format(amount)}',
            style: TextStyle(
              fontSize: 13,
              color: isDark
                  ? AppColors.textSecondaryDark
                  : AppColors.textSecondaryLight,
            ),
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
    );
  }
}
