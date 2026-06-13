import 'dart:async';
import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../utils/theme.dart';
import '../utils/balance_estimate.dart';

class MonitoringTab extends StatefulWidget {
  const MonitoringTab({super.key});

  @override
  State<MonitoringTab> createState() => _MonitoringTabState();
}

class _MeterOption {
  final String meterNumber;
  final String providerCode;
  final String label;

  const _MeterOption({
    required this.meterNumber,
    required this.providerCode,
    required this.label,
  });

  String get key => '${meterNumber}_$providerCode';
}

class _MonitoringTabState extends State<MonitoringTab> {
  Map<String, dynamic>? _dashboard;
  List<_MeterOption> _meterOptions = [];
  bool _loading = true;
  bool _selectingMeter = false;
  Map<String, dynamic>? _selectedMeter;
  String? _selectedMeterKey;
  String _historyPeriod = 'week';
  Map<String, dynamic>? _meterHistory;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _loadInitialData();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  void _startRefreshTimer() {
    _refreshTimer?.cancel();
    if (_selectedMeter == null) return;
    _refreshTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
      if (!mounted || _selectedMeter == null) return;
      final dashboard = await ApiService.getMonitoringDashboard();
      if (!mounted) return;
      final meterNumber = _selectedMeter!['meter_number'];
      final providerCode = _selectedMeter!['provider_code'];
      Map<String, dynamic>? updated;
      for (final m in List<Map<String, dynamic>>.from(dashboard['meters'] ?? [])) {
        if (m['meter_number'] == meterNumber && m['provider_code'] == providerCode) {
          updated = m;
          break;
        }
      }
      setState(() {
        _dashboard = dashboard;
        if (updated != null) _selectedMeter = updated;
      });
      await _loadMeterHistory();
    });
  }

  Future<void> _loadInitialData() async {
    setState(() => _loading = true);
    final results = await Future.wait([
      ApiService.getMonitoringDashboard(),
      ApiService.getSavedAccounts(),
      ApiService.getProviders(),
    ]);

    if (!mounted) return;

    final dashboard = results[0] as Map<String, dynamic>;
    final accounts = results[1] as List<SavedAccount>;
    final providers = results[2] as List<Provider>;

    setState(() {
      _dashboard = dashboard;
      _meterOptions = _buildMeterOptions(
        accounts,
        providers,
        List<Map<String, dynamic>>.from(dashboard['meters'] ?? []),
      );
      _loading = false;
    });
  }

  List<_MeterOption> _buildMeterOptions(
    List<SavedAccount> accounts,
    List<Provider> providers,
    List<Map<String, dynamic>> monitoredMeters,
  ) {
    final utilityCodes = providers
        .where((p) => p.type == 'electricity' || p.type == 'water')
        .map((p) => p.code)
        .toSet();

    final options = <String, _MeterOption>{};

    void add(String meterNumber, String providerCode, String label) {
      if (meterNumber.isEmpty || !utilityCodes.contains(providerCode)) return;
      final key = '${meterNumber}_$providerCode';
      options[key] = _MeterOption(
        meterNumber: meterNumber,
        providerCode: providerCode,
        label: label,
      );
    }

    for (final account in accounts) {
      add(
        account.accountNumber,
        account.providerCode,
        account.nickname ?? account.accountNumber,
      );
    }

    for (final meter in monitoredMeters) {
      add(
        meter['meter_number']?.toString() ?? '',
        meter['provider_code']?.toString() ?? '',
        meter['meter_number']?.toString() ?? '',
      );
    }

    final list = options.values.toList()
      ..sort((a, b) => a.label.compareTo(b.label));
    return list;
  }

  Map<String, dynamic> _computeStatistics(Map<String, dynamic>? historyData) {
    final readings = List<Map<String, dynamic>>.from(historyData?['history'] ?? []);
    final totalUnits = readings.fold<double>(
      0,
      (sum, r) => sum + ((r['units_used'] as num?)?.toDouble() ?? 0),
    );
    final days = _historyPeriod == 'week'
        ? 7
        : _historyPeriod == 'month'
            ? 30
            : 365;
    return {
      'total_units_consumed': totalUnits,
      'average_daily_usage': days > 0 ? totalUnits / days : 0,
      'reading_count': readings.length,
    };
  }

  Future<void> _loadMeterHistory() async {
    if (_selectedMeter == null) return;
    final history = await ApiService.getMeterHistory(
      _selectedMeter!['meter_number'],
      _selectedMeter!['provider_code'],
      _historyPeriod,
    );
    if (mounted) {
      setState(() {
        _meterHistory = {
          ...history,
          'statistics': _computeStatistics(history),
        };
      });
    }
  }

  Future<void> _onMeterSelected(String? key) async {
    if (key == null || key.isEmpty) {
      _refreshTimer?.cancel();
      setState(() {
        _selectedMeterKey = null;
        _selectedMeter = null;
        _meterHistory = null;
      });
      return;
    }

    final option = _meterOptions.firstWhere((m) => m.key == key);
    setState(() {
      _selectingMeter = true;
      _selectedMeterKey = key;
    });

    try {
      final monitored = List<Map<String, dynamic>>.from(_dashboard?['meters'] ?? []);
      final alreadyMonitored = monitored.any(
        (m) =>
            m['meter_number'] == option.meterNumber &&
            m['provider_code'] == option.providerCode,
      );

      Map<String, dynamic> dashboard = _dashboard ?? {};
      if (!alreadyMonitored) {
        await ApiService.addMeterForMonitoring(
          option.meterNumber,
          option.providerCode,
        );
        dashboard = await ApiService.getMonitoringDashboard();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Meter added for monitoring')),
          );
        }
      }

      Map<String, dynamic>? meter;
      for (final m in List<Map<String, dynamic>>.from(dashboard['meters'] ?? [])) {
        if (m['meter_number'] == option.meterNumber &&
            m['provider_code'] == option.providerCode) {
          meter = m;
          break;
        }
      }
      meter ??= {
        'meter_number': option.meterNumber,
        'provider_code': option.providerCode,
      };

      await ApiService.syncMeterLive(
        option.meterNumber,
        option.providerCode,
        force: true,
      );
      dashboard = await ApiService.getMonitoringDashboard();

      for (final m in List<Map<String, dynamic>>.from(dashboard['meters'] ?? [])) {
        if (m['meter_number'] == option.meterNumber &&
            m['provider_code'] == option.providerCode) {
          meter = m;
          break;
        }
      }

      final accounts = await ApiService.getSavedAccounts();
      final providers = await ApiService.getProviders();

      setState(() {
        _dashboard = dashboard;
        _selectedMeter = meter;
        _meterOptions = _buildMeterOptions(
          accounts,
          providers,
          List<Map<String, dynamic>>.from(dashboard['meters'] ?? []),
        );
      });
      await _loadMeterHistory();
      _startRefreshTimer();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not start monitoring this meter')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _selectingMeter = false);
      }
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
        title: const Text('Real-Time Monitoring'),
      ),
      body: RefreshIndicator(
        onRefresh: _loadInitialData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Choose a meter to track usage, balance, and alerts',
                style: TextStyle(
                  fontSize: 14,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
              const SizedBox(height: 16),
              _buildMeterSelector(isDark),
              const SizedBox(height: 24),
              _buildSummaryCards(isDark),
              const SizedBox(height: 24),
              if (_selectedMeter != null) ...[
                _buildSelectedMeterHeader(isDark),
                const SizedBox(height: 16),
                _buildUsageStats(isDark),
                const SizedBox(height: 24),
                _buildAlerts(isDark),
              ] else
                _buildEmptySelection(isDark),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMeterSelector(bool isDark) {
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
          const Text(
            'Meter to monitor',
            style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _selectedMeterKey,
            isExpanded: true,
            decoration: InputDecoration(
              hintText: _meterOptions.isEmpty
                  ? 'No meters — save one when buying a token'
                  : 'Select a meter…',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            ),
            items: [
              const DropdownMenuItem<String>(
                value: null,
                child: Text('Select a meter…'),
              ),
              ..._meterOptions.map(
                (m) => DropdownMenuItem<String>(
                  value: m.key,
                  child: Text('${m.label} (${m.providerCode})'),
                ),
              ),
            ],
            onChanged: _selectingMeter ? null : _onMeterSelected,
          ),
          if (_selectingMeter)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Setting up monitoring…',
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

  Widget _buildEmptySelection(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(32),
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
            Text(
              'Select a meter above to view usage and alerts',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSelectedMeterHeader(bool isDark) {
    final isElectricity =
        (_selectedMeter?['provider_code'] ?? '').toLowerCase().contains('escom');
    final unit = unitLabelForProvider(_selectedMeter?['provider_code']?.toString());
    final effectiveBalance = effectiveBalanceFromMeter(_selectedMeter);
    final estimate = _selectedMeter?['balance_estimate'] as Map<String, dynamic>?;
    final balanceSource = _selectedMeter?['balance_source']?.toString();
    final needsRecharge = estimate?['needs_recharge'] == true;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primary.withAlpha(77)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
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
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _selectedMeter?['meter_number'] ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                    ),
                    Text(
                      _selectedMeter?['provider_code'] ?? '',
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
                    '${effectiveBalance.toStringAsFixed(1)} $unit',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
                  ),
                  if (balanceSource == 'paychangu_live')
                    const Text(
                      'Live via PayChangu',
                      style: TextStyle(fontSize: 11, color: AppColors.success),
                    )
                  else if (balanceSource == 'estimated')
                    const Text(
                      'Estimated from usage',
                      style: TextStyle(fontSize: 11, color: AppColors.info),
                    ),
                  if (needsRecharge)
                    const Text(
                      'Top up soon',
                      style: TextStyle(fontSize: 11, color: AppColors.warning),
                    ),
                ],
              ),
            ],
          ),
          if (estimate != null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 12,
              runSpacing: 8,
              children: [
                _buildEstimateChip(
                  'Last check-in',
                  '${(estimate['last_check_in_balance'] as num?)?.toStringAsFixed(1) ?? '0'} $unit',
                  isDark,
                ),
                _buildEstimateChip(
                  'Days since',
                  '${estimate['days_since_check_in'] ?? 0}',
                  isDark,
                ),
                _buildEstimateChip(
                  'Bought since',
                  '${(estimate['tokens_bought_since_check_in'] as num?)?.toStringAsFixed(1) ?? '0'} $unit',
                  isDark,
                ),
                _buildEstimateChip(
                  'Est. days left',
                  '${estimate['estimated_days_remaining'] ?? '—'}',
                  isDark,
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _showPhysicalCheckInDialog,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Update physical reading'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEstimateChip(String label, String value, bool isDark) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.primary.withAlpha(13),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
        ],
      ),
    );
  }

  Widget _buildSummaryCards(bool isDark) {
    final summary = _dashboard?['summary'] ?? {};

    return Row(
      children: [
        Expanded(
          child: _buildStatCard(
            'Monitored',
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
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Usage Statistics',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ['week', 'month', 'year'].map((period) {
              final isActive = _historyPeriod == period;
              return GestureDetector(
                onTap: () {
                  setState(() => _historyPeriod = period);
                  _loadMeterHistory();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: isActive ? AppColors.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isActive
                          ? AppColors.primary
                          : (isDark ? AppColors.borderDark : AppColors.borderLight),
                    ),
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
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color),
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

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Alerts',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            TextButton(
              onPressed: _showCreateAlertDialog,
              child: const Text('Add Alert'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (alerts.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? AppColors.cardDark : AppColors.cardLight,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isDark ? AppColors.borderDark : AppColors.borderLight,
              ),
            ),
            child: Text(
              'No alerts configured for this meter',
              style: TextStyle(
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
          )
        else
          ...alerts.map<Widget>((alert) {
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
          }),
      ],
    );
  }

  void _showPhysicalCheckInDialog() {
    if (_selectedMeter == null) return;

    final balanceController = TextEditingController();
    final dateController = TextEditingController();
    var useLiveBalance = false;
    Map<String, dynamic>? prefill;
    var loadingPrefill = true;

    Future<void> loadPrefill(StateSetter setDialogState) async {
      setDialogState(() => loadingPrefill = true);
      final result = await ApiService.getCheckInPrefill(
        _selectedMeter!['meter_number'],
        _selectedMeter!['provider_code'],
      );
      if (!mounted) return;
      setDialogState(() {
        prefill = result;
        loadingPrefill = false;
        if (result['paychangu_available'] == true &&
            result['paychangu_balance_units'] != null) {
          balanceController.text =
              (result['paychangu_balance_units'] as num).toString();
        }
      });
    }

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          if (loadingPrefill && prefill == null) {
            loadPrefill(setDialogState);
          }

          final unit = unitLabelForProvider(_selectedMeter?['provider_code']?.toString());
          final paychanguAvailable = prefill?['paychangu_available'] == true;
          final paychanguBalance = (prefill?['paychangu_balance_units'] as num?)?.toDouble();

          return AlertDialog(
            title: const Text('Physical meter check-in'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Enter your meter reading or use PayChangu live balance when available.',
                    style: TextStyle(
                      fontSize: 13,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                  ),
                  if (loadingPrefill) ...[
                    const SizedBox(height: 12),
                    const Row(
                      children: [
                        SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: 8),
                        Text('Fetching PayChangu live balance…', style: TextStyle(fontSize: 12)),
                      ],
                    ),
                  ],
                  if (paychanguAvailable && paychanguBalance != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.success.withValues(alpha: 0.25)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'PayChangu live: ${paychanguBalance.toStringAsFixed(1)} $unit',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppColors.success,
                            ),
                          ),
                          if (prefill?['customer_name'] != null)
                            Text(
                              prefill!['customer_name'].toString(),
                              style: TextStyle(
                                fontSize: 11,
                                color: Theme.of(context).brightness == Brightness.dark
                                    ? AppColors.textSecondaryDark
                                    : AppColors.textSecondaryLight,
                              ),
                            ),
                          const SizedBox(height: 8),
                          TextButton(
                            onPressed: () {
                              setDialogState(() {
                                useLiveBalance = true;
                                balanceController.text = paychanguBalance.toString();
                              });
                            },
                            child: Text(
                              useLiveBalance ? 'Using PayChangu balance' : 'Use PayChangu balance',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: balanceController,
                    enabled: !useLiveBalance,
                    decoration: InputDecoration(
                      labelText: 'Current balance ($unit)',
                    ),
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    onChanged: (_) => setDialogState(() => useLiveBalance = false),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: dateController,
                    decoration: const InputDecoration(
                      labelText: 'Check-in date (YYYY-MM-DD, optional)',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final balance = useLiveBalance
                      ? paychanguBalance
                      : double.tryParse(balanceController.text.trim());
                  if (balance == null || balance < 0) {
                    ScaffoldMessenger.of(this.context).showSnackBar(
                      const SnackBar(content: Text('Enter a valid meter balance')),
                    );
                    return;
                  }

                  final dialogContext = context;
                  final navigator = Navigator.of(dialogContext);
                  final messenger = ScaffoldMessenger.of(this.context);

                  final result = await ApiService.physicalMeterCheckIn(
                    _selectedMeter!['meter_number'],
                    _selectedMeter!['provider_code'],
                    balance,
                    checkInDate: dateController.text.trim().isEmpty
                        ? null
                        : dateController.text.trim(),
                    useLiveBalance: useLiveBalance,
                  );

                  if (result['success'] != true) {
                    if (!dialogContext.mounted) return;
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(
                          result['message']?.toString() ?? 'Failed to save check-in',
                        ),
                      ),
                    );
                    return;
                  }

                  if (!dialogContext.mounted) return;
                  navigator.pop();

                  final dashboard = await ApiService.getMonitoringDashboard();
                  if (!mounted) return;

                  Map<String, dynamic>? updated;
                  for (final m in List<Map<String, dynamic>>.from(dashboard['meters'] ?? [])) {
                    if (m['meter_number'] == _selectedMeter!['meter_number'] &&
                        m['provider_code'] == _selectedMeter!['provider_code']) {
                      updated = m;
                      break;
                    }
                  }

                  setState(() {
                    _dashboard = dashboard;
                    if (updated != null) _selectedMeter = updated;
                  });

                  final variance =
                      (result['check_in'] as Map?)?['balance_variance'] as num?;
                  final message = useLiveBalance
                      ? 'Check-in saved using PayChangu live balance'
                      : variance != null && variance.abs() > 1
                          ? 'Check-in saved and linked with PayChangu'
                          : 'Physical check-in saved';

                  messenger.showSnackBar(SnackBar(content: Text(message)));
                },
                child: const Text('Save check-in'),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showCreateAlertDialog() {
    if (_selectedMeter == null) return;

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
                initialValue: alertType,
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
                final dialogContext = context;
                final navigator = Navigator.of(dialogContext);
                final messenger = ScaffoldMessenger.of(this.context);
                await ApiService.createMeterAlert(
                  _selectedMeter!['meter_number'],
                  alertType,
                  threshold,
                );
                if (!dialogContext.mounted) return;
                navigator.pop();
                final dashboard = await ApiService.getMonitoringDashboard();
                if (!mounted) return;
                setState(() => _dashboard = dashboard);
                messenger.showSnackBar(
                  const SnackBar(content: Text('Alert created successfully')),
                );
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }
}
