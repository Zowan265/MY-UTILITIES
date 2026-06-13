import 'package:flutter/material.dart';
import '../utils/ios_ui.dart';
import '../widgets/app_background.dart';
import '../widgets/smart_pay_nav_bar.dart';
import 'home_tab.dart';
import 'services_tab.dart';
import 'history_tab.dart';
import 'requests_tab.dart';
import 'profile_tab.dart';
import '../utils/admin_navigation.dart';
import '../widgets/quick_pay_sheet.dart';

/// Single navigation shell for iOS and Android.
class MainScreen extends StatefulWidget {
  final bool openAdminOnLaunch;

  const MainScreen({super.key, this.openAdminOnLaunch = false});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  int _currentIndex = 0;
  double _tabPosition = 0;
  late final PageController _pageController;

  void _onNavigateToTab(int index) => _goToTab(index);

  late final List<Widget> _tabs = <Widget>[
    HomeTab(onNavigateToTab: _onNavigateToTab),
    const ServicesTab(),
    const HistoryTab(),
    const RequestsTab(),
    const ProfileTab(),
  ];

  void _openQuickPay() => showQuickPaySheet(context);

  void _onPageScroll() {
    final page = _pageController.page;
    if (page == null) return;
    setState(() => _tabPosition = page);
  }

  void _goToTab(int index) {
    if (index == _currentIndex) return;
    setState(() {
      _currentIndex = index;
      _tabPosition = index.toDouble();
    });
    _pageController.animateToPage(
      index,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  void initState() {
    super.initState();
    _pageController = PageController(initialPage: _currentIndex);
    _pageController.addListener(_onPageScroll);
    if (widget.openAdminOnLaunch) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) openAdminDashboard(context);
      });
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    applyIosSystemChrome(isDark: isDark);

    return AppBackground(
      subtle: true,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        extendBody: true,
        body: PageView(
          controller: _pageController,
          physics: const BouncingScrollPhysics(),
          onPageChanged: (index) => setState(() {
            _currentIndex = index;
            _tabPosition = index.toDouble();
          }),
          children: _tabs,
        ),
        bottomNavigationBar: SmartPayNavBar(
          currentIndex: _currentIndex,
          tabPosition: _tabPosition,
          onTap: _goToTab,
          onSwipeTab: _goToTab,
          onPayTap: _openQuickPay,
        ),
      ),
    );
  }
}
