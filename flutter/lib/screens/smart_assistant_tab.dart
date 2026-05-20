import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import '../utils/theme.dart';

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
        _fraudAlerts = (results[4] as List? ?? []).where((a) => a['is_resolved'] != true).toList().cast<Map<String, dynamic>>();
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
      appBar: AppBar(
        title: const Text('Smart Assistant'),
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
      body: TabBarView(
        controller: _tabController,
        children: <Widget>[
          _buildAutomationTab(isDark),
          _buildGroupsTab(isDark),
          _buildSecurityTab(isDark),
          _buildInsightsTab(isDark),
        ],
      ),
    );
  }

  Widget _buildAutomationTab(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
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
      padding: const EdgeInsets.all(16),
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
      padding: const EdgeInsets.all(16),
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
                  Icon(Icons.check_circle, size: 48, color: AppColors.success),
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
      padding: const EdgeInsets.all(16),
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
          Switch(
            value: rule['is_active'] == true,
            onChanged: (value) => _toggleRule(rule['id']),
            activeColor: AppColors.primary,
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
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
          Text(
            value,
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

  // Dialog methods
  void _showAddAutoPayRuleDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create Auto-Pay Rule'),
        content: const Text('This feature allows you to automatically pay when your meter balance is low.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Use the website to create auto-pay rules')),
              );
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _showCreateGroupDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Create Payment Group'),
        content: const Text('Create groups to split bills with roommates, family, or community members.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Use the website to create groups')),
              );
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _showAddBeneficiaryDialog() {
    final meterController = TextEditingController();
    final nicknameController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Add Trusted Beneficiary'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nicknameController,
              decoration: const InputDecoration(labelText: 'Nickname'),
            ),
            TextField(
              controller: meterController,
              decoration: const InputDecoration(labelText: 'Meter Number'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              await ApiService.addTrustedBeneficiary(
                meterController.text,
                'ESCOM',
                nicknameController.text,
              );
              _loadData();
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  void _toggleRule(String ruleId) async {
    await ApiService.toggleAutoPayRule(ruleId);
    _loadData();
  }

  void _removeBeneficiary(String id) async {
    await ApiService.removeTrustedBeneficiary(id);
    _loadData();
  }
}
