import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:provider/provider.dart';
import 'package:fl_chart/fl_chart.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../utils/theme.dart';

class InsightsTab extends StatefulWidget {
  const InsightsTab({super.key});

  @override
  State<InsightsTab> createState() => _InsightsTabState();
}

class _InsightsTabState extends State<InsightsTab> {
  Map<String, dynamic>? _insightsData;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadInsights();
  }

  Future<void> _loadInsights() async {
    setState(() => _isLoading = true);
    try {
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final data = await ApiService.getInsights(authProvider.token!);
      setState(() {
        _insightsData = data;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load insights: $e')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isIOS = Platform.isIOS;

    if (_isLoading) {
      return Center(
        child: isIOS ? const CupertinoActivityIndicator() : const CircularProgressIndicator(),
      );
    }

    final summary = _insightsData?['summary'] ?? {};
    final byProvider = _insightsData?['by_provider'] ?? {};
    final tips = _insightsData?['tips'] ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Insights'),
        centerTitle: true,
      ),
      body: RefreshIndicator(
        onRefresh: _loadInsights,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Spending Overview
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      AppColors.primary,
                      AppColors.primary.withOpacity(0.7),
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'This Month',
                      style: TextStyle(color: Colors.white70, fontSize: 14),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'MWK ${(summary['this_month_total'] ?? 0).toStringAsFixed(0)}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        _buildComparisonItem(
                          'Last Month',
                          'MWK ${(summary['last_month_total'] ?? 0).toStringAsFixed(0)}',
                        ),
                        const SizedBox(width: 24),
                        _buildComparisonItem(
                          'Change',
                          '${(summary['change_percentage'] ?? 0) >= 0 ? '+' : ''}${(summary['change_percentage'] ?? 0).toStringAsFixed(1)}%',
                          color: (summary['change_percentage'] ?? 0) > 0
                              ? Colors.red[300]
                              : Colors.green[300],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              
              const SizedBox(height: 24),
              
              // Category Breakdown
              Text(
                'Spending by Provider',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              
              if (byProvider.isNotEmpty)
                Container(
                  height: 200,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.surfaceDark : Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
                    ),
                  ),
                  child: PieChart(
                    PieChartData(
                      sectionsSpace: 2,
                      centerSpaceRadius: 40,
                      sections: _buildPieChartSections(byProvider),
                    ),
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.all(32),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.surfaceDark : Colors.grey[100],
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Center(
                    child: Text(
                      'No spending data yet',
                      style: TextStyle(color: Colors.grey[600]),
                    ),
                  ),
                ),
              
              const SizedBox(height: 16),
              
              // Provider Legend
              if (byProvider.isNotEmpty)
                Wrap(
                  spacing: 16,
                  runSpacing: 8,
                  children: byProvider.entries.map((entry) {
                    return Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: _getProviderColor(entry.key),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${entry.key}: MWK ${(entry.value['total'] ?? 0).toStringAsFixed(0)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                      ],
                    );
                  }).toList(),
                ),
              
              const SizedBox(height: 24),
              
              // Quick Stats
              Row(
                children: [
                  Expanded(
                    child: _buildStatCard(
                      'Transactions',
                      '${summary['transaction_count'] ?? 0}',
                      Icons.receipt_long,
                      Colors.blue,
                      isDark,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildStatCard(
                      'Avg Transaction',
                      'MWK ${(summary['average_transaction'] ?? 0).toStringAsFixed(0)}',
                      Icons.trending_up,
                      Colors.green,
                      isDark,
                    ),
                  ),
                ],
              ),
              
              const SizedBox(height: 24),
              
              // Tips
              if (tips.isNotEmpty) ...[
                Text(
                  'Smart Tips',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                
                ...tips.map((tip) => Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _getTipColor(tip['type']).withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: _getTipColor(tip['type']).withOpacity(0.3),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        _getTipIcon(tip['type']),
                        color: _getTipColor(tip['type']),
                        size: 24,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tip['title'] ?? '',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: _getTipColor(tip['type']),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              tip['description'] ?? '',
                              style: TextStyle(
                                fontSize: 13,
                                color: isDark ? Colors.grey[300] : Colors.grey[700],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                )).toList(),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildComparisonItem(String label, String value, {Color? color}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
        Text(
          value,
          style: TextStyle(
            color: color ?? Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildStatCard(String label, String value, IconData icon, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? Colors.grey[800]! : Colors.grey[200]!,
        ),
      ),
      child: Column(
        children: [
          Icon(icon, color: color, size: 28),
          const SizedBox(height: 8),
          Text(
            value,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              color: Colors.grey[600],
            ),
          ),
        ],
      ),
    );
  }

  List<PieChartSectionData> _buildPieChartSections(Map<String, dynamic> byProvider) {
    final total = byProvider.values.fold<double>(
      0,
      (sum, item) => sum + ((item['total'] ?? 0) as num).toDouble(),
    );

    if (total == 0) return [];

    return byProvider.entries.map((entry) {
      final value = ((entry.value['total'] ?? 0) as num).toDouble();
      final percentage = (value / total * 100);
      
      return PieChartSectionData(
        color: _getProviderColor(entry.key),
        value: value,
        title: '${percentage.toStringAsFixed(0)}%',
        radius: 50,
        titleStyle: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.bold,
          color: Colors.white,
        ),
      );
    }).toList();
  }

  Color _getProviderColor(String provider) {
    switch (provider.toUpperCase()) {
      case 'ESCOM':
        return Colors.yellow[700]!;
      case 'LLWB':
      case 'BWB':
      case 'NRW':
        return Colors.blue;
      case 'DSTV':
        return Colors.purple;
      case 'GOTV':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  Color _getTipColor(String? type) {
    switch (type) {
      case 'warning':
        return Colors.orange;
      case 'success':
        return Colors.green;
      case 'danger':
        return Colors.red;
      default:
        return Colors.blue;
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
}
