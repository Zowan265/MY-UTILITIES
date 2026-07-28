import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../theme/app_theme.dart';

/// Service for managing low balance alerts
class LowBalanceAlertService {
  static LowBalanceAlertService? _instance;
  static LowBalanceAlertService get instance =>
      _instance ??= LowBalanceAlertService._();
  LowBalanceAlertService._();

  static const String _thresholdKey = 'smartpay_low_balance_threshold';
  static const String _alertEnabledKey = 'smartpay_low_balance_alert_enabled';
  static const double _defaultThreshold = 5000.0;

  Future<bool> isAlertEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_alertEnabledKey) ?? true;
  }

  Future<void> setAlertEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_alertEnabledKey, enabled);
  }

  Future<double> getThreshold() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble(_thresholdKey) ?? _defaultThreshold;
  }

  Future<void> setThreshold(double threshold) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_thresholdKey, threshold);
  }

  /// Check if balance is below threshold and show alert if needed
  Future<void> checkAndAlert(BuildContext context, double balance) async {
    final enabled = await isAlertEnabled();
    if (!enabled) return;
    final threshold = await getThreshold();
    if (balance < threshold && context.mounted) {
      _showLowBalanceSnackbar(context, balance, threshold);
    }
  }

  void _showLowBalanceSnackbar(
    BuildContext context,
    double balance,
    double threshold,
  ) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        duration: const Duration(seconds: 5),
        content: _LowBalanceBanner(balance: balance, threshold: threshold),
        behavior: SnackBarBehavior.floating,
        margin: const EdgeInsets.all(16),
      ),
    );
  }
}

class _LowBalanceBanner extends StatelessWidget {
  final double balance;
  final double threshold;

  const _LowBalanceBanner({required this.balance, required this.threshold});

  String _formatAmount(double amount) {
    final intPart = amount.toInt();
    final s = intPart.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buffer.write(',');
      buffer.write(s[i]);
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF3CD),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFFB300).withAlpha(100)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(20),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFFFFB300).withAlpha(30),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.warning_amber_rounded,
              color: Color(0xFFB45309),
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Low Balance Alert',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF92400E),
                  ),
                ),
                Text(
                  'Balance MWK ${_formatAmount(balance)} is below MWK ${_formatAmount(threshold)}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    color: const Color(0xFFB45309),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Widget to show persistent low balance warning on dashboard
class LowBalanceWarningWidget extends StatelessWidget {
  final double balance;
  final double threshold;
  final VoidCallback? onDismiss;

  const LowBalanceWarningWidget({
    required this.balance,
    required this.threshold,
    this.onDismiss,
    super.key,
  });

  String _formatAmount(double amount) {
    final intPart = amount.toInt();
    final s = intPart.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buffer.write(',');
      buffer.write(s[i]);
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(20, 12, 20, 0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppTheme.warning.withAlpha(15),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.warning.withAlpha(60)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: AppTheme.warning,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Low balance: MWK ${_formatAmount(balance)} (threshold: MWK ${_formatAmount(threshold)})',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppTheme.warning,
              ),
            ),
          ),
          if (onDismiss != null)
            GestureDetector(
              onTap: onDismiss,
              child: const Icon(
                Icons.close_rounded,
                size: 16,
                color: AppTheme.warning,
              ),
            ),
        ],
      ),
    );
  }
}
