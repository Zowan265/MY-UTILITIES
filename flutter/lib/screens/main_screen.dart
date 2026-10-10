import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/models.dart';
import '../theme/app_theme.dart';
import '../utils/ios_ui.dart';
import '../widgets/app_background.dart';
import '../widgets/biller_picker_sheet.dart';
import '../widgets/session_activity_listener.dart';
import '../constants/support_contact.dart';
import '../widgets/smart_pay_nav_bar.dart';
import '../widgets/wallet_topup_sheet.dart';
import 'home_tab.dart';
import 'bills_tab.dart';
import 'monitoring_tab.dart';
import 'profile_tab.dart';
import 'buy_token_screen.dart';
import '../services/api_service.dart';
import '../utils/app_navigation.dart';

/// Home, Bills, center Pay, Usage, Account.
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;
  List<Provider> _providersCache = [];

  void _onNavigateToTab(int index) {
    setState(() => _currentIndex = index);
  }

  late final List<Widget> _tabs = <Widget>[
    HomeTab(onNavigateToTab: _onNavigateToTab),
    const BillsTab(),
    const MonitoringTab(),
    const ProfileTab(),
  ];

  @override
  void initState() {
    super.initState();
    _loadProviders();
  }

  Future<void> _loadProviders() async {
    try {
      final providers = await ApiService.getProviders();
      if (mounted) setState(() => _providersCache = providers);
    } catch (_) {}
  }

  Future<void> _openBillerPicker() async {
    var providers = _providersCache;
    if (providers.isEmpty) {
      providers = await ApiService.getProviders();
      if (mounted) setState(() => _providersCache = providers);
    }
    if (!mounted || providers.isEmpty) return;

    await showBillerPickerSheet(
      context,
      providers: List<Provider>.from(providers),
      onTopUp: () async {
        await showWalletTopUpAmountSheet(context);
      },
      onProviderSelected: (provider) {
        AppNavigation.push(context, BuyTokenScreen(provider: provider));
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    applyIosSystemChrome(isDark: isDark);

    return SessionActivityListener(
      child: AppBackground(
        subtle: true,
        child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true,
        body: Stack(
          children: [
            IndexedStack(index: _currentIndex, children: _tabs),
            Positioned(
              right: 16,
              bottom: 96,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FloatingActionButton.small(
                    heroTag: 'support-call',
                    backgroundColor: AppTheme.primary,
                    onPressed: () => launchUrl(Uri.parse(SupportContact.telUrl)),
                    child: const Icon(Icons.phone, color: Colors.white),
                  ),
                  const SizedBox(height: 8),
                  FloatingActionButton.small(
                    heroTag: 'support-whatsapp',
                    backgroundColor: const Color(0xFF25D366),
                    onPressed: () => launchUrl(
                      Uri.parse(
                        '${SupportContact.whatsAppUrl}?text=${Uri.encodeComponent(SupportContact.whatsAppPrefill)}',
                      ),
                      mode: LaunchMode.externalApplication,
                    ),
                    child: const Icon(Icons.chat_bubble_outline, color: Colors.white),
                  ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: SmartPayNavBar(
          currentIndex: _currentIndex,
          onTap: (i) => setState(() => _currentIndex = i),
          onPayTap: _openBillerPicker,
        ),
      ),
      ),
    );
  }
}
