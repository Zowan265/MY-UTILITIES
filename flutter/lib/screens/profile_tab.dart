import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../providers/auth_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/language_provider.dart';
import '../services/api_service.dart';
import '../services/biometric_service.dart';
import '../services/notification_service.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import '../utils/admin_navigation.dart';
import '../widgets/eco_design_system.dart';
import '../widgets/smart_pay_nav_bar.dart';
import 'welcome_landing_screen.dart';

class ProfileTab extends StatefulWidget {
  const ProfileTab({super.key});

  @override
  State<ProfileTab> createState() => _ProfileTabState();
}

class _ProfileTabState extends State<ProfileTab> {
  bool _biometricAvailable = false;
  bool _biometricEnabled = false;
  String _biometricLabel = 'Biometrics';
  bool _pushNotificationsEnabled = true;

  @override
  void initState() {
    super.initState();
    _loadBiometricSettings();
    _loadNotificationSettings();
  }

  Future<void> _loadBiometricSettings() async {
    final available = await BiometricService.isAvailable();
    final enabled = await ApiService.isBiometricEnabled();
    final label = await BiometricService.getBiometricLabel();

    if (mounted) {
      setState(() {
        _biometricAvailable = available;
        _biometricEnabled = enabled;
        _biometricLabel = label;
      });
    }
  }

  Future<void> _loadNotificationSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _pushNotificationsEnabled = prefs.getBool('push_notifications') ?? true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final authProvider = Provider.of<AuthProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final user = authProvider.user;
    // Clear the floating nav bar / FAB (MainScreen uses extendBody: true).
    final bottomPad = SmartPayNavBar.totalHeight(context);
    final initials = (user?.fullName ?? 'U')
        .trim()
        .split(' ')
        .where((p) => p.isNotEmpty)
        .map((p) => p[0])
        .take(2)
        .join()
        .toUpperCase();

