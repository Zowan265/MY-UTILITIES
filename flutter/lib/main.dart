import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'utils/platform_utils.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'providers/auth_provider.dart';
import 'providers/theme_provider.dart';
import 'providers/language_provider.dart';
import 'services/api_service.dart';
import 'services/notification_service.dart';
import 'services/session_timeout_service.dart';
import 'services/payment_deep_link_service.dart';
import 'services/meter_alert_poller.dart';
import 'utils/theme.dart';
import 'utils/ios_ui.dart';
import 'screens/login_screen.dart';
import 'screens/splash_screen.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SessionTimeoutService.instance.initialize();

  NotificationService().initialize().catchError((Object e, StackTrace st) {
    debugPrint('Notification init skipped: $e');
  });

  if (isMobilePlatform) {
    await SystemChrome.setPreferredOrientations([
      DeviceOrientation.portraitUp,
      DeviceOrientation.portraitDown,
    ]);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
    ));
  }

  runApp(const MyUtilitiesApp());
}

class MyUtilitiesApp extends StatefulWidget {
  const MyUtilitiesApp({super.key});

  @override
  State<MyUtilitiesApp> createState() => _MyUtilitiesAppState();
}

class _MyUtilitiesAppState extends State<MyUtilitiesApp> {
  @override
  void initState() {
    super.initState();
    PaymentDeepLinkService.instance.init(rootNavigatorKey);
    NotificationService.onPayload = (payload) {
      final uri = Uri.tryParse(payload ?? '');
      if (uri == null) return;
      PaymentDeepLinkService.instance.openUri(uri);
    };
    MeterAlertPoller.instance.start();
    ApiService.onUnauthorized = _handleSessionExpired;
  }

  @override
  void dispose() {
    MeterAlertPoller.instance.stop();
    super.dispose();
  }

  /// Any authenticated request coming back 401 lands here: clear the stale
  /// session and drop the user back on the login screen, instead of leaving
  /// every open page stuck repeating its own "session expired" error.
  void _handleSessionExpired() {
    final navState = rootNavigatorKey.currentState;
    final context = navState?.context;
    if (context == null) return;
    Provider.of<AuthProvider>(context, listen: false).logout();
    navState!.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthProvider()),
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => LanguageProvider()..initialize()),
      ],
      child: Consumer2<ThemeProvider, LanguageProvider>(
        builder: (context, themeProvider, languageProvider, child) {
          final isDark = themeProvider.themeMode == ThemeMode.dark ||
              (themeProvider.themeMode == ThemeMode.system &&
                  WidgetsBinding.instance.platformDispatcher.platformBrightness ==
                      Brightness.dark);
          final accent = themeProvider.accent;
          if (isDark) {
            applyIosSystemChrome(isDark: isDark);
            SystemChrome.setSystemUIOverlayStyle(SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: Brightness.light,
              systemNavigationBarColor: AppColors.backgroundDark,
            ));
          } else {
            applyIosSystemChrome(isDark: isDark);
            SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
              statusBarColor: Colors.transparent,
              statusBarIconBrightness: Brightness.dark,
            ));
          }
          return MaterialApp(
            navigatorKey: rootNavigatorKey,
            title: 'SmartPay',
            debugShowCheckedModeBanner: false,
            themeMode: themeProvider.themeMode,
            theme: AppTheme.lightTheme(accent),
            darkTheme: AppTheme.darkTheme(accent),
            locale: languageProvider.locale,
            supportedLocales: LanguageProvider.supportedLocales,
            localeResolutionCallback: (locale, supported) {
              if (locale == null) return const Locale('en');
              for (final l in supported) {
                if (l.languageCode == locale.languageCode) return l;
              }
              return const Locale('en');
            },
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: const SplashScreen(),
          );
        },
      ),
    );
  }
}
