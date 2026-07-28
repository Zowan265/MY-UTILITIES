import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../services/payment_pin_service.dart';
import '../../services/biometric_service.dart';
import '../../theme/app_theme.dart';
import '../payment_pin_screen/payment_pin_screen.dart';

/// Shows payment authorization dialog — tries biometric first, falls back to PIN.
/// Returns true if authorized, false/null if cancelled.
Future<bool> showPaymentAuthDialog(
  BuildContext context, {
  String? description,
}) async {
  final biometricService = BiometricService.instance;
  final biometricEnabled = await biometricService.isBiometricEnabled();
  final biometricAvailable = await biometricService.isAvailable();

  // Try biometric first if enabled and available
  if (biometricEnabled && biometricAvailable) {
    final biometricResult = await biometricService.authenticate(
      reason: description ?? 'Authenticate to authorize payment',
    );
    if (biometricResult) return true;
    // If biometric fails/cancelled, fall through to PIN
  }

  // Fall back to PIN
  return showPaymentPinDialog(context);
}

/// Shows a bottom-sheet PIN entry dialog.
/// Returns true if PIN verified, false/null if cancelled.
Future<bool> showPaymentPinDialog(BuildContext context) async {
  final pinSet = await PaymentPinService.instance.isPinSet();
  if (!pinSet) {
    final result = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const PaymentPinScreen(mode: PinScreenMode.setup),
      ),
    );
    return result == true;
  }

  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _PinEntrySheet(),
  );
  return result == true;
}

class _PinEntrySheet extends StatefulWidget {
  const _PinEntrySheet();

  @override
  State<_PinEntrySheet> createState() => _PinEntrySheetState();
}

class _PinEntrySheetState extends State<_PinEntrySheet>
    with SingleTickerProviderStateMixin {
  final List<String> _pin = [];
  bool _hasError = false;
  bool _isLoading = false;
  late AnimationController _shakeController;
  late Animation<double> _shakeAnimation;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _shakeAnimation = Tween<double>(begin: 0, end: 1).animate(
      CurvedAnimation(parent: _shakeController, curve: Curves.elasticIn),
    );
    _tryBiometricOnOpen();
  }

  Future<void> _tryBiometricOnOpen() async {
    final biometricService = BiometricService.instance;
    final enabled = await biometricService.isBiometricEnabled();
    final available = await biometricService.isAvailable();
    if (enabled && available && mounted) {
      final ok = await biometricService.authenticate(
        reason: 'Authenticate to authorize payment',
      );
      if (ok && mounted) Navigator.of(context).pop(true);
    }
  }

  @override
  void dispose() {
    _shakeController.dispose();
    super.dispose();
  }

  void _onKeyTap(String key) {
    if (_pin.length >= 4 || _isLoading) return;
    setState(() {
      _hasError = false;
      _pin.add(key);
    });
    if (_pin.length == 4) _verify();
  }

  void _onDelete() {
    if (_pin.isEmpty) return;
    setState(() {
      _hasError = false;
      _pin.removeLast();
    });
  }

  Future<void> _verify() async {
    setState(() => _isLoading = true);
    await Future.delayed(const Duration(milliseconds: 300));
    final ok = await PaymentPinService.instance.verifyPin(_pin.join());
    if (mounted) {
      setState(() => _isLoading = false);
      if (ok) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _hasError = true;
          _pin.clear();
        });
        _shakeController.forward(from: 0);
      }
    }
  }

  Future<void> _useBiometric() async {
    final ok = await BiometricService.instance.authenticate(
      reason: 'Authenticate to authorize payment',
    );
    if (ok && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: const Color(0xFFE0E0E0),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 24),
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFF2E7D32), Color(0xFF43A047)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: AppTheme.primary.withAlpha(60),
                  blurRadius: 16,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: const Icon(
              Icons.lock_rounded,
              color: Colors.white,
              size: 26,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Enter Payment PIN',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1A1A1A),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Enter your 4-digit PIN to authorize',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: AppTheme.textMuted,
            ),
          ),
          const SizedBox(height: 28),
          AnimatedBuilder(
            animation: _shakeAnimation,
            builder: (context, child) {
              final offset = _hasError
                  ? 8.0 * (0.5 - (_shakeAnimation.value - 0.5).abs())
                  : 0.0;
              return Transform.translate(
                offset: Offset(offset * 10, 0),
                child: child,
              );
            },
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(4, (i) {
                final filled = i < _pin.length;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  margin: const EdgeInsets.symmetric(horizontal: 10),
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _hasError
                        ? AppTheme.error
                        : filled
                        ? AppTheme.primary
                        : Colors.transparent,
                    border: Border.all(
                      color: _hasError
                          ? AppTheme.error
                          : filled
                          ? AppTheme.primary
                          : const Color(0xFFBDBDBD),
                      width: 2,
                    ),
                  ),
                );
              }),
            ),
          ),
          if (_hasError) ...[
            const SizedBox(height: 10),
            Text(
              'Incorrect PIN. Try again.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: AppTheme.error,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
          const SizedBox(height: 28),
          _buildKeypad(),
          const SizedBox(height: 8),
          FutureBuilder<bool>(
            future: Future.wait([
              BiometricService.instance.isBiometricEnabled(),
              BiometricService.instance.isAvailable(),
            ]).then((r) => r[0] && r[1]),
            builder: (context, snap) {
              if (snap.data == true) {
                return TextButton.icon(
                  onPressed: _useBiometric,
                  icon: const Icon(Icons.fingerprint_rounded, size: 20),
                  label: Text(
                    'Use Biometric',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.primary,
                  ),
                );
              }
              return TextButton(
                onPressed: () => Navigator.of(context).pop(false),
                child: Text(
                  'Cancel',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    color: AppTheme.textMuted,
                  ),
                ),
              );
            },
          ),
          FutureBuilder<bool>(
            future: Future.wait([
              BiometricService.instance.isBiometricEnabled(),
              BiometricService.instance.isAvailable(),
            ]).then((r) => r[0] && r[1]),
            builder: (context, snap) {
              if (snap.data == true) {
                return TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: Text(
                    'Cancel',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      color: AppTheme.textMuted,
                    ),
                  ),
                );
              }
              return const SizedBox.shrink();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildKeypad() {
    final keys = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['', '0', 'del'],
    ];
    return Column(
      children: keys.map((row) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: row.map((key) {
              if (key.isEmpty) return const SizedBox(width: 64, height: 64);
              if (key == 'del') {
                return _buildKey(
                  child: const Icon(
                    Icons.backspace_outlined,
                    size: 20,
                    color: Color(0xFF424242),
                  ),
                  onTap: _onDelete,
                );
              }
              return _buildKey(
                child: Text(
                  key,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF1A1A1A),
                  ),
                ),
                onTap: () => _onKeyTap(key),
              );
            }).toList(),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildKey({required Widget child, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          color: const Color(0xFFF5F5F5),
          shape: BoxShape.circle,
        ),
        child: Center(child: child),
      ),
    );
  }
}
