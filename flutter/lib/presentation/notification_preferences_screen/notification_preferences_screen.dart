import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../theme/app_theme.dart';

class NotificationPreferencesScreen extends StatefulWidget {
  const NotificationPreferencesScreen({super.key});

  @override
  State<NotificationPreferencesScreen> createState() =>
      _NotificationPreferencesScreenState();
}

class _NotificationPreferencesScreenState
    extends State<NotificationPreferencesScreen> {
  // Notification Types
  bool _paymentAlerts = true;
  bool _transactionReceipts = true;
  bool _securityAlerts = true;
  bool _promotionalAlerts = false;
  bool _lowBalanceAlerts = true;
  bool _systemUpdates = false;

  // Frequency
  String _frequency = 'instant';

  // Delivery Channels
  bool _pushEnabled = true;
  bool _smsEnabled = false;
  bool _emailEnabled = true;

  bool _isSaving = false;

  static const _prefKeys = {
    'paymentAlerts': 'notif_pref_payment_alerts',
    'transactionReceipts': 'notif_pref_transaction_receipts',
    'securityAlerts': 'notif_pref_security_alerts',
    'promotionalAlerts': 'notif_pref_promotional_alerts',
    'lowBalanceAlerts': 'notif_pref_low_balance_alerts',
    'systemUpdates': 'notif_pref_system_updates',
    'frequency': 'notif_pref_frequency',
    'pushEnabled': 'notif_pref_push',
    'smsEnabled': 'notif_pref_sms',
    'emailEnabled': 'notif_pref_email',
  };

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _paymentAlerts = prefs.getBool(_prefKeys['paymentAlerts']!) ?? true;
        _transactionReceipts =
            prefs.getBool(_prefKeys['transactionReceipts']!) ?? true;
        _securityAlerts = prefs.getBool(_prefKeys['securityAlerts']!) ?? true;
        _promotionalAlerts =
            prefs.getBool(_prefKeys['promotionalAlerts']!) ?? false;
        _lowBalanceAlerts =
            prefs.getBool(_prefKeys['lowBalanceAlerts']!) ?? true;
        _systemUpdates = prefs.getBool(_prefKeys['systemUpdates']!) ?? false;
        _frequency = prefs.getString(_prefKeys['frequency']!) ?? 'instant';
        _pushEnabled = prefs.getBool(_prefKeys['pushEnabled']!) ?? true;
        _smsEnabled = prefs.getBool(_prefKeys['smsEnabled']!) ?? false;
        _emailEnabled = prefs.getBool(_prefKeys['emailEnabled']!) ?? true;
      });
    }
  }

  Future<void> _savePreferences() async {
    setState(() => _isSaving = true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefKeys['paymentAlerts']!, _paymentAlerts);
    await prefs.setBool(
      _prefKeys['transactionReceipts']!,
      _transactionReceipts,
    );
    await prefs.setBool(_prefKeys['securityAlerts']!, _securityAlerts);
    await prefs.setBool(_prefKeys['promotionalAlerts']!, _promotionalAlerts);
    await prefs.setBool(_prefKeys['lowBalanceAlerts']!, _lowBalanceAlerts);
    await prefs.setBool(_prefKeys['systemUpdates']!, _systemUpdates);
    await prefs.setString(_prefKeys['frequency']!, _frequency);
    await prefs.setBool(_prefKeys['pushEnabled']!, _pushEnabled);
    await prefs.setBool(_prefKeys['smsEnabled']!, _smsEnabled);
    await prefs.setBool(_prefKeys['emailEnabled']!, _emailEnabled);
    if (mounted) {
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Notification preferences saved',
            style: GoogleFonts.plusJakartaSans(fontSize: 13),
          ),
          backgroundColor: AppTheme.success,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: AppTheme.backgroundLight,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 18),
          color: const Color(0xFF1A1A1A),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Notification Preferences',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1A1A1A),
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton(
              onPressed: _isSaving ? null : _savePreferences,
              style: TextButton.styleFrom(
                backgroundColor: primary.withAlpha(20),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 6,
                ),
              ),
              child: _isSaving
                  ? SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: primary,
                      ),
                    )
                  : Text(
                      'Save',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: primary,
                      ),
                    ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          _buildSectionHeader(
            icon: Icons.notifications_active_outlined,
            title: 'Notification Types',
            subtitle: 'Choose which events trigger notifications',
          ),
          _buildCard([
            _buildTypeRow(
              icon: Icons.payment_rounded,
              iconColor: const Color(0xFF2563EB),
              iconBg: const Color(0xFFEFF6FF),
              label: 'Payment Alerts',
              subtitle: 'Confirmations and payment status updates',
              value: _paymentAlerts,
              onChanged: (v) => setState(() => _paymentAlerts = v),
            ),
            _buildDivider(),
            _buildTypeRow(
              icon: Icons.receipt_long_rounded,
              iconColor: const Color(0xFF059669),
              iconBg: const Color(0xFFECFDF5),
              label: 'Transaction Receipts',
              subtitle: 'Digital receipts after each transaction',
              value: _transactionReceipts,
              onChanged: (v) => setState(() => _transactionReceipts = v),
            ),
            _buildDivider(),
            _buildTypeRow(
              icon: Icons.security_rounded,
              iconColor: const Color(0xFFDC2626),
              iconBg: const Color(0xFFFEF2F2),
              label: 'Security Alerts',
              subtitle: 'Login attempts, PIN changes, suspicious activity',
              value: _securityAlerts,
              onChanged: (v) => setState(() => _securityAlerts = v),
            ),
            _buildDivider(),
            _buildTypeRow(
              icon: Icons.account_balance_wallet_outlined,
              iconColor: const Color(0xFFD97706),
              iconBg: const Color(0xFFFFFBEB),
              label: 'Low Balance Alerts',
              subtitle: 'Notify when wallet balance falls below threshold',
              value: _lowBalanceAlerts,
              onChanged: (v) => setState(() => _lowBalanceAlerts = v),
            ),
            _buildDivider(),
            _buildTypeRow(
              icon: Icons.campaign_outlined,
              iconColor: const Color(0xFF226D64),
              iconBg: const Color(0xFFEDF7F6),
              label: 'Promotional Offers',
              subtitle: 'Deals, cashback, and special offers',
              value: _promotionalAlerts,
              onChanged: (v) => setState(() => _promotionalAlerts = v),
            ),
            _buildDivider(),
            _buildTypeRow(
              icon: Icons.system_update_alt_rounded,
              iconColor: const Color(0xFF0891B2),
              iconBg: const Color(0xFFECFEFF),
              label: 'System Updates',
              subtitle: 'App updates and maintenance notices',
              value: _systemUpdates,
              onChanged: (v) => setState(() => _systemUpdates = v),
              isLast: true,
            ),
          ]),
          const SizedBox(height: 20),
          _buildSectionHeader(
            icon: Icons.schedule_rounded,
            title: 'Notification Frequency',
            subtitle: 'How often you receive non-critical notifications',
          ),
          _buildCard([
            _buildFrequencyOption(
              label: 'Instant',
              subtitle: 'Receive notifications as they happen',
              value: 'instant',
              icon: Icons.bolt_rounded,
            ),
            _buildDivider(),
            _buildFrequencyOption(
              label: 'Hourly Digest',
              subtitle: 'Bundled summary every hour',
              value: 'hourly',
              icon: Icons.hourglass_bottom_rounded,
            ),
            _buildDivider(),
            _buildFrequencyOption(
              label: 'Daily Summary',
              subtitle: 'One daily recap of all activity',
              value: 'daily',
              icon: Icons.today_rounded,
              isLast: true,
            ),
          ]),
          const SizedBox(height: 20),
          _buildSectionHeader(
            icon: Icons.send_rounded,
            title: 'Delivery Channels',
            subtitle: 'Where you receive your notifications',
          ),
          _buildCard([
            _buildChannelRow(
              icon: Icons.phone_android_rounded,
              iconColor: const Color(0xFF2563EB),
              iconBg: const Color(0xFFEFF6FF),
              label: 'Push Notifications',
              subtitle: 'In-app and device push alerts',
              value: _pushEnabled,
              onChanged: (v) => setState(() => _pushEnabled = v),
            ),
            _buildDivider(),
            _buildChannelRow(
              icon: Icons.sms_outlined,
              iconColor: const Color(0xFF059669),
              iconBg: const Color(0xFFECFDF5),
              label: 'SMS',
              subtitle: 'Text messages to your registered number',
              value: _smsEnabled,
              onChanged: (v) => setState(() => _smsEnabled = v),
            ),
            _buildDivider(),
            _buildChannelRow(
              icon: Icons.email_outlined,
              iconColor: const Color(0xFFD97706),
              iconBg: const Color(0xFFFFFBEB),
              label: 'Email',
              subtitle: 'Notifications sent to your email address',
              value: _emailEnabled,
              onChanged: (v) => setState(() => _emailEnabled = v),
              isLast: true,
            ),
          ]),
          const SizedBox(height: 20),
          _buildChannelWarning(),
        ],
      ),
    );
  }

  Widget _buildSectionHeader({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: primary.withAlpha(20),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1A1A1A),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: AppTheme.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCard(List<Widget> children) {
    return Container(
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
      child: Column(children: children),
    );
  }

  Widget _buildDivider() {
    return Divider(
      height: 1,
      thickness: 1,
      color: const Color(0xFFF3F4F6),
      indent: 60,
    );
  }

  Widget _buildTypeRow({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String label,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    bool isLast = false,
  }) {
    final primary = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 14, 12, isLast ? 14 : 14),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF1A1A1A),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    color: AppTheme.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: primary,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
        ],
      ),
    );
  }

  Widget _buildChannelRow({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String label,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
    bool isLast = false,
  }) {
    return _buildTypeRow(
      icon: icon,
      iconColor: iconColor,
      iconBg: iconBg,
      label: label,
      subtitle: subtitle,
      value: value,
      onChanged: onChanged,
      isLast: isLast,
    );
  }

  Widget _buildFrequencyOption({
    required String label,
    required String subtitle,
    required String value,
    required IconData icon,
    bool isLast = false,
  }) {
    final primary = Theme.of(context).colorScheme.primary;
    final isSelected = _frequency == value;
    return InkWell(
      onTap: () => setState(() => _frequency = value),
      borderRadius: BorderRadius.circular(isLast ? 0 : 0).copyWith(
        bottomLeft: isLast ? const Radius.circular(16) : Radius.zero,
        bottomRight: isLast ? const Radius.circular(16) : Radius.zero,
        topLeft: value == 'instant' ? const Radius.circular(16) : Radius.zero,
        topRight: value == 'instant' ? const Radius.circular(16) : Radius.zero,
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 14, 16, isLast ? 14 : 14),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: isSelected
                    ? primary.withAlpha(20)
                    : const Color(0xFFF3F4F6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                icon,
                size: 18,
                color: isSelected ? primary : AppTheme.textMuted,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isSelected ? primary : const Color(0xFF1A1A1A),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      color: AppTheme.textMuted,
                    ),
                  ),
                ],
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? primary : const Color(0xFFD1D5DB),
                  width: 2,
                ),
                color: isSelected ? primary : Colors.transparent,
              ),
              child: isSelected
                  ? const Icon(Icons.check, size: 12, color: Colors.white)
                  : null,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChannelWarning() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.info_outline_rounded,
            size: 16,
            color: Color(0xFFD97706),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Security alerts are always delivered via push notifications regardless of your channel settings to keep your account safe.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: const Color(0xFF92400E),
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
