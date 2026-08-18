import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import '../utils/amount_limits.dart';
import '../utils/app_error.dart';
import '../utils/app_navigation.dart';
import '../constants/accent_palettes.dart';
import '../utils/theme.dart';
import '../widgets/error_states.dart';
import '../widgets/fintech_components.dart';
import '../widgets/wallet_topup_sheet.dart';
import 'qr_code_tab.dart';
import 'smart_assistant_tab.dart';
import 'buy_token_screen.dart';

class WalletTab extends StatefulWidget {
  const WalletTab({super.key});

  @override
  State<WalletTab> createState() => _WalletTabState();
}

class _WalletTabState extends State<WalletTab> {
  Map<String, dynamic>? _wallet;
  List<dynamic> _transactions = [];
  List<dynamic> _autoPayRules = [];
  bool _loading = true;
  bool _hideBalance = false;
  AppError? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        ApiService.getWallet(),
        ApiService.getWalletTransactions(),
        ApiService.getAutoPayRules(),
      ]);
      if (!mounted) return;
      setState(() {
        _wallet = results[0] as Map<String, dynamic>;
        _transactions = results[1] as List<dynamic>;
        _autoPayRules = results[2] as List<dynamic>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ApiException ? e.error : AppError.fromException(e);
        _loading = false;
      });
    }
  }

  double get _balance => (_wallet?['balance'] as num?)?.toDouble() ?? 0;

  Future<void> _showTransferSheet() async {
    final phoneController = TextEditingController();
    final amountController = TextEditingController();
    final noteController = TextEditingController();

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (ctx) {
        var sending = false;
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Send Money', style: Theme.of(ctx).textTheme.titleLarge),
                  const SizedBox(height: 16),
                  TextField(
                    controller: phoneController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(
                      labelText: 'Recipient phone',
                      hintText: 'e.g. 0991234567',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Amount (MWK)',
                      prefixText: 'MWK ',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteController,
                    decoration: const InputDecoration(labelText: 'Note (optional)'),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: sending
                          ? null
                          : () async {
                              final amount = double.tryParse(amountController.text.trim());
                              final amountError = AmountLimits.validateWalletAmount(amount);
                              if (amountError != null) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(content: Text(amountError)),
                                );
                                return;
                              }
                              if (phoneController.text.trim().isEmpty) {
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  const SnackBar(content: Text('Enter recipient phone')),
                                );
                                return;
                              }
                              setSheetState(() => sending = true);
                              try {
                                final result = await ApiService.transferWalletFunds(
                                  recipientPhone: phoneController.text.trim(),
                                  amount: amount!,
                                  note: noteController.text.trim().isEmpty
                                      ? null
                                      : noteController.text.trim(),
                                );
                                if (!ctx.mounted) return;
                                if (result['success'] == true) {
                                  Navigator.pop(ctx);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Sent MWK ${amount.toStringAsFixed(0)} to ${result['recipient']}',
                                      ),
                                    ),
                                  );
                                  _load();
                                } else {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(content: Text(result['error']?.toString() ?? 'Transfer failed')),
                                  );
                                }
                              } catch (e) {
                                if (!ctx.mounted) return;
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      e is ApiException ? e.error.message : 'Transfer failed',
                                    ),
                                  ),
                                );
                              } finally {
                                if (ctx.mounted) setSheetState(() => sending = false);
                              }
                            },
                      child: sending
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Send'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    phoneController.dispose();
    amountController.dispose();
    noteController.dispose();
  }

  Future<void> _showAutoTopUpSheet() async {
    var enabled = _wallet?['auto_topup_enabled'] == true;
    final thresholdController = TextEditingController(
      text: (_wallet?['auto_topup_threshold'] as num?)?.toStringAsFixed(0) ?? '1000',
    );
    final amountController = TextEditingController(
      text: (_wallet?['auto_topup_amount'] as num?)?.toStringAsFixed(0) ?? '5000',
    );

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (ctx) {
        var saving = false;
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Auto Top-Up', style: Theme.of(ctx).textTheme.titleLarge),
                  const SizedBox(height: 16),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Enable auto top-up'),
                    value: enabled,
                    onChanged: (v) => setSheetState(() => enabled = v),
                  ),
                  TextField(
                    controller: thresholdController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'When balance falls below (MWK)'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: amountController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Top up amount (MWK)'),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: saving
                          ? null
                          : () async {
                              setSheetState(() => saving = true);
                              try {
                                await ApiService.updateAutoTopUp(
                                  enabled: enabled,
                                  threshold: double.tryParse(thresholdController.text) ?? 1000,
                                  amount: double.tryParse(amountController.text) ?? 5000,
                                );
                                if (!ctx.mounted) return;
                                Navigator.pop(ctx);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('Auto top-up settings saved')),
                                );
                                _load();
                              } catch (e) {
                                if (!ctx.mounted) return;
                                ScaffoldMessenger.of(ctx).showSnackBar(
                                  SnackBar(content: Text(e.toString())),
                                );
                              } finally {
                                if (ctx.mounted) setSheetState(() => saving = false);
                              }
                            },
                      child: saving ? const Text('Saving…') : const Text('Save Settings'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );

    thresholdController.dispose();
    amountController.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomPad = 96 + MediaQuery.of(context).padding.bottom;
    final brand = context.brandAccent;
    final topPad = MediaQuery.of(context).padding.top + 8;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? AppErrorView(error: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  color: brand.main,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(16, topPad, 16, bottomPad),
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Wallet',
                                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                                Text(
                                  'Top up, send to family, and pay household bills from one balance',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              _hideBalance ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                            ),
                            onPressed: () => setState(() => _hideBalance = !_hideBalance),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.md),
                      _buildBalanceCard(brand),
                      if (_wallet?['funding'] is Map) ...[
                        const SizedBox(height: AppSpacing.md),
                        _buildFundingBanner(_wallet!['funding'] as Map<String, dynamic>),
                      ],
                      const SizedBox(height: AppSpacing.xl),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                await showWalletTopUpAmountSheet(context);
                                if (mounted) _load();
                              },
                              icon: const Icon(Icons.add, size: 18),
                              label: const Text('Top Up'),
                            ),
                          ),
                          const SizedBox(width: AppSpacing.md),
                          Expanded(
                            child: ElevatedButton.icon(
                              onPressed: _showTransferSheet,
                              icon: const Icon(Icons.send_outlined, size: 18),
                              label: const Text('Send'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: AppSpacing.xl),
                      _buildQuickActions(),
                      const SizedBox(height: AppSpacing.xl),
                      _buildAutoTopUpRow(),
                      const SizedBox(height: AppSpacing.xl),
                      const FintechSectionLabel(title: 'Auto-Pay & Schedules'),
                      const SizedBox(height: AppSpacing.md),
                      _buildSchedulesSection(),
                      const SizedBox(height: AppSpacing.xl),
                      const FintechSectionLabel(title: 'Wallet Activity'),
                      const SizedBox(height: AppSpacing.md),
                      _buildTransactions(),
                    ],
                  ),
                ),
    );
  }

  Widget _buildFundingBanner(Map<String, dynamic> funding) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.info.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.info.withValues(alpha: 0.25)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.verified_user_outlined, size: 16, color: AppColors.info),
              const SizedBox(width: 6),
              Text(
                'Secured via PayChangu',
                style: AppTypography.jakarta(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.info,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            funding['description']?.toString() ??
                'Your balance draws from SmartPay PayChangu main balance for instant payments.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActions() {
    return Row(
      children: [
        Expanded(
          child: _quickActionTile(
            icon: Icons.bolt,
            label: 'Pay Bills',
            color: AppColors.electricity,
            onTap: () async {
              final providers = await ApiService.getProviders();
              if (!mounted || providers.isEmpty) return;
              AppNavigation.push(
                context,
                BuyTokenScreen(provider: providers.first),
              );
            },
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: _quickActionTile(
            icon: Icons.event_repeat,
            label: 'Auto-Pay',
            color: AppColors.water,
            onTap: () => AppNavigation.push(context, const SmartAssistantTab()),
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: _quickActionTile(
            icon: Icons.qr_code_2,
            label: 'QR Pay',
            color: AppColors.tax,
            onTap: () => AppNavigation.push(context, const QRCodeTab()),
          ),
        ),
      ],
    );
  }

  Widget _quickActionTile({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Theme.of(context).colorScheme.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: Theme.of(context).dividerColor),
          ),
          child: Column(
            children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 6),
              Text(label, style: Theme.of(context).textTheme.labelMedium),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAutoTopUpRow() {
    final enabled = _wallet?['auto_topup_enabled'] == true;
    return FintechCard(
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Auto Top-Up', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 14)),
                Text(
                  enabled
                      ? 'Top up when below MWK ${(_wallet?['auto_topup_threshold'] as num?)?.toStringAsFixed(0) ?? '0'}'
                      : 'Add funds automatically when balance is low',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          TextButton(onPressed: _showAutoTopUpSheet, child: const Text('Configure')),
        ],
      ),
    );
  }

  Widget _buildBalanceCard(AccentPalette brand) {
    return Container(
      padding: const EdgeInsets.all(AppSpacing.xl),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: brand.gradient,
        ),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: [
          BoxShadow(
            color: brand.main.withValues(alpha: 0.35),
            blurRadius: 24,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.account_balance_wallet, color: Colors.white70, size: 18),
              const SizedBox(width: 8),
              Text(
                'HOUSEHOLD WALLET',
                style: AppTypography.jakarta(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.6,
                  color: Colors.white.withValues(alpha: 0.8),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.lg),
          if (_hideBalance)
            Text(
              '••••••',
              style: AppTypography.mono(fontSize: 38, fontWeight: FontWeight.w700, color: Colors.white),
            )
          else
            FintechMoneyText(amount: _balance.toStringAsFixed(0), fontSize: 36, color: Colors.white),
          if (_wallet?['fee_percent'] != null) ...[
            const SizedBox(height: 8),
            Text(
              '${_wallet!['fee_percent']}% platform fee on top-ups',
              style: AppTypography.jakarta(fontSize: 12, color: Colors.white.withValues(alpha: 0.7)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSchedulesSection() {
    if (_autoPayRules.isEmpty) {
      return const FintechEmptyState(
        icon: Icons.event_repeat,
        title: 'No scheduled payments',
        subtitle: 'Set up auto-pay to pay bills automatically from your wallet',
      );
    }

    return Column(
      children: _autoPayRules.map<Widget>((rule) {
        final map = rule as Map<String, dynamic>;
        final active = map['is_active'] == true;
        return Padding(
          padding: const EdgeInsets.only(bottom: AppSpacing.md),
          child: FintechCard(
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: AppColors.electricity.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.bolt, color: AppColors.electricity),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        map['rule_name']?.toString() ?? 'Auto-pay rule',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 14),
                      ),
                      Text(
                        '${map['provider_code']} · MWK ${(map['payment_amount'] as num?)?.toStringAsFixed(0) ?? '0'}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                FintechStatusBadge(status: active ? 'AUTO-PAY ON' : 'MANUAL'),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildTransactions() {
    if (_transactions.isEmpty) {
      return const FintechEmptyState(
        icon: Icons.receipt_long_outlined,
        title: 'No wallet activity yet',
        subtitle: 'Top up your wallet to get started',
      );
    }

    return FintechCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (var i = 0; i < _transactions.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: 72, color: Theme.of(context).dividerColor),
            _buildTxnRow(_transactions[i] as Map<String, dynamic>),
          ],
        ],
      ),
    );
  }

  Widget _buildTxnRow(Map<String, dynamic> txn) {
    final isCredit = txn['type']?.toString() == 'credit';
    final amount = (txn['amount'] as num?)?.toDouble() ?? 0;
    final created = txn['created_at']?.toString();
    String dateLabel = '';
    if (created != null) {
      try {
        dateLabel = DateFormat('d MMM, HH:mm').format(DateTime.parse(created));
      } catch (_) {
        dateLabel = created;
      }
    }

    return ListTile(
      leading: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          color: (isCredit ? AppColors.success : AppColors.error).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(13),
        ),
        child: Icon(
          isCredit ? Icons.arrow_downward : Icons.arrow_upward,
          color: isCredit ? AppColors.success : AppColors.error,
          size: 20,
        ),
      ),
      title: Text(txn['description']?.toString() ?? 'Transaction'),
      subtitle: Text(dateLabel),
      trailing: FintechMoneyText(
        amount: '${isCredit ? '+' : '-'}${amount.toStringAsFixed(0)}',
        fontSize: 14,
        color: isCredit ? AppColors.success : Theme.of(context).colorScheme.onSurface,
        showCurrency: true,
      ),
    );
  }
}

/// Push wallet as a full-screen route (legacy — prefer bottom nav tab).
void openWalletScreen(BuildContext context) {
  AppNavigation.push(context, const WalletTab());
}
