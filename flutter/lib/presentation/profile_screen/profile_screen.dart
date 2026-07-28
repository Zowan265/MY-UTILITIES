import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/app_theme.dart';
import '../../routes/app_routes.dart';
import '../../services/supabase_service.dart';
import '../../services/theme_service.dart';
import '../../services/session_timeout_service.dart';
import '../saved_payment_methods_screen/saved_payment_methods_screen.dart';
import '../notifications_screen/notifications_screen.dart';
import '../payment_pin_screen/payment_pin_screen.dart';
import '../../services/payment_pin_service.dart';
import '../../services/biometric_service.dart';
import '../../services/low_balance_alert_service.dart';
import '../help_support_screen/help_support_screen.dart';
import '../onboarding_screen/onboarding_screen.dart';
import '../notification_preferences_screen/notification_preferences_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _isLoading = false;
  bool _notificationsEnabled = true;
  bool _biometricEnabled = false;
  bool _biometricAvailable = false;
  bool _lowBalanceAlertEnabled = true;
  double _lowBalanceThreshold = 5000.0;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    ThemeService.instance.addListener(_onThemeChanged);
  }

  @override
  void dispose() {
    ThemeService.instance.removeListener(_onThemeChanged);
    super.dispose();
  }

  void _onThemeChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadPreferences() async {
    final biometricEnabled = await BiometricService.instance
        .isBiometricEnabled();
    final biometricAvailable = await BiometricService.instance.isAvailable();
    final alertEnabled = await LowBalanceAlertService.instance.isAlertEnabled();
    final threshold = await LowBalanceAlertService.instance.getThreshold();
    if (mounted) {
      setState(() {
        _biometricEnabled = biometricEnabled;
        _biometricAvailable = biometricAvailable;
        _lowBalanceAlertEnabled = alertEnabled;
        _lowBalanceThreshold = threshold;
      });
    }
  }

  Future<void> _handleSignOut() async {
    setState(() => _isLoading = true);
    try {
      SessionTimeoutService.instance.stop();
      await SessionTimeoutService.instance.clearLastActivity();
      await SupabaseService.instance.signOut();
      if (mounted) context.go(AppRoutes.loginScreen);
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Sign out failed: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final svc = SupabaseService.instance;
    final displayName = svc.userDisplayName;
    final initials = svc.userInitials;
    final email = svc.userEmail;

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: SafeArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: Text(
                  'Profile',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF1A1A1A),
                  ),
                ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: _buildProfileCard(displayName, initials, email),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: _buildAccountSection(),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: _buildPreferencesSection(),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: _buildAppearanceSection(),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: _buildSecuritySection(),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
                child: _buildSupportSection(),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 100),
                child: _buildSignOutButton(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileCard(String displayName, String initials, String email) {
    final primary = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [primary.withAlpha(220), primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: primary.withAlpha(77),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: Colors.white.withAlpha(30),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withAlpha(77), width: 2),
            ),
            child: Center(
              child: Text(
                initials,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: Colors.white,
                ),
              ),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  displayName,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  email.isNotEmpty ? email : 'No email',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: Colors.white.withAlpha(178),
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(30),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    'SmartPay Member',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      color: Colors.white.withAlpha(204),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: const Icon(
              Icons.edit_outlined,
              color: Colors.white,
              size: 20,
            ),
            onPressed: () => _showEditProfileDialog(),
          ),
        ],
      ),
    );
  }

  Widget _buildAccountSection() {
    return _buildSection(
      title: 'Account',
      items: [
        _MenuItem(
          icon: Icons.person_outline_rounded,
          label: 'Personal Information',
          onTap: () => _showEditProfileDialog(),
        ),
        _MenuItem(
          icon: Icons.lock_outline_rounded,
          label: 'Change Password',
          onTap: () {},
        ),
        _MenuItem(
          icon: Icons.phone_outlined,
          label: 'Phone Number',
          trailing: Text(
            '+265 999 123 456',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              color: AppTheme.textMuted,
            ),
          ),
          onTap: () {},
        ),
        _MenuItem(
          icon: Icons.pin_outlined,
          label: 'Payment PIN',
          trailing: FutureBuilder<bool>(
            future: PaymentPinService.instance.isPinSet(),
            builder: (context, snap) => Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: (snap.data == true)
                    ? AppTheme.success.withAlpha(26)
                    : AppTheme.warning.withAlpha(26),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                (snap.data == true) ? 'Set' : 'Not Set',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: (snap.data == true)
                      ? AppTheme.success
                      : AppTheme.warning,
                ),
              ),
            ),
          ),
          onTap: () async {
            final pinSet = await PaymentPinService.instance.isPinSet();
            if (!mounted) return;
            await Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PaymentPinScreen(
                  mode: pinSet ? PinScreenMode.change : PinScreenMode.setup,
                ),
              ),
            );
            setState(() {});
          },
        ),
        _MenuItem(
          icon: Icons.credit_card_outlined,
          label: 'Payment Methods',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const SavedPaymentMethodsScreen(),
            ),
          ),
        ),
        _MenuItem(
          icon: Icons.notifications_outlined,
          label: 'Transaction Notifications',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const NotificationsScreen()),
          ),
          isLast: true,
        ),
      ],
    );
  }

  Widget _buildPreferencesSection() {
    return _buildSection(
      title: 'Preferences',
      items: [
        _MenuItem(
          icon: Icons.notifications_outlined,
          label: 'Notifications',
          trailing: Switch(
            value: _notificationsEnabled,
            onChanged: (v) => setState(() => _notificationsEnabled = v),
            activeThumbColor: Theme.of(context).colorScheme.primary,
          ),
          onTap: null,
        ),
        _MenuItem(
          icon: Icons.tune_rounded,
          label: 'Notification Preferences',
          trailing: const Icon(
            Icons.chevron_right_rounded,
            size: 18,
            color: Color(0xFFADB5BD),
          ),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const NotificationPreferencesScreen(),
            ),
          ),
        ),
        _MenuItem(
          icon: Icons.fingerprint_rounded,
          label: 'Biometric Payment Auth',
          trailing: _biometricAvailable
              ? Switch(
                  value: _biometricEnabled,
                  onChanged: (v) async {
                    await BiometricService.instance.setBiometricEnabled(v);
                    setState(() => _biometricEnabled = v);
                  },
                  activeThumbColor: Theme.of(context).colorScheme.primary,
                )
              : Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.textMuted.withAlpha(20),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Not available',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ),
          onTap: null,
        ),
        _MenuItem(
          icon: Icons.warning_amber_rounded,
          label: 'Low Balance Alert',
          trailing: Switch(
            value: _lowBalanceAlertEnabled,
            onChanged: (v) async {
              await LowBalanceAlertService.instance.setAlertEnabled(v);
              setState(() => _lowBalanceAlertEnabled = v);
            },
            activeThumbColor: Theme.of(context).colorScheme.primary,
          ),
          onTap: () => _showThresholdDialog(),
          isLast: true,
        ),
      ],
    );
  }

  Widget _buildAppearanceSection() {
    final ts = ThemeService.instance;
    return _buildSection(
      title: 'Appearance',
      items: [
        _MenuItem(
          icon: Icons.brightness_6_rounded,
          label: 'Theme Mode',
          trailing: Text(
            ts.themeModeName,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              color: AppTheme.textMuted,
            ),
          ),
          onTap: () => _showThemeModeDialog(),
        ),
        _MenuItem(
          icon: Icons.palette_outlined,
          label: 'Color Scheme',
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 16,
                height: 16,
                decoration: BoxDecoration(
                  color: ts.primaryColor,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                ts.schemeName,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  color: AppTheme.textMuted,
                ),
              ),
            ],
          ),
          onTap: () => _showColorSchemeDialog(),
          isLast: true,
        ),
      ],
    );
  }

  Widget _buildSecuritySection() {
    final timeoutMinutes = SessionTimeoutService.instance.timeoutMinutes;
    return _buildSection(
      title: 'Security',
      items: [
        _MenuItem(
          icon: Icons.timer_outlined,
          label: 'Session Timeout',
          trailing: Text(
            '${timeoutMinutes}m',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              color: AppTheme.textMuted,
            ),
          ),
          onTap: () => _showSessionTimeoutDialog(),
        ),
        _MenuItem(
          icon: Icons.tour_outlined,
          label: 'View Onboarding Tutorial',
          onTap: () async {
            await OnboardingService.reset();
            if (!mounted) return;
            showGeneralDialog(
              context: context,
              barrierDismissible: false,
              pageBuilder: (ctx, _, __) =>
                  OnboardingScreen(onComplete: () => Navigator.of(ctx).pop()),
            );
          },
          isLast: true,
        ),
      ],
    );
  }

  Widget _buildSupportSection() {
    return _buildSection(
      title: 'Support',
      items: [
        _MenuItem(
          icon: Icons.help_outline_rounded,
          label: 'Help & FAQ',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const HelpSupportScreen()),
          ),
        ),
        _MenuItem(
          icon: Icons.chat_bubble_outline_rounded,
          label: 'Contact Support',
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const HelpSupportScreen()),
          ),
        ),
        _MenuItem(
          icon: Icons.privacy_tip_outlined,
          label: 'Privacy Policy',
          onTap: () {},
          isLast: true,
        ),
      ],
    );
  }

  void _showThemeModeDialog() {
    final ts = ThemeService.instance;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Theme Mode',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: AppThemeMode.values.map((mode) {
            final names = {
              AppThemeMode.light: 'Light',
              AppThemeMode.dark: 'Dark',
              AppThemeMode.system: 'System Default',
            };
            final icons = {
              AppThemeMode.light: Icons.light_mode_rounded,
              AppThemeMode.dark: Icons.dark_mode_rounded,
              AppThemeMode.system: Icons.settings_brightness_rounded,
            };
            return ListTile(
              leading: Icon(
                icons[mode],
                color: Theme.of(context).colorScheme.primary,
              ),
              title: Text(
                names[mode]!,
                style: GoogleFonts.plusJakartaSans(fontSize: 14),
              ),
              trailing: ts.themeMode == mode
                  ? Icon(
                      Icons.check_rounded,
                      color: Theme.of(context).colorScheme.primary,
                    )
                  : null,
              onTap: () async {
                await ts.setThemeMode(mode);
                if (ctx.mounted) Navigator.pop(ctx);
                setState(() {});
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  void _showColorSchemeDialog() {
    final ts = ThemeService.instance;
    final schemes = {
      AppColorScheme.green: ('Forest Green', const Color(0xFF2E7D32)),
      AppColorScheme.blue: ('Ocean Blue', const Color(0xFF1565C0)),
      AppColorScheme.purple: ('Royal Purple', const Color(0xFF6D28D9)),
      AppColorScheme.orange: ('Amber Gold', const Color(0xFFD97706)),
    };
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Color Scheme',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: schemes.entries.map((entry) {
            final scheme = entry.key;
            final name = entry.value.$1;
            final color = entry.value.$2;
            return ListTile(
              leading: Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              title: Text(
                name,
                style: GoogleFonts.plusJakartaSans(fontSize: 14),
              ),
              trailing: ts.colorScheme == scheme
                  ? Icon(Icons.check_rounded, color: color)
                  : null,
              onTap: () async {
                await ts.setColorScheme(scheme);
                if (ctx.mounted) Navigator.pop(ctx);
                setState(() {});
              },
            );
          }).toList(),
        ),
      ),
    );
  }

  void _showSessionTimeoutDialog() {
    final options = [1, 2, 5, 10, 15, 30];
    final current = SessionTimeoutService.instance.timeoutMinutes;
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Session Timeout',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Auto-logout after inactivity:',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color: AppTheme.textMuted,
              ),
            ),
            const SizedBox(height: 8),
            ...options.map(
              (min) => ListTile(
                dense: true,
                title: Text(
                  '$min minute${min > 1 ? 's' : ''}',
                  style: GoogleFonts.plusJakartaSans(fontSize: 14),
                ),
                trailing: current == min
                    ? Icon(
                        Icons.check_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      )
                    : null,
                onTap: () async {
                  await SessionTimeoutService.instance.setTimeoutMinutes(min);
                  if (ctx.mounted) Navigator.pop(ctx);
                  setState(() {});
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showThresholdDialog() {
    final ctrl = TextEditingController(
      text: _lowBalanceThreshold.toInt().toString(),
    );
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Low Balance Threshold',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Alert when balance falls below:',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color: AppTheme.textMuted,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Amount (MWK)',
                prefixIcon: Icon(
                  Icons.account_balance_wallet_outlined,
                  size: 20,
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancel',
              style: GoogleFonts.plusJakartaSans(color: AppTheme.textMuted),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              final val = double.tryParse(ctrl.text);
              if (val != null && val > 0) {
                await LowBalanceAlertService.instance.setThreshold(val);
                setState(() => _lowBalanceThreshold = val);
              }
              if (ctx.mounted) Navigator.pop(ctx);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              'Save',
              style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSection({
    required String title,
    required List<_MenuItem> items,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 10),
          child: Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.textMuted,
              letterSpacing: 0.5,
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(10),
                blurRadius: 12,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: items.map((item) {
              return Column(
                children: [
                  ListTile(
                    leading: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: AppTheme.backgroundLight,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Icon(
                        item.icon,
                        size: 18,
                        color: const Color(0xFF424242),
                      ),
                    ),
                    title: Text(
                      item.label,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF1A1A1A),
                      ),
                    ),
                    trailing:
                        item.trailing ??
                        (item.onTap != null
                            ? const Icon(
                                Icons.chevron_right_rounded,
                                size: 20,
                                color: Color(0xFFBDBDBD),
                              )
                            : null),
                    onTap: item.onTap,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 2,
                    ),
                  ),
                  if (!item.isLast)
                    const Divider(
                      height: 1,
                      indent: 68,
                      color: Color(0xFFF0F0F0),
                    ),
                ],
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildSignOutButton() {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: _isLoading ? null : _handleSignOut,
        icon: _isLoading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.logout_rounded, size: 18),
        label: Text(
          'Sign Out',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppTheme.error,
          side: BorderSide(color: AppTheme.error.withAlpha(128)),
          padding: const EdgeInsets.symmetric(vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
    );
  }

  void _showEditProfileDialog() {
    final nameCtrl = TextEditingController(
      text: SupabaseService.instance.userDisplayName,
    );
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Edit Profile',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
        ),
        content: TextField(
          controller: nameCtrl,
          decoration: const InputDecoration(
            labelText: 'Full Name',
            prefixIcon: Icon(Icons.person_outline, size: 20),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(
              'Cancel',
              style: GoogleFonts.plusJakartaSans(color: AppTheme.textMuted),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              setState(() {});
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.primary,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              'Save',
              style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuItem {
  final IconData icon;
  final String label;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool isLast;

  const _MenuItem({
    required this.icon,
    required this.label,
    this.trailing,
    this.onTap,
    this.isLast = false,
  });
}