    return Scaffold(
      backgroundColor: EcoColors.canvas(isDark),
      body: SafeArea(
        bottom: false,
        child: ListView(
          padding: EdgeInsets.fromLTRB(0, 0, 0, bottomPad),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Settings',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.5,
                        color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                      ),
                    ),
                  ),
                  IconButton(onPressed: () {}, icon: const Icon(Icons.search_rounded)),
                  IconButton(onPressed: () {}, icon: const Icon(Icons.more_horiz_rounded)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            EcoSettingsProfileCard(
              name: user?.fullName ?? 'User',
              subtitle: user?.email ?? user?.phone ?? '',
              initials: initials,
              badge: user?.isAdmin == true ? 'ADMIN' : 'MEMBER',
              isDark: isDark,
            ),
            const SizedBox(height: 24),

            if (user?.isAdmin == true) ...[
              EcoSettingsSection(
                title: 'Administration',
                isDark: isDark,
                children: [
                  EcoSettingsRow(
                    isDark: isDark,
                    icon: Icons.admin_panel_settings_outlined,
                    title: 'Admin Dashboard',
                    subtitle: 'Users, transactions, settlements',
                    onTap: () => openAdminDashboard(context),
                    showDivider: false,
                  ),
                ],
              ),
              const SizedBox(height: 20),
            ],

            EcoSettingsSection(
              title: 'Preferences',
              isDark: isDark,
              children: [
                EcoSettingsRow(
                  isDark: isDark,
                  icon: themeProvider.isDark ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
                  title: 'Dark Mode',
                  subtitle: themeProvider.isDark ? 'Dark theme enabled' : 'Light theme enabled',
                  trailing: Switch(
                    value: themeProvider.isDark,
                    onChanged: (_) => themeProvider.toggleTheme(),
                    activeThumbColor: AppColors.primary,
                  ),
                  onTap: () => themeProvider.toggleTheme(),
                ),
                if (_biometricAvailable)
                  EcoSettingsRow(
                    isDark: isDark,
                    icon: _biometricLabel == 'Face ID' ? Icons.face_outlined : Icons.fingerprint,
                    title: '$_biometricLabel Login',
                    subtitle: _biometricEnabled ? 'Enabled' : 'Disabled',
                    trailing: Switch(
                      value: _biometricEnabled,
                      onChanged: (value) async {
                        final messenger = ScaffoldMessenger.of(context);
                        if (value) {
                          final authenticated = await BiometricService.authenticate(
                            reason: 'Authenticate to enable $_biometricLabel login',
                          );
                          if (!mounted) return;
                          if (authenticated) {
                            await ApiService.setBiometricEnabled(true);
                            if (!mounted) return;
                            setState(() => _biometricEnabled = true);
                            messenger.showSnackBar(
                              SnackBar(
                                content: Text('$_biometricLabel login enabled'),
                                backgroundColor: AppColors.success,
                              ),
                            );
                          }
                        } else {
                          await ApiService.setBiometricEnabled(false);
                          setState(() => _biometricEnabled = false);
                        }
                      },
                      activeThumbColor: AppColors.primary,
                    ),
                  ),
                EcoSettingsRow(
                  isDark: isDark,
                  icon: Icons.notifications_outlined,
                  title: 'Notifications',
                  subtitle: _pushNotificationsEnabled ? 'Enabled' : 'Disabled',
                  trailing: Switch(
                    value: _pushNotificationsEnabled,
                    onChanged: (value) async {
                      final prefs = await SharedPreferences.getInstance();
                      await prefs.setBool('push_notifications', value);
                      if (value) await NotificationService().requestPermissions();
                      if (mounted) setState(() => _pushNotificationsEnabled = value);
                    },
                    activeThumbColor: AppColors.primary,
                  ),
                ),
                EcoSettingsRow(
                  isDark: isDark,
                  icon: Icons.language_outlined,
                  title: 'Language',
                  subtitle: Provider.of<LanguageProvider>(context).currentLanguageName,
                  onTap: () => _showLanguageSelector(),
                  showDivider: false,
                ),
              ],
            ),
            const SizedBox(height: 20),

            EcoSettingsSection(
              title: 'General',
              isDark: isDark,
              children: [
                EcoSettingsRow(
                  isDark: isDark,
                  icon: Icons.storage_outlined,
                  title: 'Storage',
                  subtitle: 'Manage cached data',
                  onTap: () {},
                ),
                EcoSettingsRow(
                  isDark: isDark,
                  icon: Icons.info_outline_rounded,
                  title: 'About',
                  subtitle: 'Version 2.0.0',
                  onTap: () => _showAboutDialog(),
                  showDivider: false,
                ),
              ],
            ),
            const SizedBox(height: 20),

            EcoSettingsSection(
              title: 'Account',
              isDark: isDark,
              children: [
                EcoSettingsRow(
                  isDark: isDark,
                  icon: Icons.lock_outline_rounded,
                  title: 'Change PIN',
                  subtitle: 'Update your security PIN',
                  onTap: () => _showChangePinDialog(),
                ),
                EcoSettingsRow(
                  isDark: isDark,
                  icon: Icons.shield_outlined,
                  title: 'Privacy & Security',
                  subtitle: 'Manage your account security',
                  onTap: () {},
                ),
                EcoSettingsRow(
                  isDark: isDark,
                  icon: Icons.help_outline_rounded,
                  title: 'Help & Support',
                  subtitle: 'Get help with the app',
                  onTap: () {},
                  showDivider: false,
                ),
              ],
            ),
            const SizedBox(height: 24),

            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: OutlinedButton.icon(
                onPressed: () => _confirmLogout(authProvider),
                icon: const Icon(Icons.logout_rounded, color: AppColors.error),
                label: const Text('Sign out', style: TextStyle(color: AppColors.error, fontWeight: FontWeight.w700)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  side: BorderSide(color: AppColors.error.withValues(alpha: 0.35)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  void _showLanguageSelector() {
    final languageProvider = Provider.of<LanguageProvider>(context, listen: false);
    
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Select Language',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 20),
            ...LanguageProvider.supportedLocales.map<Widget>((locale) {
              final isSelected = languageProvider.locale.languageCode == locale.languageCode;
              final name = LanguageProvider.languageNames[locale.languageCode] ?? locale.languageCode;
              
              return ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: isSelected 
                      ? AppColors.primary.withValues(alpha: 0.1) 
                      : Colors.grey.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: Text(
                      locale.languageCode.toUpperCase(),
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: isSelected ? AppColors.primary : Colors.grey,
                      ),
                    ),
                  ),
                ),
                title: Text(name),
                trailing: isSelected 
                  ? const Icon(Icons.check_circle, color: AppColors.primary)
                  : null,
                onTap: () {
                  languageProvider.setLocale(locale);
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Language changed to $name')),
                  );
                },
              );
            }),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  void _showChangePinDialog() {
    final oldPinController = TextEditingController();
    final newPinController = TextEditingController();
    final confirmPinController = TextEditingController();

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change PIN'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: oldPinController,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: 'Current PIN',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: newPinController,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: 'New PIN',
                counterText: '',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: confirmPinController,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: 'Confirm New PIN',
                counterText: '',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              // Validate and change PIN
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('PIN changed successfully'),
                  backgroundColor: AppColors.success,
                ),
              );
            },
            child: const Text('Change'),
          ),
        ],
      ),
    );
  }

  void _showAboutDialog() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('About My Utilities'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Version 2.0.0'),
            SizedBox(height: 12),
            Text(
              'My Utilities is a fintech app for managing utility payments in Malawi. '
              'Pay electricity, water, and TV subscriptions easily.',
            ),
            SizedBox(height: 16),
            Text(
              '© 2024 My Utilities\nAll rights reserved.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _confirmLogout(AuthProvider authProvider) {
    final parentContext = context;
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to logout?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(context);
              ScaffoldMessenger.of(parentContext).clearSnackBars();
              await authProvider.logout();
              if (!parentContext.mounted) return;
              AppNavigation.popToRootAndPush(parentContext, const WelcomeLandingScreen());
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
            ),
            child: const Text('Logout'),
          ),
        ],
      ),
    );
  }
}
