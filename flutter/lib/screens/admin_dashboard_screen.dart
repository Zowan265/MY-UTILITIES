import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import '../services/app_unlock_service.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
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
  bool _actionLoading = false;

  final _currency = NumberFormat.currency(symbol: 'MK ', decimalDigits: 0);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _bootstrap());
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
    await _loadAll();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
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

  Future<void> _toggleAdmin(Map<String, dynamic> user) async {
    final id = user['id'] as String?;
    if (id == null) return;
    setState(() => _actionLoading = true);
    final res = await ApiService.toggleUserAdmin(id);
    if (!mounted) return;
    setState(() => _actionLoading = false);
    if (res['success'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res['is_admin'] == true
                ? '${user['full_name']} is now an admin'
                : 'Admin access removed for ${user['full_name']}',
          ),
        ),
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
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Token: ${res['token'] ?? 'generated'}')),
      );
      await _loadAll();
    } else {
      _showError(res['error']?.toString() ?? 'Failed to complete');
    }
  }

  Future<void> _completeAllPending() async {
    final pending =
        _transactions.where((t) => t['status'] == 'pending').length;
    if (pending == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No pending transactions')),
      );
      return;
    }
    final confirmed = await _confirm(
      'Complete all pending?',
      'This will generate tokens for $pending transaction(s).',
    );
    if (confirmed != true) return;
    setState(() => _actionLoading = true);
    final res = await ApiService.completeAllPendingTransactions();
    if (!mounted) return;
    setState(() => _actionLoading = false);
    if (res['success'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Completed ${res['completed_count'] ?? 0} transaction(s)',
          ),
        ),
      );
      await _loadAll();
    } else {
      _showError(res['error']?.toString() ?? 'Failed');
    }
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

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: AppColors.error),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Dashboard'),
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(text: 'Overview'),
            Tab(text: 'Users'),
            Tab(text: 'Transactions'),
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
            IconButton(
              icon: const Icon(Icons.refresh),
              onPressed: _loadAll,
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _analytics == null
              ? Center(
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
                        OutlinedButton(
                          onPressed: _loadAll,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : TabBarView(
                  controller: _tabController,
                  children: <Widget>[
                    _buildOverview(isDark),
                    _buildUsers(isDark),
                    _buildTransactions(isDark),
                  ],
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
          Row(
            children: [
              Expanded(
                child: _statCard(
                  'Users',
                  '${users['total'] ?? 0}',
                  '${users['admins'] ?? 0} admins',
                  Icons.people,
                  AppColors.primary,
                  isDark,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _statCard(
                  'Transactions',
                  '${tx['total'] ?? 0}',
                  '${tx['pending'] ?? 0} pending',
                  Icons.receipt_long,
                  AppColors.info,
                  isDark,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _statCard(
            'Revenue',
            _currency.format(totalRev),
            '${tx['successful'] ?? 0} successful',
            Icons.payments,
            AppColors.success,
            isDark,
            fullWidth: true,
          ),
          const SizedBox(height: 24),
          Text(
            'Quick actions',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 12),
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
          const SizedBox(height: 24),
          Text(
            'Recent transactions',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 8),
          ...(_analytics?['recent_transactions'] as List<dynamic>? ?? [])
              .take(5)
              .map<Widget>(
                (t) => _transactionTile(
                  Map<String, dynamic>.from(t as Map),
                  isDark,
                  compact: true,
                ),
              )
              ,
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
          final phone = u['phone'] ?? u['email'] ?? '';
          return Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: ListTile(
              leading: CircleAvatar(
                backgroundColor: isAdmin
                    ? AppColors.primary.withAlpha(40)
                    : AppColors.info.withAlpha(40),
                child: Icon(
                  isAdmin ? Icons.admin_panel_settings : Icons.person,
                  color: isAdmin ? AppColors.primary : AppColors.info,
                ),
              ),
              title: Text(u['full_name']?.toString() ?? 'User'),
              subtitle: Text(phone.toString()),
              trailing: isAdmin
                  ? OutlinedButton(
                      onPressed: _actionLoading
                          ? null
                          : () => _toggleAdmin(u),
                      child: const Text('Remove admin'),
                    )
                  : ElevatedButton(
                      onPressed: _actionLoading
                          ? null
                          : () => _toggleAdmin(u),
                      child: const Text('Make admin'),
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

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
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
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withAlpha(30),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    status.toUpperCase(),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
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
            if (t['reference'] != null)
              Text(
                t['reference'].toString(),
                style: const TextStyle(fontSize: 12),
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

  Widget _statCard(
    String label,
    String value,
    String subtitle,
    IconData icon,
    Color color,
    bool isDark, {
    bool fullWidth = false,
  }) {
    return Container(
      width: fullWidth ? double.infinity : null,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 12),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: isDark
                  ? AppColors.textSecondaryDark
                  : AppColors.textSecondaryLight,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
          ),
          Text(
            subtitle,
            style: TextStyle(
              fontSize: 12,
              color: isDark
                  ? AppColors.textSecondaryDark
                  : AppColors.textSecondaryLight,
            ),
          ),
        ],
      ),
    );
  }
}
