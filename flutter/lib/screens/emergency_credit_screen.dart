import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';

class EmergencyCreditScreen extends StatefulWidget {
  const EmergencyCreditScreen({super.key});

  @override
  State<EmergencyCreditScreen> createState() => _EmergencyCreditScreenState();
}

class _EmergencyCreditScreenState extends State<EmergencyCreditScreen> {
  final _accountController = TextEditingController();
  final _amountController = TextEditingController(text: '5000');
  final _reasonController = TextEditingController();

  Map<String, dynamic>? _eligibility;
  List<Map<String, dynamic>> _credits = [];
  bool _loading = true;
  bool _submitting = false;
  String _providerCode = 'ESCOM';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _accountController.dispose();
    _amountController.dispose();
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final results = await Future.wait([
      ApiService.getEmergencyCreditEligibility(),
      ApiService.getEmergencyCredits(),
    ]);
    if (mounted) {
      setState(() {
        _eligibility = results[0] as Map<String, dynamic>;
        _credits = List<Map<String, dynamic>>.from(results[1] as List);
        _loading = false;
      });
    }
  }

  Future<void> _requestCredit() async {
    final account = _accountController.text.trim();
    final amount = double.tryParse(_amountController.text.trim()) ?? 0;
    if (account.isEmpty) {
      _snack('Enter meter / account number', error: true);
      return;
    }
    if (amount < 1000) {
      _snack('Minimum credit amount is MWK 1,000', error: true);
      return;
    }

    setState(() => _submitting = true);
    final result = await ApiService.requestEmergencyCredit(
      providerCode: _providerCode,
      accountNumber: account,
      amount: amount,
      reason: _reasonController.text.trim().isEmpty ? null : _reasonController.text.trim(),
    );
    if (!mounted) return;
    setState(() => _submitting = false);

    if (result['success'] == true) {
      final credit = result['credit'] as Map<String, dynamic>?;
      final token = credit?['token']?.toString();
      _snack(result['message']?.toString() ?? 'Credit disbursed via PayChangu');
      if (token != null && token.isNotEmpty) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Token issued'),
            content: SelectableText(token, style: const TextStyle(fontFamily: 'monospace')),
            actions: [
              TextButton(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: token));
                  Navigator.pop(ctx);
                  _snack('Token copied');
                },
                child: const Text('Copy'),
              ),
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
            ],
          ),
        );
      }
      _load();
    } else {
      _snack(result['error']?.toString() ?? 'Credit request failed', error: true);
    }
  }

  void _snack(String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: error ? AppColors.error : AppColors.success,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final outstanding = _eligibility?['outstanding'] as Map<String, dynamic>?;
    final hasOutstanding = outstanding?['has_outstanding'] == true;
    final remaining = (outstanding?['remaining'] as num?)?.toDouble() ?? 0;
    final eligible = _eligibility?['eligible'] == true;
    final maxAmount = (_eligibility?['max_amount'] as num?)?.toDouble() ?? 0;
    final termDays = (_eligibility?['credit_term_days'] as num?)?.toInt() ?? 21;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Emergency Credit'),
        actions: [
          IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _infoCard(
                    isDark,
                    'Paid from PayChangu main balance instantly. '
                    'Repay within $termDays days — your next purchase deducts the balance first.',
                  ),
                  if (hasOutstanding) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.orange.withAlpha(26),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.orange.withAlpha(77)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Outstanding: MWK ${NumberFormat('#,###').format(remaining)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: Colors.orange,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            outstanding?['is_overdue'] == true
                                ? 'Overdue — will be deducted on your next purchase.'
                                : 'Due ${_formatDate(outstanding?['due_date'])} — deducted on next purchase.',
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: eligible
                          ? AppColors.success.withAlpha(26)
                          : (isDark ? AppColors.surfaceDark : AppColors.surfaceLight),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: eligible
                            ? AppColors.success.withAlpha(77)
                            : (isDark ? AppColors.borderDark : AppColors.borderLight),
                      ),
                    ),
                    child: Text(
                      eligible
                          ? 'Eligible up to MWK ${NumberFormat('#,###').format(maxAmount)} · $termDays-day term'
                          : (_eligibility?['reason']?.toString() ?? 'Not eligible for new credit'),
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: eligible ? AppColors.success : null,
                      ),
                    ),
                  ),
                  if (eligible) ...[
                    const SizedBox(height: 20),
                    Text('Request credit', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      value: _providerCode,
                      decoration: const InputDecoration(labelText: 'Provider'),
                      items: const [
                        DropdownMenuItem(value: 'ESCOM', child: Text('ESCOM')),
                        DropdownMenuItem(value: 'LWB', child: Text('LWB')),
                        DropdownMenuItem(value: 'BWB', child: Text('BWB')),
                      ],
                      onChanged: (v) => setState(() => _providerCode = v ?? 'ESCOM'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _accountController,
                      decoration: const InputDecoration(
                        labelText: 'Meter / Account number',
                        prefixIcon: Icon(Icons.numbers),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _amountController,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: 'Amount (MWK)',
                        hintText: 'Max ${NumberFormat('#,###').format(maxAmount)}',
                        prefixText: 'MWK ',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _reasonController,
                      decoration: const InputDecoration(
                        labelText: 'Reason (optional)',
                        prefixIcon: Icon(Icons.notes),
                      ),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton(
                      onPressed: _submitting ? null : _requestCredit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                      ),
                      child: _submitting
                          ? const SizedBox(
                              height: 22,
                              width: 22,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Disburse via PayChangu'),
                    ),
                  ],
                  if (_credits.isNotEmpty) ...[
                    const SizedBox(height: 28),
                    Text('Credit history', style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 12),
                    ..._credits.map((c) => _creditTile(c, isDark)),
                  ],
                  SizedBox(height: 96 + MediaQuery.of(context).padding.bottom),
                ],
              ),
            ),
    );
  }

  Widget _infoCard(bool isDark, String text) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: isDark ? AppColors.borderDark : AppColors.borderLight),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          height: 1.45,
          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
        ),
      ),
    );
  }

  Widget _creditTile(Map<String, dynamic> c, bool isDark) {
    final status = c['status']?.toString() ?? '';
    final repaid = (c['amount_repaid'] as num?)?.toDouble() ?? 0;
    final amount = (c['amount'] as num?)?.toDouble() ?? 0;
    final isRepaid = status == 'repaid';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: isDark ? AppColors.borderDark : AppColors.borderLight),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'MWK ${NumberFormat('#,###').format(amount)} · ${c['provider_code']}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: (isRepaid ? AppColors.success : Colors.orange).withAlpha(26),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  status,
                  style: TextStyle(
                    fontSize: 11,
                    color: isRepaid ? AppColors.success : Colors.orange,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Repaid MWK ${NumberFormat('#,###').format(repaid)} · Due ${_formatDate(c['due_date'])}',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
          if (c['token'] != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Token: ${c['token']}',
                style: const TextStyle(fontSize: 11, fontFamily: 'monospace', color: AppColors.success),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
        ],
      ),
    );
  }

  String _formatDate(dynamic iso) {
    if (iso == null) return '—';
    try {
      return DateFormat.yMMMd().format(DateTime.parse(iso.toString()));
    } catch (_) {
      return iso.toString();
    }
  }
}

void openEmergencyCreditScreen(BuildContext context) {
  AppNavigation.push(context, const EmergencyCreditScreen());
}
