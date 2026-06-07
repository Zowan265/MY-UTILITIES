import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import '../utils/theme.dart';
import 'emergency_credit_screen.dart';

class SmartAssistantTab extends StatefulWidget {
  const SmartAssistantTab({super.key});

  @override
  State<SmartAssistantTab> createState() => _SmartAssistantTabState();
}

class _SmartAssistantTabState extends State<SmartAssistantTab> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  List<Map<String, dynamic>> _autoPayRules = [];
  Map<String, dynamic>? _insights;
  List<Map<String, dynamic>> _groups = [];
  List<Map<String, dynamic>> _beneficiaries = [];
  List<Map<String, dynamic>> _fraudAlerts = [];
  Map<String, dynamic> _securitySettings = {};
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    
    final results = await Future.wait([
      ApiService.getAutoPayRules(),
      ApiService.getInsightsDashboard(),
      ApiService.getPaymentGroups(),
      ApiService.getTrustedBeneficiaries(),
      ApiService.getFraudAlerts(),
      ApiService.getSecuritySettings(),
    ]);

    if (mounted) {
      setState(() {
        _autoPayRules = List<Map<String, dynamic>>.from(results[0] as List? ?? []);
        _insights = results[1] as Map<String, dynamic>?;
        _groups = List<Map<String, dynamic>>.from(results[2] as List? ?? []);
        _beneficiaries = List<Map<String, dynamic>>.from(results[3] as List? ?? []);
        _fraudAlerts = (results[4] as List? ?? [])
            .where((a) => a['is_resolved'] != true && a['dismissed'] != true)
            .toList()
            .cast<Map<String, dynamic>>();
        _securitySettings = results[5] as Map<String, dynamic>? ?? {};
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_loading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Smart Assistant'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: _loadData,
            tooltip: 'Refresh',
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(icon: Icon(Icons.auto_awesome), text: 'Automation'),
            Tab(icon: Icon(Icons.people), text: 'Groups'),
            Tab(icon: Icon(Icons.security), text: 'Security'),
            Tab(icon: Icon(Icons.insights), text: 'Insights'),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: _loadData,
        color: AppColors.primary,
        child: TabBarView(
          controller: _tabController,
          children: <Widget>[
            _buildAutomationTab(isDark),
            _buildGroupsTab(isDark),
            _buildSecurityTab(isDark),
            _buildInsightsTab(isDark),
          ],
        ),
      ),
    );
  }

  // Extra bottom padding so scroll content clears the floating nav bar (extendBody)
  // and the "Pay" FAB instead of being hidden behind them.
  EdgeInsets get _scrollPadding => EdgeInsets.fromLTRB(
        16,
        16,
        16,
        96 + MediaQuery.of(context).padding.bottom,
      );

  Widget _buildEmergencyCreditCard(bool isDark) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [Colors.orange.withAlpha(204), Colors.deepOrange.shade400],
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => openEmergencyCreditScreen(context),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(51),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.emergency, color: Colors.white),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Emergency Credit',
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        'PayChangu advance · 21-day term · auto-repay on next purchase',
                        style: TextStyle(
                          color: Colors.white.withAlpha(217),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right, color: Colors.white),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAutomationTab(bool isDark) {
    return SingleChildScrollView(
      padding: _scrollPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildEmergencyCreditCard(isDark),
          // Fraud Alerts Banner
          if (_fraudAlerts.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: AppColors.error.withAlpha(26),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.error.withAlpha(77)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: AppColors.error),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${_fraudAlerts.length} Security Alert(s)',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppColors.error,
                          ),
                        ),
                        Text(
                          _fraudAlerts.first['description'] ?? '',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                          ),
                          maxLines: 2,
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => _tabController.animateTo(2),
                    child: const Text('Review'),
                  ),
                ],
              ),
            ),

          // Auto-Pay Rules Section
          _buildSectionHeader(
            'Auto-Pay Rules',
            Icons.auto_awesome,
            AppColors.primary,
            onAdd: () => _showAddAutoPayRuleDialog(),
          ),
          const SizedBox(height: 12),
          
          if (_autoPayRules.isEmpty)
            _buildEmptyState(
              'No auto-pay rules yet',
              'Set up rules to automatically pay when balance is low',
              Icons.auto_awesome_outlined,
            )
          else
            ..._autoPayRules.map<Widget>((rule) => _buildAutoPayRuleCard(rule, isDark)),

          const SizedBox(height: 24),

          // Spending Predictions
          if (_insights?['summary'] != null) ...[
            _buildSectionHeader(
              'Spending Overview',
              Icons.trending_up,
              AppColors.info,
            ),
            const SizedBox(height: 12),
            _buildSpendingCards(isDark),
            const SizedBox(height: 24),
          ],

          // Smart Tips
          if (_insights?['tips'] != null && (_insights!['tips'] as List).isNotEmpty) ...[
            _buildSectionHeader(
              'Smart Tips',
              Icons.lightbulb,
              AppColors.warning,
            ),
            const SizedBox(height: 12),
            ...(_insights!['tips'] as List)
                .map<Widget>((tip) => _buildTipCard(tip, isDark)),
          ],
        ],
      ),
    );
  }

  Widget _buildGroupsTab(bool isDark) {
    return SingleChildScrollView(
      padding: _scrollPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionHeader(
            'Payment Groups',
            Icons.people,
            AppColors.info,
            onAdd: () => _showCreateGroupDialog(),
          ),
          const SizedBox(height: 12),
          
          if (_groups.isEmpty)
            _buildEmptyState(
              'No payment groups',
              'Create a group to split bills with roommates, family, or community',
              Icons.people_outline,
            )
          else
            ..._groups.map<Widget>((group) => _buildGroupCard(group, isDark)),
        ],
      ),
    );
  }

  Widget _buildSecurityTab(bool isDark) {
    return SingleChildScrollView(
      padding: _scrollPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Fraud Alerts
          _buildSectionHeader('Security Alerts', Icons.warning_amber_rounded, AppColors.error),
          const SizedBox(height: 12),
          
          if (_fraudAlerts.isEmpty)
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: AppColors.success.withAlpha(26),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  const Icon(Icons.check_circle, size: 48, color: AppColors.success),
                  const SizedBox(height: 12),
                  const Text(
                    'All Clear!',
                    style: TextStyle(fontWeight: FontWeight.bold, color: AppColors.success),
                  ),
                  Text(
                    'No security issues detected',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                    ),
                  ),
                ],
              ),
            )
          else
            ..._fraudAlerts.map<Widget>((alert) => _buildFraudAlertCard(alert, isDark)),

          const SizedBox(height: 24),

          // Trusted Beneficiaries
          _buildSectionHeader(
            'Trusted Beneficiaries',
            Icons.star,
            AppColors.warning,
            onAdd: () => _showAddBeneficiaryDialog(),
          ),
          const SizedBox(height: 12),
          
          if (_beneficiaries.isEmpty)
            Text(
              'Add trusted meter numbers to avoid fraud alerts',
              style: TextStyle(
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _beneficiaries
                  .map<Widget>(
                    (b) => Chip(
                      avatar: const Icon(Icons.star, size: 16, color: AppColors.warning),
                      label: Text(b['nickname'] ?? b['meter_number']),
                      deleteIcon: const Icon(Icons.close, size: 16),
                      onDeleted: () => _removeBeneficiary(b['id']),
                    ),
                  )
                  .toList(),
            ),

          const SizedBox(height: 24),

          // Security Settings
          _buildSectionHeader('Security Settings', Icons.security, AppColors.primary),
          const SizedBox(height: 12),
          _buildSecuritySettingsCard(isDark),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => _showEditSecuritySettingsDialog(),
              icon: const Icon(Icons.edit),
              label: const Text('Edit security limits'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInsightsTab(bool isDark) {
    if (_insights == null) {
      return Center(
        child: Text(
          'No insights available yet',
          style: TextStyle(
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
          ),
        ),
      );
    }

    final summary = _insights!['summary'] as Map<String, dynamic>? ?? {};
    final byProvider = _insights!['by_provider'] as Map<String, dynamic>? ?? {};
    final lowBalanceMeters = _insights!['low_balance_meters'] as List? ?? [];

    return SingleChildScrollView(
      padding: _scrollPadding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Quick Stats
          _buildSectionHeader('Quick Stats', Icons.analytics, AppColors.primary),
          const SizedBox(height: 12),
          _buildQuickStatsCard(summary, isDark),

          const SizedBox(height: 24),

          // Spending by Provider
          if (byProvider.isNotEmpty) ...[
            _buildSectionHeader('By Provider', Icons.pie_chart, AppColors.secondary),
            const SizedBox(height: 12),
            ...byProvider.entries
                .map<Widget>((e) => _buildProviderStatCard(e.key, e.value, isDark)),
          ],

          const SizedBox(height: 24),

          // Low Balance Meters
          if (lowBalanceMeters.isNotEmpty) ...[
            _buildSectionHeader('Low Balance Meters', Icons.warning_amber_rounded, AppColors.warning),
            const SizedBox(height: 12),
            ...lowBalanceMeters
                .map<Widget>((m) => _buildLowBalanceMeterCard(m, isDark)),
          ],
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title, IconData icon, Color color, {VoidCallback? onAdd}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 8),
            Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        if (onAdd != null)
          IconButton(
            icon: const Icon(Icons.add_circle_outline),
            color: AppColors.primary,
            onPressed: onAdd,
          ),
      ],
    );
  }

  Widget _buildEmptyState(String title, String subtitle, IconData icon) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(
            icon,
            size: 48,
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAutoPayRuleCard(Map<String, dynamic> rule, bool isDark) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: rule['is_active'] == true ? AppColors.success : Colors.grey,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rule['rule_name'] ?? 'Auto-Pay Rule',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  '${rule['meter_number']} • Pay MWK ${NumberFormat('#,###').format(rule['payment_amount'] ?? 0)} when balance < ${rule['balance_threshold']} units',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: AppColors.error),
            onPressed: () => _deleteRule(rule['id']?.toString()),
          ),
          Switch(
            value: rule['is_active'] == true,
            onChanged: (_) => _toggleRule(rule['id']?.toString()),
            activeThumbColor: AppColors.primary,
          ),
        ],
      ),
    );
  }

  Widget _buildSpendingCards(bool isDark) {
    final summary = _insights?['summary'] as Map<String, dynamic>? ?? {};
    final changePercentage = summary['change_percentage'] ?? 0.0;

    return Row(
      children: [
        Expanded(
          child: _buildStatCard(
            'This Month',
            'MWK ${NumberFormat('#,###').format(summary['this_month_total'] ?? 0)}',
            AppColors.primary,
            isDark,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildStatCard(
            'Change',
            '${changePercentage > 0 ? '+' : ''}${changePercentage.toStringAsFixed(1)}%',
            changePercentage > 0 ? AppColors.error : AppColors.success,
            isDark,
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard(String label, String value, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTipCard(dynamic tip, bool isDark) {
    final type = tip['type'] ?? 'info';
    final color = type == 'warning' ? AppColors.warning : type == 'success' ? AppColors.success : AppColors.error;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withAlpha(26),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            type == 'success' ? Icons.trending_down : Icons.warning_amber_rounded,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  tip['title'] ?? '',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  tip['description'] ?? '',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGroupCard(Map<String, dynamic> group, bool isDark) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                group['name'] ?? 'Group',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.success.withAlpha(26),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Active',
                  style: TextStyle(fontSize: 10, color: AppColors.success),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            '${group['group_type']} • ${(group['members'] as List?)?.length ?? 0} members • ${group['split_method']} split',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
          if (group['description'] != null) ...[
            const SizedBox(height: 8),
            Text(
              group['description'],
              style: TextStyle(
                fontSize: 12,
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
          ],
          if ((group['members'] as List?)?.isNotEmpty ?? false) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: (group['members'] as List)
                  .map<Widget>((m) => _buildMemberChip(m, isDark))
                  .toList(),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            alignment: WrapAlignment.end,
            children: [
              TextButton.icon(
                onPressed: () => _showAddMemberDialog(group),
                icon: const Icon(Icons.person_add, size: 18),
                label: const Text('Add member'),
                style: TextButton.styleFrom(foregroundColor: AppColors.info),
              ),
              TextButton.icon(
                onPressed: () => _showAddGroupMeterDialog(group),
                icon: const Icon(Icons.electric_meter, size: 18),
                label: const Text('Add meter'),
                style: TextButton.styleFrom(foregroundColor: AppColors.info),
              ),
              TextButton.icon(
                onPressed: () => _showCreateSplitBillDialog(group),
                icon: const Icon(Icons.receipt_long, size: 18),
                label: const Text('Split bill'),
                style: TextButton.styleFrom(foregroundColor: AppColors.success),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMemberChip(Map<String, dynamic> member, bool isDark) {
    final isAdmin = member['is_admin'] == true;
    final name = (member['name']?.toString().isNotEmpty ?? false)
        ? member['name'].toString()
        : (member['phone']?.toString() ?? 'Member');
    final share = member['share_percentage'];
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isAdmin ? Icons.shield : Icons.person,
            size: 14,
            color: isAdmin ? AppColors.primary : AppColors.info,
          ),
          const SizedBox(width: 4),
          Text(name, style: const TextStyle(fontSize: 12)),
          if (share != null)
            Text(
              '  ${share}%',
              style: TextStyle(
                fontSize: 11,
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildFraudAlertCard(Map<String, dynamic> alert, bool isDark) {
    final riskLevel = alert['risk_level'] ?? 'medium';
    Color color;
    switch (riskLevel) {
      case 'high':
      case 'critical':
        color = AppColors.error;
        break;
      case 'medium':
        color = AppColors.warning;
        break;
      default:
        color = Colors.yellow.shade700;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withAlpha(26),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withAlpha(77)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                (alert['alert_type'] ?? '').toString().toUpperCase().replaceAll('_', ' '),
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: color,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  riskLevel.toUpperCase(),
                  style: const TextStyle(fontSize: 10, color: Colors.white),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            alert['description'] ?? '',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecuritySettingsCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: Column(
        children: [
          _buildSettingRow(
            'Confirm transactions above',
            'MWK ${NumberFormat('#,###').format(_securitySettings['require_confirmation_above'] ?? 50000)}',
            isDark,
          ),
          const Divider(),
          _buildSettingRow(
            'Daily transaction limit',
            '${_securitySettings['max_daily_transactions'] ?? 10} transactions',
            isDark,
          ),
          const Divider(),
          _buildSettingRow(
            'Daily spending limit',
            'MWK ${NumberFormat('#,###').format(_securitySettings['max_daily_amount'] ?? 500000)}',
            isDark,
          ),
        ],
      ),
    );
  }

  Widget _buildSettingRow(String label, String value, bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            value,
            textAlign: TextAlign.end,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickStatsCard(Map<String, dynamic> summary, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: Column(
        children: [
          _buildSettingRow('Total Spent (All Time)', 'MWK ${NumberFormat('#,###').format(summary['total_spent_all_time'] ?? 0)}', isDark),
          const Divider(),
          _buildSettingRow('Average Transaction', 'MWK ${NumberFormat('#,###').format(summary['average_transaction'] ?? 0)}', isDark),
          const Divider(),
          _buildSettingRow('Total Transactions', '${summary['transaction_count'] ?? 0}', isDark),
        ],
      ),
    );
  }

  Widget _buildProviderStatCard(String provider, dynamic data, bool isDark) {
    final isElectricity = provider.toLowerCase().contains('escom');
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: (isElectricity ? AppColors.electricity : AppColors.water).withAlpha(26),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              isElectricity ? Icons.bolt : Icons.water_drop,
              color: isElectricity ? AppColors.electricity : AppColors.water,
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              provider,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'MWK ${NumberFormat('#,###').format(data['total'] ?? 0)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                '${data['count'] ?? 0} payments',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLowBalanceMeterCard(dynamic meter, bool isDark) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.warning.withAlpha(26),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  meter['meter_number'] ?? '',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  meter['provider_code'] ?? '',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '${(meter['balance_units'] ?? 0).toStringAsFixed(1)} units',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.warning,
                ),
              ),
              Text(
                '~${meter['estimated_days_remaining'] ?? "?"} days',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.error : null,
      ),
    );
  }

  void _showAddAutoPayRuleDialog() {
    final ruleNameController = TextEditingController();
    final meterController = TextEditingController();
    final thresholdController = TextEditingController(text: '50');
    final amountController = TextEditingController(text: '5000');
    var providerCode = 'ESCOM';
    var saving = false;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Create Auto-Pay Rule'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: ruleNameController,
                  decoration: const InputDecoration(
                    labelText: 'Rule name',
                    hintText: 'Home electricity',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: meterController,
                  decoration: const InputDecoration(labelText: 'Meter number'),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: providerCode,
                  decoration: const InputDecoration(labelText: 'Provider'),
                  items: const [
                    DropdownMenuItem(value: 'ESCOM', child: Text('ESCOM (Electricity)')),
                    DropdownMenuItem(value: 'LLWB', child: Text('Lilongwe Water Board')),
                  ],
                  onChanged: saving
                      ? null
                      : (v) => setDialogState(() => providerCode = v ?? 'ESCOM'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: thresholdController,
                  decoration: const InputDecoration(
                    labelText: 'When balance below (units)',
                  ),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: amountController,
                  decoration: const InputDecoration(
                    labelText: 'Pay amount (MWK)',
                  ),
                  keyboardType: TextInputType.number,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final name = ruleNameController.text.trim();
                      final meter = meterController.text.trim();
                      final threshold =
                          double.tryParse(thresholdController.text.trim());
                      final amount =
                          double.tryParse(amountController.text.trim());
                      if (name.isEmpty || meter.isEmpty) {
                        _showSnack('Enter a rule name and meter number',
                            isError: true);
                        return;
                      }
                      if (threshold == null || amount == null) {
                        _showSnack('Enter valid threshold and amount',
                            isError: true);
                        return;
                      }
                      setDialogState(() => saving = true);
                      final result = await ApiService.createAutoPayRule(
                        meterNumber: meter,
                        providerCode: providerCode,
                        ruleName: name,
                        paymentAmount: amount,
                        balanceThreshold: threshold,
                      );
                      if (!dialogContext.mounted) return;
                      Navigator.pop(dialogContext);
                      if (result['success'] == true || result['rule'] != null) {
                        _showSnack('Auto-pay rule created');
                        _loadData();
                      } else {
                        _showSnack(
                          result['error']?.toString() ?? 'Failed to create rule',
                          isError: true,
                        );
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  void _showCreateGroupDialog() {
    final nameController = TextEditingController();
    final descriptionController = TextEditingController();
    var groupType = 'household';
    var splitMethod = 'equal';
    var saving = false;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Create Payment Group'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'Group name'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: groupType,
                  decoration: const InputDecoration(labelText: 'Group type'),
                  items: const [
                    DropdownMenuItem(value: 'household', child: Text('Household')),
                    DropdownMenuItem(value: 'roommates', child: Text('Roommates')),
                    DropdownMenuItem(value: 'community', child: Text('Community')),
                    DropdownMenuItem(value: 'business', child: Text('Business')),
                  ],
                  onChanged: saving
                      ? null
                      : (v) => setDialogState(() => groupType = v ?? 'household'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: splitMethod,
                  decoration: const InputDecoration(labelText: 'Split method'),
                  items: const [
                    DropdownMenuItem(value: 'equal', child: Text('Split equally')),
                    DropdownMenuItem(
                      value: 'percentage',
                      child: Text('By percentage'),
                    ),
                  ],
                  onChanged: saving
                      ? null
                      : (v) => setDialogState(() => splitMethod = v ?? 'equal'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: descriptionController,
                  decoration: const InputDecoration(
                    labelText: 'Description (optional)',
                  ),
                  maxLines: 2,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final name = nameController.text.trim();
                      if (name.isEmpty) {
                        _showSnack('Enter a group name', isError: true);
                        return;
                      }
                      setDialogState(() => saving = true);
                      final result = await ApiService.createPaymentGroup(
                        name: name,
                        groupType: groupType,
                        splitMethod: splitMethod,
                        description: descriptionController.text.trim().isEmpty
                            ? null
                            : descriptionController.text.trim(),
                      );
                      if (!dialogContext.mounted) return;
                      Navigator.pop(dialogContext);
                      if (result['success'] == true || result['group'] != null) {
                        _showSnack('Payment group created');
                        _loadData();
                      } else {
                        _showSnack(
                          result['error']?.toString() ?? 'Failed to create group',
                          isError: true,
                        );
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddMemberDialog(Map<String, dynamic> group) {
    final nameController = TextEditingController();
    final phoneController = TextEditingController();
    final shareController = TextEditingController();
    final needsShare = group['split_method'] == 'percentage';
    var saving = false;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Add member to ${group['name'] ?? 'group'}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  enabled: !saving,
                  decoration: const InputDecoration(labelText: 'Full name'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: phoneController,
                  enabled: !saving,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone number',
                    hintText: '+265...',
                  ),
                ),
                if (needsShare) ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: shareController,
                    enabled: !saving,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Share percentage',
                      suffixText: '%',
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final name = nameController.text.trim();
                      final phone = phoneController.text.trim();
                      if (name.isEmpty) {
                        _showSnack('Enter a name', isError: true);
                        return;
                      }
                      if (phone.isEmpty) {
                        _showSnack('Enter a phone number', isError: true);
                        return;
                      }
                      double? share;
                      if (needsShare) {
                        share = double.tryParse(shareController.text.trim());
                        if (share == null) {
                          _showSnack(
                            'Enter a valid share percentage',
                            isError: true,
                          );
                          return;
                        }
                      }
                      setDialogState(() => saving = true);
                      final result = await ApiService.addGroupMember(
                        groupId: group['id']?.toString() ?? '',
                        name: name,
                        phone: phone,
                        sharePercentage: share,
                      );
                      if (!dialogContext.mounted) return;
                      Navigator.pop(dialogContext);
                      if (result['success'] == true ||
                          result['member'] != null) {
                        _showSnack('Member added');
                        _loadData();
                      } else {
                        _showSnack(
                          result['error']?.toString() ?? 'Failed to add member',
                          isError: true,
                        );
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddGroupMeterDialog(Map<String, dynamic> group) {
    final nameController = TextEditingController();
    final meterController = TextEditingController();
    var providerCode = 'ESCOM';
    var saving = false;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Add meter to ${group['name'] ?? 'group'}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  enabled: !saving,
                  decoration: const InputDecoration(
                    labelText: 'Label',
                    hintText: 'Home, Office…',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: meterController,
                  enabled: !saving,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Meter number'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: providerCode,
                  decoration: const InputDecoration(labelText: 'Provider'),
                  items: const [
                    DropdownMenuItem(value: 'ESCOM', child: Text('ESCOM')),
                    DropdownMenuItem(
                      value: 'LLWB',
                      child: Text('Lilongwe Water Board'),
                    ),
                    DropdownMenuItem(
                      value: 'BWB',
                      child: Text('Blantyre Water Board'),
                    ),
                  ],
                  onChanged: saving
                      ? null
                      : (v) =>
                          setDialogState(() => providerCode = v ?? 'ESCOM'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final meter = meterController.text.trim();
                      if (meter.isEmpty) {
                        _showSnack('Enter a meter number', isError: true);
                        return;
                      }
                      final label = nameController.text.trim();
                      setDialogState(() => saving = true);
                      final result = await ApiService.addGroupMeter(
                        groupId: group['id']?.toString() ?? '',
                        meterNumber: meter,
                        providerCode: providerCode,
                        name: label.isEmpty ? meter : label,
                      );
                      if (!dialogContext.mounted) return;
                      Navigator.pop(dialogContext);
                      if (result['success'] == true ||
                          result['meter'] != null) {
                        _showSnack('Meter added to group');
                        _loadData();
                      } else {
                        _showSnack(
                          result['error']?.toString() ?? 'Failed to add meter',
                          isError: true,
                        );
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  void _showCreateSplitBillDialog(Map<String, dynamic> group) {
    final meterController = TextEditingController();
    final amountController = TextEditingController();
    final dueDateController = TextEditingController();
    var providerCode = 'ESCOM';
    var saving = false;
    final memberCount = (group['members'] as List?)?.length ?? 0;
    final splitMethod = group['split_method'] ?? 'equal';

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Split bill • ${group['name'] ?? 'group'}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Split across $memberCount member${memberCount == 1 ? '' : 's'} using $splitMethod split.',
                  style: const TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: meterController,
                  enabled: !saving,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Meter number'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: providerCode,
                  decoration: const InputDecoration(labelText: 'Provider'),
                  items: const [
                    DropdownMenuItem(value: 'ESCOM', child: Text('ESCOM')),
                    DropdownMenuItem(
                      value: 'LLWB',
                      child: Text('Lilongwe Water Board'),
                    ),
                    DropdownMenuItem(
                      value: 'BWB',
                      child: Text('Blantyre Water Board'),
                    ),
                  ],
                  onChanged: saving
                      ? null
                      : (v) =>
                          setDialogState(() => providerCode = v ?? 'ESCOM'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: amountController,
                  enabled: !saving,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Total amount',
                    prefixText: 'MWK ',
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: dueDateController,
                  enabled: !saving,
                  readOnly: true,
                  decoration: const InputDecoration(
                    labelText: 'Due date (optional)',
                    hintText: 'Tap to pick',
                  ),
                  onTap: saving
                      ? null
                      : () async {
                          final now = DateTime.now();
                          final picked = await showDatePicker(
                            context: dialogContext,
                            initialDate: now,
                            firstDate: now,
                            lastDate: now.add(const Duration(days: 365)),
                          );
                          if (picked != null) {
                            dueDateController.text =
                                picked.toIso8601String().split('T').first;
                          }
                        },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final meter = meterController.text.trim();
                      final amount = double.tryParse(
                        amountController.text.trim(),
                      );
                      if (meter.isEmpty) {
                        _showSnack('Enter a meter number', isError: true);
                        return;
                      }
                      if (amount == null || amount <= 0) {
                        _showSnack('Enter a valid amount', isError: true);
                        return;
                      }
                      setDialogState(() => saving = true);
                      final result = await ApiService.createGroupContribution(
                        groupId: group['id']?.toString() ?? '',
                        meterNumber: meter,
                        providerCode: providerCode,
                        totalAmount: amount,
                        dueDate: dueDateController.text.trim().isEmpty
                            ? null
                            : dueDateController.text.trim(),
                      );
                      if (!dialogContext.mounted) return;
                      Navigator.pop(dialogContext);
                      if (result['success'] == true ||
                          result['contribution'] != null) {
                        _showSnack('Split bill created');
                        _loadData();
                      } else {
                        _showSnack(
                          result['error']?.toString() ??
                              'Failed to create split bill',
                          isError: true,
                        );
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddBeneficiaryDialog() {
    final meterController = TextEditingController();
    final nicknameController = TextEditingController();
    var providerCode = 'ESCOM';
    var saving = false;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Add Trusted Beneficiary'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nicknameController,
                decoration: const InputDecoration(
                  labelText: 'Nickname',
                  hintText: 'Home, Office…',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: meterController,
                decoration: const InputDecoration(labelText: 'Meter number'),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: providerCode,
                decoration: const InputDecoration(labelText: 'Provider'),
                items: const [
                  DropdownMenuItem(value: 'ESCOM', child: Text('ESCOM')),
                  DropdownMenuItem(value: 'LLWB', child: Text('Lilongwe Water Board')),
                ],
                onChanged: saving
                    ? null
                    : (v) => setDialogState(() => providerCode = v ?? 'ESCOM'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final meter = meterController.text.trim();
                      final nickname = nicknameController.text.trim();
                      if (meter.isEmpty || nickname.isEmpty) {
                        _showSnack('Enter nickname and meter number', isError: true);
                        return;
                      }
                      setDialogState(() => saving = true);
                      final result = await ApiService.addTrustedBeneficiary(
                        meter,
                        providerCode,
                        nickname,
                      );
                      if (!dialogContext.mounted) return;
                      Navigator.pop(dialogContext);
                      if (result['success'] == true ||
                          result['beneficiary'] != null) {
                        _showSnack('Beneficiary added');
                        _loadData();
                      } else {
                        _showSnack(
                          result['error']?.toString() ??
                              'Failed to add beneficiary',
                          isError: true,
                        );
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  void _showEditSecuritySettingsDialog() {
    final confirmController = TextEditingController(
      text: '${_securitySettings['require_confirmation_above'] ?? 50000}',
    );
    final txCountController = TextEditingController(
      text: '${_securitySettings['max_daily_transactions'] ?? 10}',
    );
    final dailyAmountController = TextEditingController(
      text: '${_securitySettings['max_daily_amount'] ?? 500000}',
    );
    var saving = false;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Security limits'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: confirmController,
                  decoration: const InputDecoration(
                    labelText: 'Confirm transactions above (MWK)',
                  ),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: txCountController,
                  decoration: const InputDecoration(
                    labelText: 'Max transactions per day',
                  ),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: dailyAmountController,
                  decoration: const InputDecoration(
                    labelText: 'Max daily spending (MWK)',
                  ),
                  keyboardType: TextInputType.number,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final confirm =
                          double.tryParse(confirmController.text.trim());
                      final txCount =
                          int.tryParse(txCountController.text.trim());
                      final daily =
                          double.tryParse(dailyAmountController.text.trim());
                      if (confirm == null || txCount == null || daily == null) {
                        _showSnack('Enter valid numbers', isError: true);
                        return;
                      }
                      setDialogState(() => saving = true);
                      final result = await ApiService.updateSecuritySettings(
                        requireConfirmationAbove: confirm,
                        maxDailyTransactions: txCount,
                        maxDailyAmount: daily,
                      );
                      if (!dialogContext.mounted) return;
                      Navigator.pop(dialogContext);
                      if (result['success'] == true) {
                        _showSnack('Security settings updated');
                        _loadData();
                      } else {
                        _showSnack(
                          result['error']?.toString() ??
                              'Failed to update settings',
                          isError: true,
                        );
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _toggleRule(String? ruleId) async {
    if (ruleId == null) return;
    await ApiService.toggleAutoPayRule(ruleId);
    _loadData();
  }

  Future<void> _deleteRule(String? ruleId) async {
    if (ruleId == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete rule?'),
        content: const Text('This auto-pay rule will be removed permanently.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final result = await ApiService.deleteAutoPayRule(ruleId);
    if (result['success'] == true) {
      _showSnack('Rule deleted');
      _loadData();
    } else {
      _showSnack('Failed to delete rule', isError: true);
    }
  }

  Future<void> _removeBeneficiary(String id) async {
    await ApiService.removeTrustedBeneficiary(id);
    _loadData();
  }
}
