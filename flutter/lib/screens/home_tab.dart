import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart' hide Provider;
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../models/models.dart';
import '../utils/admin_navigation.dart';
import '../utils/app_error.dart';
import '../utils/app_navigation.dart';
import '../utils/utility_billers.dart';
import '../theme/app_theme.dart';
import '../widgets/error_states.dart';
import '../widgets/dashboard/service_grid_widget.dart';
import '../widgets/dashboard/recent_transactions_widget.dart';
import '../widgets/more_services_sheet.dart';
import '../widgets/service_contract_card.dart';
import '../widgets/wallet_topup_sheet.dart';
import 'buy_token_screen.dart';
import 'history_tab.dart';
import 'monitoring_tab.dart';

class HomeTab extends StatefulWidget {
  final Function(int)? onNavigateToTab;

  const HomeTab({super.key, this.onNavigateToTab});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  Map<String, dynamic> _stats = {};
  Map<String, dynamic>? _wallet;
  List<Transaction> _recentTransactions = [];
  List<SavedAccount> _savedAccounts = [];
  List<Provider> _providers = [];
  bool _loading = true;
  AppError? _error;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        ApiService.getStats(),
        ApiService.getTransactions(),
        ApiService.getProviders(),
      ]);
      Map<String, dynamic>? wallet;
      List<SavedAccount> saved = [];
      try {
        wallet = await ApiService.getWallet();
      } catch (_) {}
      try {
        saved = await ApiService.getSavedAccounts();
      } catch (_) {}

      if (mounted) {
        setState(() {
          _stats = results[0] as Map<String, dynamic>;
          _recentTransactions = (results[1] as List<Transaction>).take(5).toList();
          _providers = results[2] as List<Provider>;
          _wallet = wallet;
          _savedAccounts = saved;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is ApiException ? e.error : AppError.fromException(e);
          _loading = false;
        });
      }
    }
  }

  double get _monthSpent => (_stats['total_spent'] as num?)?.toDouble() ?? 0;

  double? get _walletBalance => (_wallet?['balance'] as num?)?.toDouble();

  Future<void> _navigateToBuyToken(String type, {String? providerCode, String? account}) async {
    final Provider provider;
    if (providerCode != null) {
      provider = _providers.cast<Provider?>().firstWhere(
            (p) => p!.code == providerCode,
            orElse: () => null,
          ) ??
          UtilityBillers.ofType(type).cast<Provider?>().firstWhere(
            (p) => p!.code == providerCode,
            orElse: () => null,
          ) ??
          Provider(
            code: providerCode,
            name: providerCode == 'MRA' ? 'Malawi Revenue Authority' : providerCode,
            type: type,
            accountLabel: providerCode == 'MRA' ? 'PRN or TPIN' : null,
          );
    } else if (type == 'electricity' || type == 'water' || type == 'tv') {
      final options = UtilityBillers.ofType(type, _providers);
      if (options.isEmpty) return;
      if (options.length == 1) {
        provider = options.first;
      } else {
        final titles = {
          'electricity': 'Choose an ESCOM payment',
          'water': 'Choose a water board',
          'tv': 'Choose a TV package',
        };
        final subtitles = {
          'electricity': 'Prepaid tokens and postpaid account bills.',
          'water': 'Lilongwe, Blantyre, and Northern Region — prepaid or postpaid.',
          'tv': 'DStv, GOtv, or StarTimes.',
        };
        final picked = await showUtilityOptionsSheet(
          context,
          title: titles[type]!,
          subtitle: subtitles[type]!,
          providers: options,
        );
        if (picked == null || !mounted) return;
        provider = picked;
      }
    } else {
      provider = _providers.cast<Provider?>().firstWhere(
            (p) => p!.type == type,
            orElse: () => null,
          ) ??
          Provider(code: type.toUpperCase(), name: type, type: type);
    }
    if (!mounted) return;
    AppNavigation.push(
      context,
      BuyTokenScreen(provider: provider, prefilledAccount: account),
    );
  }

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _initials(String? name) {
    if (name == null || name.trim().isEmpty) return 'SP';
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first.substring(0, 1).toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthProvider>().user ?? ApiService.currentUser;
    final bottomPad = 96 + MediaQuery.of(context).padding.bottom;
    final displayName = user?.fullName.split(' ').first ?? 'User';

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: RefreshIndicator(
        onRefresh: _loadData,
        color: AppTheme.primary,
        child: _loading
            ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
            : _error != null
                ? ListView(
                    padding: EdgeInsets.fromLTRB(16, 60, 16, bottomPad),
                    children: [
                      SizedBox(
                        height: MediaQuery.of(context).size.height * 0.55,
                        child: AppErrorView(error: _error!, onRetry: _loadData),
                      ),
                    ],
                  )
                : CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.fromLTRB(20, MediaQuery.of(context).padding.top + 12, 20, 0),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${_greeting()}${displayName == 'User' ? '' : ', $displayName'}!',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 20,
                                        fontWeight: FontWeight.w800,
                                        color: AppTheme.textPrimaryColor(context),
                                      ),
                                    ),
                                    Text(
                                      'What should we keep running at home today?',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 13,
                                        color: AppTheme.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (ApiService.offlineMode)
                                Container(
                                  margin: const EdgeInsets.only(right: 8),
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: AppTheme.warning.withAlpha(51),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text('DEMO', style: GoogleFonts.plusJakartaSans(fontSize: 10, fontWeight: FontWeight.w700, color: AppTheme.warning)),
                                ),
                              Container(
                                width: 42,
                                height: 42,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(colors: [Color(0xFF226D64), Color(0xFF0F2E2B)]),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  _initials(user?.fullName),
                                  style: GoogleFonts.plusJakartaSans(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (user?.isAdmin == true)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                            child: Material(
                              color: AppTheme.primary.withAlpha(22),
                              borderRadius: BorderRadius.circular(16),
                              child: InkWell(
                                onTap: () => openAdminDashboard(context),
                                borderRadius: BorderRadius.circular(16),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 16,
                                    vertical: 14,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 40,
                                        height: 40,
                                        decoration: BoxDecoration(
                                          color: AppTheme.primary,
                                          borderRadius: BorderRadius.circular(12),
                                        ),
                                        child: const Icon(
                                          Icons.admin_panel_settings_rounded,
                                          color: Colors.white,
                                          size: 22,
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'Admin Dashboard',
                                              style: GoogleFonts.plusJakartaSans(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w700,
                                                color: AppTheme.textPrimaryColor(
                                                  context,
                                                ),
                                              ),
                                            ),
                                            Text(
                                              'Users, payments, and operations',
                                              style: GoogleFonts.plusJakartaSans(
                                                fontSize: 12,
                                                color: AppTheme.textMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      Icon(
                                        Icons.chevron_right_rounded,
                                        color: AppTheme.textMuted,
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      SliverToBoxAdapter(child: _walletCard(context)),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.only(top: 24),
                          child: ServiceGridWidget(
                            onElectricityTap: () => _navigateToBuyToken('electricity'),
                            onWaterTap: () => _navigateToBuyToken('water'),
                            onTvTap: () => _navigateToBuyToken('tv'),
                            onMraTaxTap: () => _navigateToBuyToken('tax', providerCode: 'MRA'),
                            onMoreTap: () => showMoreServicesSheet(context),
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(child: _servicesHeader(context)),
                      SliverToBoxAdapter(
                        child: Column(children: _serviceCards()),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.only(top: 12, bottom: bottomPad),
                          child: RecentTransactionsWidget(
                            title: 'Recent payments',
                            transactions: _recentTransactions,
                            onViewAll: () => AppNavigation.push(context, const HistoryTab()),
                          ),
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }

  Widget _walletCard(BuildContext context) {
    final balance = _walletBalance;
    final low = balance != null && balance < 2000;
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppTheme.primaryDark,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Available wallet balance',
            style: GoogleFonts.plusJakartaSans(fontSize: 13, color: Colors.white70),
          ),
          const SizedBox(height: 4),
          Text(
            balance == null ? '—' : 'MWK ${balance.toStringAsFixed(0)}',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            low
                ? 'Top up before the next token so the payment does not wait on a transfer.'
                : 'This month MWK ${_monthSpent.toStringAsFixed(0)} paid from SmartPay.',
            style: GoogleFonts.plusJakartaSans(fontSize: 13, color: Colors.white70),
          ),
          const SizedBox(height: 16),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppTheme.accent,
              foregroundColor: AppTheme.primaryDark,
            ),
            onPressed: () async {
              await showWalletTopUpAmountSheet(context);
              if (mounted) _loadData();
            },
            child: Text(
              'Top up',
              style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _servicesHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 24, 12, 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Saved accounts',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppTheme.textPrimaryColor(context),
              ),
            ),
          ),
          TextButton(
            onPressed: () => widget.onNavigateToTab?.call(1),
            child: Text(
              'See all',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color: AppTheme.primary,
              ),
            ),
          ),
        ],
      ),
    );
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

  List<Widget> _serviceCards() {
    if (_savedAccounts.isEmpty) {
      return [
        ServiceContractCard(
          title: 'Electricity',
          subtitle: 'ESCOM prepaid or postpaid',
          amountLabel: 'Pay',
          statusLabel: 'Choose a token or an account bill',
          icon: Icons.bolt_rounded,
          onTap: () => _navigateToBuyToken('electricity'),
        ),
        ServiceContractCard(
          title: 'Water',
          subtitle: 'LWB, BWB, and NRWB',
          amountLabel: 'Pay',
          statusLabel: 'Prepaid meter or postpaid account',
          icon: Icons.water_drop_rounded,
          onTap: () => _navigateToBuyToken('water'),
        ),
        ServiceContractCard(
          title: 'TV',
          subtitle: 'DStv, GOtv, or StarTimes',
          amountLabel: 'Pay',
          statusLabel: 'Renew a package',
          icon: Icons.tv_rounded,
          onTap: () => _navigateToBuyToken('tv'),
        ),
      ];
    }

    return _savedAccounts.take(4).map((account) {
      final last = _recentTransactions.cast<Transaction?>().firstWhere(
            (tx) =>
                tx!.accountNumber == account.accountNumber &&
                tx.providerCode.toUpperCase() == account.providerCode.toUpperCase(),
            orElse: () => null,
          );
      final code = account.providerCode.toUpperCase();
      final prepaid = code.contains('ESCOM') || code.contains('PREPAID');
      return ServiceContractCard(
        title: account.nickname?.trim().isNotEmpty == true
            ? account.nickname!
            : account.providerCode,
        subtitle: account.accountNumber,
        amountLabel: last == null ? 'Pay' : 'MWK ${last.amount.toStringAsFixed(0)}',
        statusLabel: prepaid ? 'Buy a token when you need units' : 'Pay this account',
        icon: code.contains('ESCOM')
            ? Icons.bolt_rounded
            : (code.contains('LWB') || code.contains('BWB') || code.contains('NRW'))
                ? Icons.water_drop_rounded
                : Icons.receipt_long_rounded,
        onTap: () => _navigateToBuyToken(
          'utility',
          providerCode: account.providerCode,
          account: account.accountNumber,
        ),
        onViewUsage: _tracksUsage(code)
            ? () => AppNavigation.push(
                  context,
                  MonitoringTab(
                    focusMeterNumber: account.accountNumber,
                    focusProviderCode: account.providerCode,
                  ),
                )
            : null,
      );
    }).toList();
  }
}
