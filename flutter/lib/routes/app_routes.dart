import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../presentation/dashboard_screen/dashboard_screen.dart';
import '../presentation/electricity_payment_screen/electricity_payment_screen.dart';
import '../presentation/login_screen/login_screen.dart';
import '../presentation/register_screen/register_screen.dart';
import '../presentation/tv_subscription_screen/tv_subscription_screen.dart';
import '../presentation/water_payment_screen/water_payment_screen.dart';
import '../presentation/history_screen/history_screen.dart';
import '../presentation/profile_screen/profile_screen.dart';
import '../presentation/splash_screen/splash_screen.dart';
import '../presentation/airtime_screen/airtime_screen.dart';
import '../presentation/corporate_screen/corporate_screen.dart';
import '../presentation/more_services_screen/more_services_screen.dart';
import '../presentation/services_hub_screen/services_hub_screen.dart';
import '../presentation/admin_control_screen/admin_control_screen.dart';
import '../widgets/app_scaffold.dart';

class AppRoutes {
  static const String initial = '/';
  static const String splashScreen = '/';
  static const String loginScreen = '/login-screen';
  static const String registerScreen = '/register-screen';
  static const String dashboardScreen = '/dashboard-screen';
  static const String electricityPaymentScreen = '/electricity-payment-screen';
  static const String waterPaymentScreen = '/water-payment-screen';
  static const String tvSubscriptionScreen = '/tv-subscription-screen';
  static const String historyScreen = '/history-screen';
  static const String profileScreen = '/profile-screen';
  static const String helpSupportScreen = '/help-support-screen';
  static const String airtimeScreen = '/airtime-screen';
  static const String corporateScreen = '/corporate-screen';
  static const String moreServicesScreen = '/more-services-screen';
  static const String servicesHubScreen = '/services-hub-screen';
  static const String adminControlScreen = '/admin-control-screen';
}

final GoRouter appRouter = GoRouter(
  initialLocation: AppRoutes.initial,
  routes: [
    GoRoute(
      path: AppRoutes.initial,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const SplashScreen(),
        transitionDuration: const Duration(milliseconds: 280),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            ),
            child: child,
          );
        },
      ),
    ),
    GoRoute(
      path: AppRoutes.loginScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const LoginScreen(),
        transitionDuration: const Duration(milliseconds: 280),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            ),
            child: SlideTransition(
              position:
                  Tween<Offset>(
                    begin: const Offset(0.04, 0),
                    end: Offset.zero,
                  ).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ),
              child: child,
            ),
          );
        },
      ),
    ),
    GoRoute(
      path: AppRoutes.registerScreen,
      pageBuilder: (context, state) => CustomTransitionPage(
        key: state.pageKey,
        child: const RegisterScreen(),
        transitionDuration: const Duration(milliseconds: 280),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(
            opacity: CurvedAnimation(
              parent: animation,
              curve: Curves.easeOutCubic,
            ),
            child: SlideTransition(
              position:
                  Tween<Offset>(
                    begin: const Offset(0.04, 0),
                    end: Offset.zero,
                  ).animate(
                    CurvedAnimation(
                      parent: animation,
                      curve: Curves.easeOutCubic,
                    ),
                  ),
              child: child,
            ),
          );
        },
      ),
    ),
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return AppScaffold(navigationShell: navigationShell);
      },
      branches: [
        // Branch 0: Home / Dashboard
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.dashboardScreen,
              builder: (context, state) => const DashboardScreen(),
            ),
          ],
        ),
        // Branch 1: Services Hub
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.servicesHubScreen,
              builder: (context, state) => const ServicesHubScreen(),
              routes: [
                GoRoute(
                  path: 'electricity',
                  builder: (context, state) => const ElectricityPaymentScreen(),
                ),
                GoRoute(
                  path: 'water',
                  builder: (context, state) => const WaterPaymentScreen(),
                ),
                GoRoute(
                  path: 'tv',
                  builder: (context, state) => const TvSubscriptionScreen(),
                ),
                GoRoute(
                  path: 'airtime',
                  builder: (context, state) => const AirtimeScreen(),
                ),
                GoRoute(
                  path: 'more',
                  builder: (context, state) => const MoreServicesScreen(),
                ),
              ],
            ),
            GoRoute(
              path: AppRoutes.electricityPaymentScreen,
              builder: (context, state) => const ElectricityPaymentScreen(),
            ),
            GoRoute(
              path: AppRoutes.waterPaymentScreen,
              builder: (context, state) => const WaterPaymentScreen(),
            ),
            GoRoute(
              path: AppRoutes.tvSubscriptionScreen,
              builder: (context, state) => const TvSubscriptionScreen(),
            ),
            GoRoute(
              path: AppRoutes.airtimeScreen,
              builder: (context, state) => const AirtimeScreen(),
            ),
            GoRoute(
              path: AppRoutes.moreServicesScreen,
              builder: (context, state) => const MoreServicesScreen(),
            ),
          ],
        ),
        // Branch 2: Corporate
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.corporateScreen,
              builder: (context, state) => const CorporateScreen(),
            ),
          ],
        ),
        // Branch 3: History
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.historyScreen,
              builder: (context, state) => const HistoryScreen(),
            ),
          ],
        ),
        // Branch 4: Admin Control
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.adminControlScreen,
              builder: (context, state) => const AdminControlScreen(),
            ),
          ],
        ),
        // Branch 5: Profile
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: AppRoutes.profileScreen,
              builder: (context, state) => const ProfileScreen(),
            ),
          ],
        ),
      ],
    ),
  ],
);
