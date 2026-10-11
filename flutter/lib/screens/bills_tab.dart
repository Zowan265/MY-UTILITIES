import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';
import '../utils/app_error.dart';
import '../utils/app_navigation.dart';
import '../utils/utility_billers.dart';
import '../widgets/error_states.dart';
import '../widgets/service_contract_card.dart';
import 'buy_token_screen.dart';
import 'monitoring_tab.dart';

/// Saved household accounts, one card each. This is the bill list:
/// electricity, water, TV, and tax accounts the user has already paid.
class BillsTab extends StatefulWidget {
  const BillsTab({super.key});

  @override
  State<BillsTab> createState() => _BillsTabState();
}

class _BillsTabState extends State<BillsTab> {
  List<SavedAccount> _accounts = [];
  List<Transaction> _transactions = [];
  List<Provider> _providers = [];
  bool _loading = true;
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
      final accounts = await ApiService.getSavedAccounts();
      final transactions = await ApiService.getTransactions();
      final providers = await ApiService.getProviders();
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _transactions = transactions;
        _providers = providers;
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

  Transaction? _lastPayment(SavedAccount account) {
    for (final tx in _transactions) {
      if (tx.accountNumber == account.accountNumber &&
          tx.providerCode.toUpperCase() == account.providerCode.toUpperCase()) {
        return tx;
      }
    }
    return null;
  }

  void _openAccount(SavedAccount account) {
    final provider = _providers.cast<Provider?>().firstWhere(
          (p) => p!.code.toUpperCase() == account.providerCode.toUpperCase(),
          orElse: () => null,
        ) ??
        Provider(
          code: account.providerCode,
          name: account.nickname ?? account.providerCode,
          type: 'utility',
        );
    AppNavigation.push(
      context,
      BuyTokenScreen(provider: provider, prefilledAccount: account.accountNumber),
    );
  }

  Future<void> _openType(String type) async {
    if (type == 'electricity' || type == 'water' || type == 'tv') {
      final options = UtilityBillers.ofType(type, _providers);
      if (options.isEmpty) return;
      final provider = options.length == 1
          ? options.first
          : await showUtilityOptionsSheet(
              context,
              title: type == 'electricity'
                  ? 'Choose an ESCOM payment'
                  : type == 'water'
                      ? 'Choose a water board'
                      : 'Choose a TV package',
              subtitle: type == 'water'
                  ? 'Lilongwe, Blantyre, and Northern Region — prepaid or postpaid.'
                  : 'Every option SmartPay can pay.',
              providers: options,
            );
      if (provider == null || !mounted) return;
      AppNavigation.push(context, BuyTokenScreen(provider: provider));
      return;
    }
    final provider = _providers.cast<Provider?>().firstWhere(
          (p) => p!.type == type,
          orElse: () => null,
        ) ??
        Provider(code: type.toUpperCase(), name: type, type: type);
    if (!mounted) return;
    AppNavigation.push(context, BuyTokenScreen(provider: provider));
  }

