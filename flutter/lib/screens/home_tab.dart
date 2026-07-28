import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart' hide Provider;
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../models/models.dart';
import '../utils/app_error.dart';
import '../utils/app_navigation.dart';
import '../theme/app_theme.dart';
import '../widgets/error_states.dart';
import '../widgets/dashboard/stats_hero_widget.dart';
import '../widgets/dashboard/service_grid_widget.dart';
import '../widgets/dashboard/recent_transactions_widget.dart';
import '../widgets/dashboard/promo_banner_widget.dart';
import '../widgets/more_services_sheet.dart';
import 'buy_token_screen.dart';
import 'rewards_tab.dart';
import 'history_tab.dart';

class HomeTab extends StatefulWidget {
  final Function(int)? onNavigateToTab;

  const HomeTab({super.key, this.onNavigateToTab});

  @override
  State<HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<HomeTab> {
  Map<String, dynamic> _stats = {};
  List<Transaction> _recentTransactions = [];
  List<Provider> _providers = [];
  bool _loading = true;
  bool _showPromo = true;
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

      if (mounted) {
        setState(() {
          _stats = results[0] as Map<String, dynamic>;
          _recentTransactions = (results[1] as List<Transaction>).take(5).toList();
          _providers = results[2] as List<Provider>;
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

  int get _txCount => (_stats['total_tokens'] as num?)?.toInt() ?? _recentTransactions.length;

  double _categorySpend(String type) {
    return _recentTransactions
        .where((t) {
          final c = t.providerCode.toUpperCase();
          if (type == 'electricity') return c.contains('ESCOM');
          if (type == 'water') return c.contains('LWB') || c.contains('BWB') || c.contains('NRWB');
          if (type == 'tv') return c.contains('DSTV') || c.contains('GOTV') || c.contains('STAR');
          return false;
        })
        .fold(0.0, (sum, t) => sum + t.amount);
  }

  void _navigateToBuyToken(String type, {String? providerCode}) {
    Provider provider;
    if (providerCode != null) {
      provider = _providers.firstWhere(
        (p) => p.code == providerCode,
        orElse: () => Provider(
          code: providerCode,
          name: providerCode == 'MRA' ? 'Malawi Revenue Authority' : providerCode,
          type: type,
          accountLabel: providerCode == 'MRA' ? 'Duty Payment Reference (PRN)' : null,
        ),
      );
    } else {
      provider = _providers.firstWhere(
        (p) => p.type == type,
        orElse: () => Provider(code: type.toUpperCase(), name: type, type: type),
      );
    }
    AppNavigation.push(context, BuyTokenScreen(provider: provider));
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
      backgroundColor: AppTheme.backgroundLight,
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
                                      _greeting(),
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 13,
                                        color: AppTheme.textMuted,
                                      ),
                                    ),
                                    Text(
                                      displayName,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF1A1A1A),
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
                                  gradient: const LinearGradient(colors: [Color(0xFF4F46E5), Color(0xFF3730A3)]),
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
                      SliverToBoxAdapter(
                        child: StatsHeroWidget(
                          monthSpent: _monthSpent,
                          txCount: _txCount,
                          electricitySpent: _categorySpend('electricity'),
                          waterSpent: _categorySpend('water'),
                          tvSpent: _categorySpend('tv'),
                          onViewAll: () => AppNavigation.push(context, const HistoryTab()),
                        ),
                      ),
                      if (_showPromo)
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 20),
                            child: PromoBannerWidget(
                              onClose: () => setState(() => _showPromo = false),
                              onInvite: () => AppNavigation.push(context, const RewardsTab()),
                            ),
                          ),
                        ),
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
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.only(top: 24, bottom: bottomPad),
                          child: RecentTransactionsWidget(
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
}
