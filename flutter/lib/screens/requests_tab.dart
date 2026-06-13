import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import '../widgets/utility_design_system.dart';
import '../widgets/smart_pay_nav_bar.dart';
import '../widgets/smart_pay_ui.dart';
import 'emergency_credit_screen.dart';
import 'smart_assistant_tab.dart';

class RequestsTab extends StatefulWidget {
  const RequestsTab({super.key});

  @override
  State<RequestsTab> createState() => _RequestsTabState();
}

class _RequestsTabState extends State<RequestsTab> {
  List<Map<String, dynamic>> _myReports = [];
  bool _loading = true;

  static const _quickRequests = [
    {'type': 'outage', 'label': 'Power Outage', 'icon': Icons.bolt, 'color': AppColors.electricity},
    {'type': 'leak', 'label': 'Water Leak', 'icon': Icons.water_drop, 'color': AppColors.water},
    {'type': 'meter_fault', 'label': 'Meter Fault', 'icon': Icons.speed, 'color': AppColors.warning},
    {'type': 'billing_issue', 'label': 'Billing Issue', 'icon': Icons.receipt_long, 'color': AppColors.primary},
  ];

  @override
  void initState() {
    super.initState();
    _loadReports();
  }

  Future<void> _loadReports() async {
    setState(() => _loading = true);
    final reports = await ApiService.getMyCommunityReports();
    if (mounted) {
      setState(() {
        _myReports = reports;
        _loading = false;
      });
    }
  }

  void _openReportSheet(String reportType, String label) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _ReportFormSheet(
        reportType: reportType,
        label: label,
        onSubmitted: () {
          Navigator.pop(ctx);
          _loadReports();
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomPad = SmartPayNavBar.totalHeight(context);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
          onRefresh: _loadReports,
          color: AppColors.primary,
          child: ListView(
            padding: EdgeInsets.fromLTRB(0, 0, 0, bottomPad),
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                child: Text(
                  'Requests',
                  style: TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -1,
                    color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                child: Text(
                  'Report faults & track service issues',
                  style: TextStyle(
                    fontSize: 14,
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: ReferoSectionTitle(title: 'Report an issue', isDark: isDark),
              ),
              SizedBox(
                height: 130,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: _quickRequests.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, index) {
                    final item = _quickRequests[index];
                    return ReportIssueTile(
                      label: item['label'] as String,
                      icon: item['icon'] as IconData,
                      color: item['color'] as Color,
                      isDark: isDark,
                      onTap: () => _openReportSheet(
                        item['type'] as String,
                        item['label'] as String,
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 20),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _buildEmergencyTile(isDark),
              ),
              const SizedBox(height: 24),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: ReferoSectionTitle(
                  title: 'My requests',
                  isDark: isDark,
                  action: TextButton(
                    onPressed: () => AppNavigation.push(context, const SmartAssistantTab()),
                    child: const Text('Automation'),
                  ),
                ),
              ),
              if (_loading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
              else if (_myReports.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: _buildEmptyState(isDark),
                )
              else
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                decoration: BoxDecoration(
                  color: isDark ? AppColors.cardDark : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isDark ? AppColors.borderDark : AppColors.borderLight,
                  ),
                ),
                child: ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _myReports.length,
                  separatorBuilder: (_, __) => Divider(
                    height: 1,
                    color: isDark ? AppColors.borderDark : AppColors.borderLight,
                  ),
                  itemBuilder: (context, index) {
                    final report = _myReports[index];
                    return _buildReportTile(report, isDark);
                  },
                ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmergencyTile(bool isDark) {
    return Material(
      color: isDark ? AppColors.cardDark : Colors.white,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: () => openEmergencyCreditScreen(context),
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.warning.withValues(alpha: 0.35)),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.emergency, color: AppColors.warning),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Emergency Credit',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                      ),
                    ),
                    Text(
                      '21-day line of credit when you need power urgently',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right,
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: Column(
        children: [
          Icon(
            Icons.support_agent_outlined,
            size: 48,
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
          ),
          const SizedBox(height: 12),
          Text(
            'No service requests yet',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Report outages, leaks, or meter faults in your area',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReportTile(Map<String, dynamic> report, bool isDark) {
    final type = report['report_type'] as String? ?? 'other';
    final status = report['status'] as String? ?? 'submitted';
    IconData icon;
    Color color;
    switch (type) {
      case 'outage':
        icon = Icons.bolt;
        color = AppColors.electricity;
      case 'leak':
        icon = Icons.water_drop;
        color = AppColors.water;
      case 'meter_fault':
        icon = Icons.speed;
        color = AppColors.warning;
      default:
        icon = Icons.report_problem_outlined;
        color = AppColors.primary;
    }

    return RevolutListTile(
      icon: icon,
      iconColor: color,
      title: report['title'] as String? ?? type.replaceAll('_', ' '),
      subtitle: report['area'] as String? ?? report['provider_code'] as String? ?? '',
      amount: status.toUpperCase(),
      status: _formatDate(report['created_at'] as String?),
      isSuccess: status == 'resolved',
      isDark: isDark,
    );
  }

  String _formatDate(String? iso) {
    if (iso == null) return '';
    final date = DateTime.tryParse(iso);
    if (date == null) return '';
    return '${date.day}/${date.month}/${date.year}';
  }
}

class _ReportFormSheet extends StatefulWidget {
  final String reportType;
  final String label;
  final VoidCallback onSubmitted;

  const _ReportFormSheet({
    required this.reportType,
    required this.label,
    required this.onSubmitted,
  });

  @override
  State<_ReportFormSheet> createState() => _ReportFormSheetState();
}

class _ReportFormSheetState extends State<_ReportFormSheet> {
  final _titleController = TextEditingController();
  final _descController = TextEditingController();
  final _areaController = TextEditingController();
  String _provider = 'ESCOM';
  bool _submitting = false;

  @override
  void dispose() {
    _titleController.dispose();
    _descController.dispose();
    _areaController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_titleController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a title')),
      );
      return;
    }
    setState(() => _submitting = true);
    final result = await ApiService.createCommunityReport(
      reportType: widget.reportType,
      providerCode: _provider,
      title: _titleController.text.trim(),
      description: _descController.text.trim(),
      area: _areaController.text.trim(),
    );
    if (!mounted) return;
    setState(() => _submitting = false);
    if (result['success'] == true) {
      widget.onSubmitted();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Request submitted')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result['error'] as String? ?? 'Failed to submit')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 16, 20, bottom + 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey.shade300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            widget.label,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _titleController,
            decoration: const InputDecoration(labelText: 'Title', hintText: 'Brief description'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _areaController,
            decoration: const InputDecoration(labelText: 'Area / Location'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _provider,
            decoration: const InputDecoration(labelText: 'Provider'),
            items: const [
              DropdownMenuItem(value: 'ESCOM', child: Text('ESCOM')),
              DropdownMenuItem(value: 'LLWB', child: Text('Lilongwe Water')),
              DropdownMenuItem(value: 'BWB', child: Text('Blantyre Water')),
            ],
            onChanged: (v) => setState(() => _provider = v ?? 'ESCOM'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _descController,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Details (optional)'),
          ),
          const SizedBox(height: 20),
          ElevatedButton(
            onPressed: _submitting ? null : _submit,
            child: _submitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Submit Request'),
          ),
        ],
      ),
    );
  }
}
