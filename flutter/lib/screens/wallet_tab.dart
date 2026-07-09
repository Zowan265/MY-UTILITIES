import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import '../utils/app_error.dart';
import '../utils/app_navigation.dart';
import '../constants/accent_palettes.dart';
import '../utils/theme.dart';
import '../widgets/error_states.dart';
import '../widgets/fintech_components.dart';
import '../widgets/wallet_topup_sheet.dart';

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

  @override
  Widget build(BuildContext context) {
    final bottomPad = 96 + MediaQuery.of(context).padding.bottom;
    final brand = context.brandAccent;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Wallet'),
        actions: [
          IconButton(
            icon: Icon(_hideBalance ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            onPressed: () => setState(() => _hideBalance = !_hideBalance),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? AppErrorView(error: _error!, onRetry: _load)
              : RefreshIndicator(
                  onRefresh: _load,
                  color: brand.main,
                  child: ListView(
                    padding: EdgeInsets.fromLTRB(16, 8, 16, bottomPad),
                    children: [
                      _buildBalanceCard(brand),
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
                              onPressed: () {},
                              icon: const Icon(Icons.send_outlined, size: 18),
                              label: const Text('Send'),
                            ),
                          ),
                        ],
                      ),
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
                'SMARTPAY WALLET',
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
        subtitle: 'Set up auto-pay when buying a bill to pay automatically',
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

/// Push wallet as a full-screen route from Home.
void openWalletScreen(BuildContext context) {
  AppNavigation.push(context, const WalletTab());
}