  @override
  Widget build(BuildContext context) {
    final bottomPad = 96 + MediaQuery.of(context).padding.bottom;
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        onRefresh: _load,
        color: AppTheme.primary,
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
            : _error != null
                ? ListView(
                    padding: EdgeInsets.fromLTRB(16, 80, 16, bottomPad),
                    children: [
                      SizedBox(
                        height: MediaQuery.of(context).size.height * 0.5,
                        child: AppErrorView(error: _error!, onRetry: _load),
                      ),
                    ],
                  )
                : ListView(
                    padding: EdgeInsets.only(top: MediaQuery.of(context).padding.top + 16, bottom: bottomPad),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                        child: Text(
                          'Bills',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 22,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.textPrimaryColor(context),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                        child: Text(
                          'Electricity, water, TV, and tax accounts you pay again. Meters can open live usage.',
                          style: GoogleFonts.plusJakartaSans(fontSize: 13, color: AppTheme.textMuted),
                        ),
                      ),
                      if (_accounts.isEmpty) ...[
                        ServiceContractCard(
                          title: 'Electricity',
                          subtitle: 'ESCOM prepaid or postpaid',
                          amountLabel: 'Pay',
                          statusLabel: 'Choose a token or an account bill',
                          icon: Icons.bolt_rounded,
                          onTap: () => _openType('electricity'),
                        ),
                        ServiceContractCard(
                          title: 'Water',
                          subtitle: 'LWB, BWB, and NRWB',
                          amountLabel: 'Pay',
                          statusLabel: 'Prepaid meter or postpaid account',
                          icon: Icons.water_drop_rounded,
                          onTap: () => _openType('water'),
                        ),
                        ServiceContractCard(
                          title: 'TV',
                          subtitle: 'DStv, GOtv, or StarTimes',
                          amountLabel: 'Pay',
                          statusLabel: 'Renew a package',
                          icon: Icons.tv_rounded,
                          onTap: () => _openType('tv'),
                        ),
                        ServiceContractCard(
                          title: 'Tax',
                          subtitle: 'Malawi Revenue Authority',
                          amountLabel: 'Pay',
                          statusLabel: 'Pay a PRN when it is due',
                          icon: Icons.account_balance_rounded,
                          onTap: () => _openType('tax'),
                        ),
                      ] else ...[
                        if (_accounts.any((a) => _lastPayment(a)?.status.toLowerCase() != 'failed'))
                          _sectionLabel(context, 'Active'),
                        for (final account in _accounts.where((a) => _lastPayment(a)?.status.toLowerCase() != 'failed'))
                          _accountCard(account),
                        if (_accounts.any((a) => _lastPayment(a)?.status.toLowerCase() == 'failed')) ...[
                          _sectionLabel(context, 'Needs a payment'),
                          for (final account in _accounts.where((a) => _lastPayment(a)?.status.toLowerCase() == 'failed'))
                            _accountCard(account),
                        ],
                      ],
                    ],
                  ),
      ),
    );
  }

  Widget _sectionLabel(BuildContext context, String label) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
      child: Text(
        label,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppTheme.textMuted,
        ),
      ),
    );
  }

  Widget _accountCard(SavedAccount account) {
    return ServiceContractCard(
      title: account.nickname?.trim().isNotEmpty == true
          ? account.nickname!
          : account.providerCode,
      subtitle: account.accountNumber,
      amountLabel: _amountLabel(_lastPayment(account)),
      statusLabel: _statusLabel(account, _lastPayment(account)),
      icon: _iconFor(account.providerCode),
      onTap: () => _openAccount(account),
      onViewUsage: _tracksUsage(account.providerCode)
          ? () => AppNavigation.push(
                context,
                MonitoringTab(
                  focusMeterNumber: account.accountNumber,
                  focusProviderCode: account.providerCode,
                ),
              )
          : null,
    );
  }

  String _amountLabel(Transaction? tx) {
    if (tx == null) return 'Pay';
    return 'MWK ${tx.amount.toStringAsFixed(0)}';
  }

  String _statusLabel(SavedAccount account, Transaction? tx) {
    final code = account.providerCode.toUpperCase();
    final prepaid = code.contains('ESCOM') || code.contains('PREPAID');
    if (tx == null) {
      return prepaid ? 'Buy a token when you need units' : 'Pay this account';
    }
    if (tx.status.toLowerCase() == 'failed') return 'Last payment did not complete';
    return prepaid ? 'Last token' : 'Last payment';
  }

  bool _tracksUsage(String code) {
    final c = code.toUpperCase();
    return c.contains('ESCOM') ||
        c.contains('ELEC') ||
        c.contains('PREPAID') ||
        c.contains('LWB') ||
        c.contains('BWB') ||
        c.contains('NRW') ||
        c.contains('WATER');
  }

  IconData _iconFor(String code) {
    final c = code.toUpperCase();
    if (c.contains('ESCOM') || c.contains('ELEC')) return Icons.bolt_rounded;
    if (c.contains('LWB') || c.contains('BWB') || c.contains('NRW') || c.contains('WATER')) {
      return Icons.water_drop_rounded;
    }
    if (c.contains('DSTV') || c.contains('GOTV') || c.contains('STAR') || c.contains('TV')) {
      return Icons.tv_rounded;
    }
    return Icons.receipt_long_rounded;
  }
}
