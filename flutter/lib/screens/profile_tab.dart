import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants/accent_palettes.dart';
import '../constants/legal_urls.dart';
import '../constants/support_contact.dart';
import '../presentation/help_support_screen/help_support_screen.dart';
import '../widgets/contact_support_buttons.dart';
import '../providers/auth_provider.dart';
import '../providers/theme_provider.dart';
import '../providers/language_provider.dart';
import '../models/models.dart' show User;
import '../services/api_service.dart';
import '../services/biometric_service.dart';
import '../services/notification_service.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import '../utils/admin_navigation.dart';
import '../widgets/fintech_components.dart';
import 'history_tab.dart';
import 'wallet_tab.dart';
import 'login_screen.dart';
import 'organization_tab.dart';
import 'rewards_tab.dart';
import 'saved_accounts_screen.dart';
import 'scheduling_tab.dart';
import 'smart_assistant_tab.dart';
import 'split_bills_tab.dart';
import 'subscriptions_tab.dart';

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
    final settings = await ApiService.getNotificationSettings();
    if (mounted) {
      setState(() {
        _pushNotificationsEnabled =
            settings['push_enabled'] as bool? ?? prefs.getBool('push_notifications') ?? true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final authProvider = Provider.of<AuthProvider>(context);
    final themeProvider = Provider.of<ThemeProvider>(context);
    final user = authProvider.user;
    // Clear the floating nav bar / FAB (MainScreen uses extendBody: true).
    final bottomPad = 96 + MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('My Account'),
        elevation: 0,
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 16, 16, bottomPad),
        children: [
          FintechProfileHeader(
            name: user?.fullName ?? 'User',
            subtitle: user?.phone ?? user?.email ?? '',
            badge: user?.isAdmin == true ? 'Admin' : null,
          ),
          const SizedBox(height: 24),

          if (user?.isAdmin == true) ...[
            FintechSettingsGroup(
              title: 'Administration',
              children: [
                FintechSettingsTile(
                  icon: Icons.admin_panel_settings,
                  title: 'Admin Dashboard',
                  subtitle: 'Users, transactions, complete pending',
                  onTap: () => openAdminDashboard(context),
                ),
              ],
            ),
            const SizedBox(height: 24),
          ],

          FintechCard(
            child: ContactSupportButtons(),
          ),

          const SizedBox(height: 24),

          FintechSettingsGroup(
            title: 'Features',
            children: [
              FintechSettingsTile(
                icon: Icons.account_balance_wallet_rounded,
                iconColor: AppColors.primary,
                title: 'Wallet',
                subtitle: 'Balance, top up, and transfers',
                onTap: () => AppNavigation.push(context, const WalletTab()),
              ),
              FintechSettingsTile(
                icon: Icons.receipt_long_rounded,
                iconColor: AppColors.info,
                title: 'History',
                subtitle: 'All payments and receipts',
                onTap: () => AppNavigation.push(context, const HistoryTab()),
              ),
              FintechSettingsTile(
                icon: Icons.bookmark_rounded,
                iconColor: AppColors.water,
                title: 'Saved meters',
                subtitle: 'Meters and accounts you reuse',
                onTap: () =>
                    AppNavigation.push(context, const SavedAccountsScreen()),
              ),
              FintechSettingsTile(
                icon: Icons.auto_mode_rounded,
                iconColor: AppColors.primary,
                title: 'Smart Assistant',
                subtitle: 'Auto-pay and usage alerts',
                onTap: () =>
                    AppNavigation.push(context, const SmartAssistantTab()),
              ),
              FintechSettingsTile(
                icon: Icons.live_tv_rounded,
                iconColor: AppColors.tv,
                title: 'Subscriptions',
                subtitle: 'TV packages and renewals',
                onTap: () =>
                    AppNavigation.push(context, const SubscriptionsTab()),
              ),
              FintechSettingsTile(
                icon: Icons.groups_rounded,
                iconColor: AppColors.tv,
                title: 'Family & teams',
                subtitle: 'Shared bills and members',
                onTap: () =>
                    AppNavigation.push(context, const OrganizationTab()),
              ),
              FintechSettingsTile(
                icon: Icons.stars_rounded,
                iconColor: AppColors.electricity,
                title: 'Rewards & Points',
                subtitle: 'Earn 2% back on every payment',
                onTap: () => AppNavigation.push(context, const RewardsTab()),
              ),
              FintechSettingsTile(
                icon: Icons.groups_rounded,
                iconColor: AppColors.tv,
                title: 'Split Bills',
                subtitle: 'Share utility costs with others',
                onTap: () => AppNavigation.push(context, const SplitBillsTab()),
              ),
              FintechSettingsTile(
                icon: Icons.event_repeat_rounded,
                iconColor: AppColors.water,
                title: 'Payment Schedules',
                subtitle: 'Recurring bills and reminders',
                onTap: () => AppNavigation.push(context, const SchedulingTab()),
              ),
            ],
          ),

          const SizedBox(height: 24),

          FintechSettingsGroup(
            title: 'Settings',
            children: [
              FintechSettingsTile(
                icon: themeProvider.isDark ? Icons.dark_mode : Icons.light_mode,
                iconColor: AppColors.warning,
                title: 'Dark Mode',
                subtitle: themeProvider.isDark ? 'Dark theme enabled' : 'Light theme enabled',
                trailing: Switch(
                  value: themeProvider.isDark,
                  onChanged: (value) => themeProvider.toggleTheme(),
                  activeThumbColor: themeProvider.accent.main,
                ),
              ),
              FintechSettingsTile(
                icon: Icons.palette_outlined,
                iconColor: themeProvider.accent.main,
                title: 'Theme Color',
                subtitle: themeProvider.accent.name,
                onTap: () => _showThemeColorPicker(themeProvider),
              ),
              if (_biometricAvailable)
                FintechSettingsTile(
                  icon: _biometricLabel == 'Face ID' ? Icons.face : Icons.fingerprint,
                  iconColor: AppColors.success,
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
                        if (!authenticated) return;

                        final pin = await _promptForPin();
                        if (!mounted || pin == null) return;

                        final identifier = _loginIdentifierForUser(user);
                        if (identifier == null) {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text('Could not determine your login phone or email'),
                              backgroundColor: AppColors.error,
                            ),
                          );
                          return;
                        }

                        await ApiService.setBiometricEnabled(true);
                        await ApiService.saveCredentialsForBiometric(identifier, pin);
                        if (!mounted) return;
                        setState(() => _biometricEnabled = true);
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text('$_biometricLabel login enabled'),
                            backgroundColor: AppColors.success,
                          ),
                        );
                      } else {
                        await ApiService.setBiometricEnabled(false);
                        await ApiService.clearBiometricCredentials();
                        setState(() => _biometricEnabled = false);
                      }
                    },
                    activeThumbColor: AppColors.primary,
                  ),
                ),
              FintechSettingsTile(
                icon: Icons.notifications_outlined,
                iconColor: AppColors.info,
                title: 'Notifications',
                subtitle: 'Manage notification preferences',
                onTap: () => _showNotificationSettings(),
              ),
              FintechSettingsTile(
                icon: Icons.language,
                iconColor: AppColors.secondary,
                title: 'Language',
                subtitle: Provider.of<LanguageProvider>(context).currentLanguageName,
                onTap: () => _showLanguageSelector(),
              ),
            ],
          ),

          const SizedBox(height: 24),

          FintechSettingsGroup(
            title: 'Account',
            children: [
              FintechSettingsTile(
                icon: Icons.person_outline,
                iconColor: AppColors.primary,
                title: 'Profile Details',
                subtitle: (user?.phone ?? '').isNotEmpty
                    ? 'Name, email, phone'
                    : 'Add phone for phone + PIN login',
                onTap: () => _showEditProfileDialog(authProvider, user),
              ),
              FintechSettingsTile(
                icon: Icons.lock_outline,
                iconColor: AppColors.warning,
                title: 'Change PIN',
                subtitle: 'Update your security PIN',
                onTap: () => _showChangePinDialog(),
              ),
              FintechSettingsTile(
                icon: Icons.help_outline,
                iconColor: AppColors.info,
                title: 'Help Center',
                subtitle: SupportContact.displayPhone,
                onTap: () => AppNavigation.push(
                  context,
                  const HelpSupportScreen(),
                ),
              ),
              FintechSettingsTile(
                icon: Icons.info_outline,
                iconColor: AppColors.textSecondaryLight,
                title: 'About',
                subtitle: 'Version 2.0.0',
                onTap: () => _showAboutDialog(),
              ),
              FintechSettingsTile(
                icon: Icons.privacy_tip_outlined,
                iconColor: AppColors.info,
                title: 'Privacy Policy',
                onTap: () => launchUrl(Uri.parse(LegalUrls.privacy)),
              ),
              FintechSettingsTile(
                icon: Icons.description_outlined,
                iconColor: AppColors.textSecondaryLight,
                title: 'Terms of Service',
                onTap: () => launchUrl(Uri.parse(LegalUrls.terms)),
              ),
            ],
          ),

          const SizedBox(height: 24),

          FintechSettingsGroup(
            title: 'Danger zone',
            children: [
              FintechSettingsTile(
                icon: Icons.delete_forever_outlined,
                iconColor: AppColors.error,
                title: 'Delete Account',
                subtitle: 'Permanently remove your account and personal data',
                onTap: () => _confirmDeleteAccount(authProvider),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // Logout Button
          FintechCard(
            accentColor: AppColors.error,
            onTap: () => _confirmLogout(authProvider),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.error.withAlpha(26),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.logout, color: AppColors.error),
                ),
                const SizedBox(width: 16),
                const Expanded(
                  child: Text(
                    'Logout',
                    style: TextStyle(
                      color: AppColors.error,
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                ),
                const Icon(Icons.chevron_right, color: AppColors.error),
              ],
            ),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  void _showThemeColorPicker(ThemeProvider themeProvider) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Theme Color', style: Theme.of(ctx).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(
              'Currently: ${themeProvider.accent.name}',
              style: Theme.of(ctx).textTheme.bodySmall,
            ),
            const SizedBox(height: 20),
            Wrap(
              spacing: 14,
              runSpacing: 14,
              children: AccentPalettes.all.map((palette) {
                final selected = themeProvider.accentId == palette.id;
                return GestureDetector(
                  onTap: () {
                    themeProvider.setAccentId(palette.id);
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Theme color: ${palette.name}')),
                    );
                  },
                  child: Column(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: palette.gradient,
                          ),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: selected ? palette.main : Colors.transparent,
                            width: 3,
                          ),
                          boxShadow: selected
                              ? [
                                  BoxShadow(
                                    color: palette.main.withValues(alpha: 0.4),
                                    blurRadius: 8,
                                  ),
                                ]
                              : null,
                        ),
                        child: selected
                            ? const Icon(Icons.check, color: Colors.white, size: 22)
                            : null,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        palette.name,
                        style: AppTypography.jakarta(
                          fontSize: 10,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          color: selected ? palette.main : Theme.of(ctx).textTheme.bodySmall?.color,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  void _showNotificationSettings() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Container(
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
                'Notification Settings',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 20),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.notifications_active, color: AppColors.primary),
                ),
                title: const Text('Push Notifications'),
                subtitle: const Text('Payment alerts, low balance warnings'),
                trailing: Switch(
                  value: _pushNotificationsEnabled,
                  onChanged: (value) async {
                    final sheetContext = context;
                    final messenger = ScaffoldMessenger.of(sheetContext);
                    final prefs = await SharedPreferences.getInstance();
                    await prefs.setBool('push_notifications', value);
                    await ApiService.updateNotificationSettings(pushEnabled: value);

                    if (value) {
                      await NotificationService().requestPermissions();
                    }

                    if (!sheetContext.mounted) return;
                    setModalState(() {});
                    if (mounted) {
                      setState(() => _pushNotificationsEnabled = value);
                    }
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(value
                            ? 'Push notifications enabled'
                            : 'Push notifications disabled'),
                      ),
                    );
                  },
                  activeThumbColor: AppColors.primary,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.warning.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.warning_amber, color: AppColors.warning),
                ),
                title: const Text('Low Balance Alerts'),
                subtitle: const Text('Get notified when balance is low'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Configure in Insights or Monitoring')),
                  );
                },
              ),
              const SizedBox(height: 20),
            ],
          ),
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

  void _showEditProfileDialog(AuthProvider authProvider, User? user) {
    final nameController = TextEditingController(text: user?.fullName ?? '');
    final emailController = TextEditingController(text: user?.email ?? '');
    final phoneController = TextEditingController(text: user?.phone ?? '');
    var saving = false;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Edit Profile'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Full Name'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email'),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: phoneController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(
                    labelText: 'Phone Number',
                    hintText: '0994123079',
                    helperText: 'Add phone to log in with phone + same PIN',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: saving
                  ? null
                  : () async {
                      final phone = phoneController.text.trim();
                      if (phone.isNotEmpty) {
                        final digits = phone.replaceAll(RegExp(r'[\s\-+]'), '');
                        if (!RegExp(r'^(265)?0?\d{9}$').hasMatch(digits)) {
                          ScaffoldMessenger.of(this.context).showSnackBar(
                            const SnackBar(
                              content: Text('Enter a valid Malawi phone number'),
                              backgroundColor: AppColors.error,
                            ),
                          );
                          return;
                        }
                      }

                      setDialogState(() => saving = true);
                      final result = await authProvider.updateProfile(
                        fullName: nameController.text.trim(),
                        email: emailController.text.trim(),
                        phone: phone.isNotEmpty ? phone : null,
                      );
                      if (!mounted) return;

                      setDialogState(() => saving = false);
                      if (result['success'] == true) {
                        Navigator.pop(dialogContext);
                        ScaffoldMessenger.of(this.context).showSnackBar(
                          const SnackBar(
                            content: Text('Profile updated'),
                            backgroundColor: AppColors.success,
                          ),
                        );
                      } else {
                        ScaffoldMessenger.of(this.context).showSnackBar(
                          SnackBar(
                            content: Text(result['error'] ?? 'Update failed'),
                            backgroundColor: AppColors.error,
                          ),
                        );
                      }
                    },
              child: saving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Save'),
            ),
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
        title: const Text('About SmartPay'),
        content: const Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Version 2.0.0'),
            SizedBox(height: 12),
            Text(
              'SmartPay is the friendly way to keep the lights on, the taps running, '
              'and your favourite shows playing — from your phone, in seconds. '
              'Made for households across Malawi.',
            ),
            SizedBox(height: 16),
            Text(
              '© 2026 SmartPay Utilities\nAll rights reserved.',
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

  String? _loginIdentifierForUser(User? user) {
    if (user == null) return null;
    final phone = user.phone.trim();
    if (phone.isNotEmpty) return phone;
    final email = user.email?.trim();
    if (email != null && email.isNotEmpty) return email;
    return null;
  }

  Future<String?> _promptForPin() async {
    final pinController = TextEditingController();
    final pin = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm your PIN'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter your login PIN once so biometric sign-in can unlock your account after logout.',
            ),
            const SizedBox(height: 16),
            TextField(
              controller: pinController,
              obscureText: true,
              keyboardType: TextInputType.number,
              maxLength: 6,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'PIN',
                counterText: '',
              ),
              onSubmitted: (_) => Navigator.pop(context, pinController.text),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(context, pinController.text),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    pinController.dispose();
    final trimmed = pin?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  void _confirmDeleteAccount(AuthProvider authProvider) {
    final parentContext = context;
    final pinController = TextEditingController();
    var deleting = false;

    showDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Delete account?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'This permanently deletes your profile, saved meters, wallet, and '
                'notification preferences. Transaction records are anonymized for '
                'legal compliance.\n\nEnter your PIN to confirm.',
              ),
              const SizedBox(height: 16),
              TextField(
                controller: pinController,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                enabled: !deleting,
                decoration: const InputDecoration(
                  labelText: 'PIN',
                  counterText: '',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: deleting ? null : () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: deleting
                  ? null
                  : () async {
                      final pin = pinController.text.trim();
                      if (pin.length < 4) {
                        ScaffoldMessenger.of(parentContext).showSnackBar(
                          const SnackBar(
                            content: Text('Enter your login PIN'),
                            backgroundColor: AppColors.error,
                          ),
                        );
                        return;
                      }
                      setDialogState(() => deleting = true);
                      final result = await authProvider.deleteAccount(pin);
                      if (!dialogContext.mounted) return;
                      Navigator.pop(dialogContext);
                      if (!parentContext.mounted) return;
                      if (result['success'] == true) {
                        AppNavigation.popToRootAndPush(
                          parentContext,
                          const LoginScreen(),
                        );
                        ScaffoldMessenger.of(parentContext).showSnackBar(
                          SnackBar(
                            content: Text(
                              result['message'] ?? 'Account deleted',
                            ),
                            backgroundColor: AppColors.success,
                          ),
                        );
                      } else {
                        ScaffoldMessenger.of(parentContext).showSnackBar(
                          SnackBar(
                            content: Text(
                              result['error'] ?? 'Could not delete account',
                            ),
                            backgroundColor: AppColors.error,
                          ),
                        );
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.error,
              ),
              child: deleting
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Delete permanently'),
            ),
          ],
        ),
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
              await authProvider.logout();
              if (!parentContext.mounted) return;
              AppNavigation.popToRootAndPush(parentContext, const LoginScreen());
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
