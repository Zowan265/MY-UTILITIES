import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import '../constants/accent_palettes.dart';
import '../services/api_service.dart';
import '../utils/app_error.dart';
import '../utils/theme.dart';
import '../widgets/error_states.dart';
import '../widgets/fintech_components.dart';

class InsightsTab extends StatefulWidget {
  const InsightsTab({super.key});

  @override
  State<InsightsTab> createState() => _InsightsTabState();
}

class _InsightsTabState extends State<InsightsTab> {
  Map<String, dynamic>? _insightsData;
  double _monthlyBudget = 60000;
  bool _isLoading = true;
  AppError? _error;

  @override
  void initState() {
    super.initState();
    _loadInsights();
  }

  Future<void> _loadInsights() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        ApiService.getInsightsDashboard(),
        ApiService.getMonthlyBudget(),
      ]);
      setState(() {
        _insightsData = results[0] as Map<String, dynamic>;
        _monthlyBudget = results[1] as double;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ApiException ? e.error : AppError.fromException(e);
        _isLoading = false;
      });
    }
  }

  double get _monthSpent {
    final summary = _insightsData?['summary'] as Map<String, dynamic>? ?? {};
    return (summary['this_month_total'] as num?)?.toDouble() ??
        (summary['current_month_total'] as num?)?.toDouble() ??
        (_insightsData?['total_spent_this_month'] as num?)?.toDouble() ??
        0;
  }

  int get _budgetPercent =>
      _monthlyBudget <= 0 ? 0 : (_monthSpent / _monthlyBudget * 100).round().clamp(0, 100);

  @override
  Widget build(BuildContext context) {
    final bottomPad = 96 + MediaQuery.of(context).padding.bottom;
    final brand = context.brandAccent;

    if (_isLoading) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Insights')),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Insights')),
        body: ListView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, bottomPad),
          children: [
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.55,
              child: AppErrorView(error: _error!, onRetry: _loadInsights),
            ),
          ],
        ),
      );
    }

    final summary = _insightsData?['summary'] as Map<String, dynamic>? ?? {};
    final byProvider = _insightsData?['by_provider'] as Map<String, dynamic>? ?? {};
    final byCategory = _insightsData?['by_category'] as Map<String, dynamic>? ?? {};
    final tips = List<dynamic>.from(_insightsData?['tips'] as List? ?? []);
    final trendMonths = _buildTrendData();

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Insights'),
        actions: [
          IconButton(icon: const Icon(Icons.tune), onPressed: _editBudget),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadInsights,
        color: brand.main,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Where the household money went',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 4),
              Text(
                'Electricity, water, TV — one picture of home spending.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: AppSpacing.lg),
              _buildBudgetRingCard(brand, summary),
              const SizedBox(height: AppSpacing.xl),
              const FintechSectionLabel(title: '6-Month Trend'),
              const SizedBox(height: AppSpacing.md),
              _buildTrendChart(trendMonths, brand),
              const SizedBox(height: AppSpacing.xl),
              const FintechSectionLabel(title: 'Spending by Category'),
              const SizedBox(height: AppSpacing.md),
              if (byCategory.isNotEmpty)
                _buildCategoryBreakdown(byCategory)
              else if (byProvider.isNotEmpty)
                _buildProviderPie(byProvider)
              else
                const FintechEmptyState(
                  icon: Icons.pie_chart_outline,
                  title: 'No spending data yet',
                ),
              const SizedBox(height: AppSpacing.xl),
              Row(
                children: [
                  Expanded(
                    child: FintechMetricTile(
                      label: 'Transactions',
                      value: '${summary['transaction_count'] ?? 0}',
                      icon: Icons.receipt_long,
                      color: AppColors.info,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FintechMetricTile(
                      label: 'Forecast',
                      value: (_insightsData?['prediction_next_month'] as num?)?.toStringAsFixed(0) ??
                          (summary['average_transaction'] as num?)?.toStringAsFixed(0) ??
                          '0',
                      icon: Icons.trending_up,
                      color: AppColors.success,
                      isMoney: true,
                    ),
                  ),
                ],
              ),
              if (tips.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.xl),
                const FintechSectionLabel(title: 'Tips'),
                const SizedBox(height: AppSpacing.md),
                ...tips.map<Widget>((tip) {
                  final tipType = tip['type']?.toString() ?? 'info';
                  final bannerType = switch (tipType) {
                    'warning' => FintechBannerType.warning,
                    'success' => FintechBannerType.success,
                    'danger' => FintechBannerType.error,
                    _ => FintechBannerType.info,
                  };
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: FintechBanner(
                      type: bannerType,
                      icon: _getTipIcon(tipType),
                      title: tip['title'] ?? '',
                      message: tip['description'] ?? '',
                    ),
                  );
                }),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBudgetRingCard(AccentPalette brand, Map<String, dynamic> summary) {
    final pct = _budgetPercent;
    final left = (_monthlyBudget - _monthSpent).clamp(0, _monthlyBudget);

    return FintechCard(
      accentColor: brand.main,
      child: Row(
        children: [
          SizedBox(
            width: 88,
            height: 88,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 88,
                  height: 88,
                  child: CircularProgressIndicator(
                    value: pct / 100,
                    strokeWidth: 10,
                    backgroundColor: Theme.of(context).dividerColor.withValues(alpha: 0.25),
                    color: brand.main,
                    strokeCap: StrokeCap.round,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('$pct%', style: AppTypography.jakarta(fontSize: 18, fontWeight: FontWeight.w800)),
                    Text('used', style: Theme.of(context).textTheme.labelSmall),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'THIS MONTH',
                  style: AppTypography.jakarta(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 1.2,
                    color: brand.main,
                  ),
                ),
                FintechMoneyText(
                  amount: _monthSpent.toStringAsFixed(0),
                  fontSize: 28,
                  color: brand.main,
                ),
                const SizedBox(height: 8),
                Text(
                  'MWK ${left.toStringAsFixed(0)} left of ${_monthlyBudget.toStringAsFixed(0)} budget',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                _buildComparisonItem(
                  'Last month',
                  (summary['last_month_total'] ?? 0).toStringAsFixed(0),
                  isMoney: true,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _buildTrendData() {
    final monthSpent = _monthSpent;
    final labels = ['Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul'];
    final demoValues = [31000.0, 44000.0, 38000.0, 52000.0, 41000.0, monthSpent];
    return List.generate(labels.length, (i) => {'label': labels[i], 'value': demoValues[i]});
  }

  Widget _buildTrendChart(List<Map<String, dynamic>> months, AccentPalette brand) {
    final maxVal = months.fold<double>(0, (m, e) {
      final v = (e['value'] as num).toDouble();
      return v > m ? v : m;
    });

    return FintechCard(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 16),
      child: SizedBox(
        height: 140,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: months.map((m) {
            final value = (m['value'] as num).toDouble();
            final heightPct = maxVal > 0 ? value / maxVal : 0.0;
            final isCurrent = m == months.last;
            return Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.bottomCenter,
                        child: FractionallySizedBox(
                          heightFactor: heightPct.clamp(0.08, 1.0),
                          widthFactor: 1,
                          child: Container(
                            decoration: BoxDecoration(
                              color: isCurrent
                                  ? brand.main
                                  : brand.main.withValues(alpha: 0.25),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      m['label'] as String,
                      style: AppTypography.jakarta(
                        fontSize: 10,
                        fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
                        color: isCurrent
                            ? Theme.of(context).colorScheme.onSurface
                            : Theme.of(context).textTheme.bodySmall?.color,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildCategoryBreakdown(Map<String, dynamic> byCategory) {
    double categoryAmount(dynamic value) {
      if (value is Map) return ((value['total'] ?? 0) as num).toDouble();
      return ((value as num?) ?? 0).toDouble();
    }

    final entries = byCategory.entries.toList()
      ..sort((a, b) => categoryAmount(b.value).compareTo(categoryAmount(a.value)));

    return FintechCard(
      child: Column(
        children: entries.map((e) {
          final color = _categoryColor(e.key);
          final total = byCategory.values.fold<double>(
            0,
            (sum, value) => sum + categoryAmount(value),
          );
          final val = categoryAmount(e.value);
          final pct = total > 0 ? (val / total * 100).round() : 0;
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
                ),
                const SizedBox(width: 10),
                Expanded(child: Text(e.key.toString().toUpperCase(), style: Theme.of(context).textTheme.bodySmall)),
                Text('$pct%', style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(width: 12),
                FintechMoneyText(amount: val.toStringAsFixed(0), fontSize: 13),
              ],
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildProviderPie(Map<String, dynamic> byProvider) {
    return FintechCard(
      child: SizedBox(
        height: 200,
        child: PieChart(
          PieChartData(
            sectionsSpace: 2,
            centerSpaceRadius: 40,
            sections: _buildPieChartSections(byProvider),
          ),
        ),
      ),
    );
  }

  Widget _buildComparisonItem(String label, String value, {bool isMoney = false}) {
    return Row(
      children: [
        Text('$label: ', style: Theme.of(context).textTheme.labelSmall),
        isMoney
            ? FintechMoneyText(amount: value, fontSize: 12)
            : Text(value, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  List<PieChartSectionData> _buildPieChartSections(Map<String, dynamic> byProvider) {
    double itemTotal(dynamic item) {
      if (item is Map) return ((item['total'] ?? 0) as num).toDouble();
      return ((item as num?) ?? 0).toDouble();
    }

    final total = byProvider.values.fold<double>(0, (sum, item) => sum + itemTotal(item));
    if (total == 0) return [];

    return byProvider.entries.map((entry) {
      final raw = entry.value;
      final value = raw is Map
          ? ((raw['total'] ?? 0) as num).toDouble()
          : ((raw as num?) ?? 0).toDouble();
      final percentage = value / total * 100;

      return PieChartSectionData(
        color: _getProviderColor(entry.key),
        value: value,
        title: '${percentage.toStringAsFixed(0)}%',
        radius: 50,
        titleStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
      );
    }).toList();
  }

  Color _categoryColor(String key) => switch (key.toLowerCase()) {
        'electricity' => AppColors.electricity,
        'water' => AppColors.water,
        'tv' => AppColors.tv,
        'tax' => AppColors.tax,
        _ => context.brandAccent.main,
      };

  Color _getProviderColor(String provider) {
    switch (provider.toUpperCase()) {
      case 'ESCOM':
        return AppColors.electricity;
      case 'LLWB':
      case 'BWB':
      case 'NRW':
        return AppColors.water;
      case 'DSTV':
        return AppColors.tv;
      case 'GOTV':
        return AppColors.success;
      default:
        return context.brandAccent.main;
    }
  }

  IconData _getTipIcon(String? type) {
    switch (type) {
      case 'warning':
        return Icons.warning_amber;
      case 'success':
        return Icons.trending_down;
      case 'danger':
        return Icons.trending_up;
      default:
        return Icons.lightbulb;
    }
  }

  void _editBudget() {
    final controller = TextEditingController(text: _monthlyBudget.toStringAsFixed(0));
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Monthly Budget'),
        content: TextField(
          controller: controller,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'Budget (MWK)', prefixText: 'MWK '),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final v = double.tryParse(controller.text.trim());
              if (v != null && v > 0) {
                await ApiService.setMonthlyBudget(v);
                if (mounted) setState(() => _monthlyBudget = v);
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ).whenComplete(controller.dispose);
  }
}
