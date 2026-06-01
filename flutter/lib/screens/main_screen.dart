import 'package:flutter/material.dart';
import '../utils/ios_ui.dart';
import '../utils/theme.dart';
import '../widgets/app_background.dart';
import '../widgets/smart_pay_nav_bar.dart';
import 'home_tab.dart';
import 'services_tab.dart';
import 'history_tab.dart';
import 'smart_assistant_tab.dart';
import 'profile_tab.dart';
import 'buy_token_screen.dart';
import '../services/api_service.dart';
import '../utils/app_navigation.dart';

/// Single navigation shell for iOS and Android.
class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;

  void _onNavigateToTab(int index) {
    setState(() => _currentIndex = index);
  }

  late final List<Widget> _tabs = <Widget>[
    HomeTab(onNavigateToTab: _onNavigateToTab),
    const ServicesTab(),
    const HistoryTab(),
    const SmartAssistantTab(),
    const ProfileTab(),
  ];

  Future<void> _openQuickPay() async {
    final providers = await ApiService.getProviders();
    if (!mounted || providers.isEmpty) return;
    final electricity = providers.where((p) => p.type == 'electricity');
    final provider = electricity.isNotEmpty ? electricity.first : providers.first;
    await AppNavigation.push(
      context,
      BuyTokenScreen(provider: provider),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    applyIosSystemChrome(isDark: isDark);

    final body = IndexedStack(index: _currentIndex, children: _tabs);

    return AppBackground(
      subtle: true,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true,
        body: Stack(
          fit: StackFit.expand,
          children: [
            body,
            Positioned(
              right: 24,
              bottom: 96 + MediaQuery.of(context).padding.bottom,
              child: FloatingActionButton.extended(
                onPressed: _openQuickPay,
                backgroundColor: AppColors.primary,
                elevation: 4,
                icon: const Icon(Icons.bolt, color: Colors.white),
                label: const Text(
                  'Pay',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ],
        ),
        bottomNavigationBar: SmartPayNavBar(
          currentIndex: _currentIndex,
          onTap: (i) => setState(() => _currentIndex = i),
        ),
      ),
    );
  }
}
