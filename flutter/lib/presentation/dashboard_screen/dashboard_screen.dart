import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../routes/app_routes.dart';
import '../../services/supabase_service.dart';
import '../../services/low_balance_alert_service.dart'
    show LowBalanceAlertService, LowBalanceWarningWidget;
import '../../services/notification_service.dart';
import '../../theme/app_theme.dart';
import '../../widgets/error_recovery_widget.dart';
import './widgets/stats_hero_widget.dart';
import './widgets/promo_banner_widget.dart';
import './widgets/recent_transactions_widget.dart';
import './widgets/service_grid_widget.dart';
import '../notifications_screen/notifications_screen.dart';
import '../mra_tax_screen/mra_tax_screen.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  bool _showPromoBanner = true;
  int _unreadNotifications = 0;
  bool _showLowBalanceWarning = false;
  final double _currentBalance = 45250.0;
  double _lowBalanceThreshold = 5000.0;
  bool _hasError = false;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadDashboardData();
  }

  Future<void> _loadDashboardData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _hasError = false;
      _errorMessage = null;
    });
    try {
      await Future.wait([_loadUnreadCount(), _checkLowBalance()]);
      if (mounted) setState(() => _isLoading = false);
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = true;
          _errorMessage = 'Failed to load dashboard. Please try again.';
        });
      }
    }
  }

  Future<void> _loadUnreadCount() async {
    final count = await NotificationService.instance.unreadCount();
    if (mounted) setState(() => _unreadNotifications = count);
  }

  Future<void> _checkLowBalance() async {
    final enabled = await LowBalanceAlertService.instance.isAlertEnabled();
    final threshold = await LowBalanceAlertService.instance.getThreshold();
    if (mounted) {
      setState(() {
        _lowBalanceThreshold = threshold;
        _showLowBalanceWarning = enabled && _currentBalance < threshold;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final svc = SupabaseService.instance;
    final displayName = svc.userDisplayName;
    final initials = svc.userInitials;
    final now = DateTime.now();
    final hour = now.hour;
    String greeting;
    if (hour < 12) {
      greeting = 'Good morning';
    } else if (hour < 17) {
      greeting = 'Good afternoon';
    } else {
      greeting = 'Good evening';
    }

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: SafeArea(
        child: _hasError
            ? Column(
                children: [
                  _buildAppBar(greeting, displayName, initials),
                  Expanded(
                    child: ErrorRecoveryWidget(
                      title: 'Failed to load dashboard',
                      message: _errorMessage,
                      onRetry: _loadDashboardData,
                    ),
                  ),
                ],
              )
            : CustomScrollView(
                slivers: [
                  SliverToBoxAdapter(
                    child: _buildAppBar(greeting, displayName, initials),
                  ),
                  const SliverToBoxAdapter(child: StatsHeroWidget()),
                  if (_showLowBalanceWarning)
                    SliverToBoxAdapter(
                      child: LowBalanceWarningWidget(
                        balance: _currentBalance,
                        threshold: _lowBalanceThreshold,
                        onDismiss: () =>
                            setState(() => _showLowBalanceWarning = false),
                      ),
                    ),
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 24, 20, 0),
                      child: ServiceGridWidget(
                        onElectricityTap: () =>
                            context.go(AppRoutes.electricityPaymentScreen),
                        onWaterTap: () =>
                            context.go(AppRoutes.waterPaymentScreen),
                        onTvTap: () =>
                            context.go(AppRoutes.tvSubscriptionScreen),
                        onMraTaxTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const MraTaxScreen(),
                          ),
                        ),
                        onMoreTap: () =>
                            context.go(AppRoutes.moreServicesScreen),
                      ),
                    ),
                  ),
                  if (_showPromoBanner)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                        child: PromoBannerWidget(
                          onClose: () =>
                              setState(() => _showPromoBanner = false),
                        ),
                      ),
                    ),
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(20, 24, 20, 0),
                      child: RecentTransactionsWidget(),
                    ),
                  ),
                  const SliverToBoxAdapter(child: SizedBox(height: 100)),
                ],
              ),
      ),
    );
  }

  Widget _buildAppBar(String greeting, String displayName, String initials) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  greeting,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: AppTheme.textMuted,
                    fontWeight: FontWeight.w400,
                  ),
                ),
                Text(
                  displayName,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1A1A1A),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          GestureDetector(
            onTap: () async {
              await Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const NotificationsScreen()),
              );
              _loadUnreadCount();
            },
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(15),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  const Icon(
                    Icons.notifications_outlined,
                    size: 22,
                    color: Color(0xFF424242),
                  ),
                  if (_unreadNotifications > 0)
                    Positioned(
                      top: 8,
                      right: 8,
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: const BoxDecoration(
                          color: AppTheme.error,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: () => context.go(AppRoutes.profileScreen),
            child: Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF4F46E5), Color(0xFF3730A3)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Text(
                  initials,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
