import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';

/// A reusable error recovery widget that shows an error state with a retry button.
/// Wrap page content with this widget to provide consistent error recovery UX.
class ErrorRecoveryWidget extends StatelessWidget {
  final String? title;
  final String? message;
  final String? retryLabel;
  final VoidCallback? onRetry;
  final IconData? icon;

  const ErrorRecoveryWidget({
    super.key,
    this.title,
    this.message,
    this.retryLabel,
    this.onRetry,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppTheme.error.withAlpha(20),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon ?? Icons.wifi_off_rounded,
                color: AppTheme.error,
                size: 34,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              title ?? 'Something went wrong',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1A1A1A),
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message ??
                  'We couldn\'t load this page. Please check your connection and try again.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color: AppTheme.textMuted,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 28),
              SizedBox(
                width: 180,
                child: ElevatedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(
                    retryLabel ?? 'Try Again',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Mixin that provides error recovery state management for StatefulWidgets.
/// Usage: add `with ErrorRecoveryMixin` to your State class.
mixin ErrorRecoveryMixin<T extends StatefulWidget> on State<T> {
  bool hasError = false;
  bool isLoading = false;
  String? errorMessage;
  int _retryCount = 0;
  static const int _maxRetries = 3;

  /// Call this to run an async operation with automatic error recovery.
  Future<void> runWithRecovery(
    Future<void> Function() operation, {
    String? errorMsg,
  }) async {
    if (!mounted) return;
    setState(() {
      isLoading = true;
      hasError = false;
      errorMessage = null;
    });
    try {
      await operation();
      if (mounted) {
        setState(() {
          isLoading = false;
          hasError = false;
          _retryCount = 0;
        });
      }
    } catch (e) {
      if (mounted) {
        _retryCount++;
        setState(() {
          isLoading = false;
          hasError = true;
          errorMessage = errorMsg ?? _friendlyError(e);
        });
      }
    }
  }

  /// Returns true if auto-retry is still available.
  bool get canAutoRetry => _retryCount < _maxRetries;

  void resetError() {
    if (mounted) {
      setState(() {
        hasError = false;
        errorMessage = null;
        _retryCount = 0;
      });
    }
  }

  String _friendlyError(Object e) {
    final msg = e.toString().toLowerCase();
    if (msg.contains('socket') ||
        msg.contains('network') ||
        msg.contains('connection') ||
        msg.contains('timeout')) {
      return 'Network error. Please check your connection and try again.';
    }
    if (msg.contains('unauthorized') || msg.contains('401')) {
      return 'Session expired. Please sign in again.';
    }
    if (msg.contains('server') || msg.contains('500')) {
      return 'Server error. Please try again in a moment.';
    }
    return 'Something went wrong. Please try again.';
  }
}
