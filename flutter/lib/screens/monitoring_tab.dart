import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import '../utils/theme.dart';

class MonitoringTab extends StatefulWidget {
  const MonitoringTab({super.key});

  @override
  State<MonitoringTab> createState() => _MonitoringTabState();
}

class _MonitoringTabState extends State<MonitoringTab> {
  Map<String, dynamic>? _dashboard;
  bool _loading = true;
  Map<String, dynamic>? _selectedMeter;
  String _historyPeriod = 'week';
  Map<String, dynamic>? _meterHistory;

  @override
  void initState() {
    super.initState();
    _loadDashboard();
  }

  Future<void> _loadDashboard() async {
    setState(() => _loading = true);
    final data = await ApiService.getMonitoringDashboard();
    if (mounted) {
      setState(() {
        _dashboard = data;
        _loading = false;
        if (data['meters'] != null && (data['meters'] as List).isNotEmpty) {
          _selectedMeter = data['meters'][0];
          _loadMeterHistory();
        }
      });
    }
  }

  Future<void> _loadMeterHistory() async {
    if (_selectedMeter == null) return;
    final history = await ApiService.getMeterHistory(
      _selectedMeter!['meter_number'],
      _selectedMeter!['provider_code'],
      _historyPeriod,
    );
    if (mounted) {
      setState(() => _meterHistory = history);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Real-Time Monitoring'),
      ),
      body: RefreshIndicator(
        onRefresh: _loadDashboard,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Summary Cards
              _buildSummaryCards(isDark),
              const SizedBox(height: 24),

              // Meters List
              Text(
                'Your Meters',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              _buildMetersList(isDark),
              const SizedBox(height: 24),

              // Selected Meter Details
              if (_selectedMeter != null) ...[
                Text(
                  'Usage Statistics',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                _buildUsageStats(isDark),
                const SizedBox(height: 24),

                // Alerts Section
                Text(
                  'Alerts',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                _buildAlerts(isDark),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSummaryCards(bool isDark) {
    final summary = _dashboard?['summary'] ?? {};
    
    return Row(
      children: [
        Expanded(
          child: _buildStatCard(
            'Total Meters',
            '${summary['total_meters'] ?? 0}',
            Icons.speed,
            AppColors.primary,
            isDark,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildStatCard(
            'Low Balance',
            '${summary['low_balance_count'] ?? 0}',
            Icons.warning_amber_rounded,
            AppColors.warning,
            isDark,
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon, Color color, bool isDark) {
    return Container(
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
              color: color.withAlpha(26),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: color, size: 24),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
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
          ),
        ],
      ),
    );
  }

  Widget _buildMetersList(bool isDark) {
    final meters = _dashboard?['meters'] as List? ?? [];
    
    if (meters.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: isDark ? AppColors.cardDark : AppColors.cardLight,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Center(
          child: Column(
            children: [
              Icon(
                Icons.speed_outlined,
                size: 48,
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
              const SizedBox(height: 12),
              const Text('No meters being monitored'),
              const SizedBox(height: 4),
              Text(
                'Meters will appear after your first purchase',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: meters.map<Widget>((meter) {
        final isSelected = _selectedMeter?['meter_number'] == meter['meter_number'];
        final isElectricity = (meter['provider_code'] ?? '').toLowerCase().contains('escom');
        final lowBalance = (meter['balance_units'] ?? 0) < 50;

        return GestureDetector(
          onTap: () {
            setState(() => _selectedMeter = meter);
            _loadMeterHistory();
          },
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isSelected 
                  ? AppColors.primary.withAlpha(26)
                  : (isDark ? AppColors.cardDark : AppColors.cardLight),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected ? AppColors.primary : (isDark ? AppColors.borderDark : AppColors.borderLight),
                width: isSelected ? 2 : 1,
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        meter['meter_number'] ?? '',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                        ),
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
                    Row(
                      children: [
                        if (lowBalance)
                          Icon(Icons.warning_amber_rounded, size: 16, color: AppColors.warning),
                        const SizedBox(width: 4),
                        Text(
                          '${(meter['balance_units'] ?? 0).toStringAsFixed(1)} units',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            color: lowBalance ? AppColors.warning : null,
                          ),
                        ),
                      ],
                    ),
                    if (meter['estimated_days_remaining'] != null)
                      Text(
                        '~${meter['estimated_days_remaining']} days',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildUsageStats(bool isDark) {
    final stats = _meterHistory?['statistics'] ?? {};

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
          // Period Selector
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: ['week', 'month', 'year'].map((period) {
              final isActive = _historyPeriod == period;
              return Padding(
                padding: const EdgeInsets.only(left: 8),
                child: GestureDetector(
                  onTap: () {
                    setState(() => _historyPeriod = period);
                    _loadMeterHistory();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: isActive ? AppColors.primary : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      period[0].toUpperCase() + period.substring(1),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: isActive ? Colors.white : null,
                      ),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildUsageStat(
                  'Units Consumed',
                  '${(stats['total_units_consumed'] ?? 0).toStringAsFixed(1)}',
                  AppColors.primary,
                  isDark,
                ),
              ),
              Expanded(
                child: _buildUsageStat(
                  'Daily Average',
                  '${(stats['average_daily_usage'] ?? 0).toStringAsFixed(1)}',
                  AppColors.info,
                  isDark,
                ),
              ),
              Expanded(
                child: _buildUsageStat(
                  'Readings',
                  '${stats['reading_count'] ?? 0}',
                  AppColors.secondary,
                  isDark,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUsageStat(String label, String value, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(13),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildAlerts(bool isDark) {
    final alerts = (_dashboard?['alerts'] as List? ?? [])
        .where((a) => a['meter_number'] == _selectedMeter?['meter_number'])
        .toList();

    if (alerts.isEmpty) {
      return Container(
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
            Icon(
              Icons.notifications_none,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'No alerts configured for this meter',
                style: TextStyle(
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
            ),
            TextButton(
              onPressed: () => _showCreateAlertDialog(),
              child: const Text('Add Alert'),
            ),
          ],
        ),
      );
    }

    return Column(
      children: alerts.map<Widget>((alert) {
        final isLowBalance = alert['alert_type'] == 'low_balance';
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: isDark ? AppColors.cardDark : AppColors.cardLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark ? AppColors.borderDark : AppColors.borderLight,
            ),
          ),
          child: Row(
            children: [
              Icon(
                isLowBalance ? Icons.warning_amber_rounded : Icons.trending_up,
                color: isLowBalance ? AppColors.warning : AppColors.error,
                size: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  isLowBalance ? 'Low Balance Alert' : 'High Usage Alert',
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
              ),
              Text(
                'Threshold: ${alert['threshold']}',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
            ],
          ),
        );
      }).toList(),
    );
  }

  void _showCreateAlertDialog() {
    String alertType = 'low_balance';
    double threshold = 50;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Create Alert'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                value: alertType,
                decoration: const InputDecoration(labelText: 'Alert Type'),
                items: const [
                  DropdownMenuItem(value: 'low_balance', child: Text('Low Balance')),
                  DropdownMenuItem(value: 'high_usage', child: Text('High Usage')),
                ],
                onChanged: (value) => setDialogState(() => alertType = value!),
              ),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: threshold.toString(),
                decoration: const InputDecoration(labelText: 'Threshold (units)'),
                keyboardType: TextInputType.number,
                onChanged: (value) => threshold = double.tryParse(value) ?? 50,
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
                await ApiService.createMeterAlert(
                  _selectedMeter!['meter_number'],
                  alertType,
                  threshold,
                );
                if (mounted) {
                  Navigator.pop(context);
                  _loadDashboard();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Alert created successfully')),
                  );
                }
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }
}
