import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/app_theme.dart';
import '../../services/payment_pin_service.dart';

enum PinScreenMode { setup, change, verify }

class PaymentPinScreen extends StatefulWidget {
  final PinScreenMode mode;
  const PaymentPinScreen({super.key, this.mode = PinScreenMode.setup});

  @override
  State<PaymentPinScreen> createState() => _PaymentPinScreenState();
}

class _PaymentPinScreenState extends State<PaymentPinScreen>
    with SingleTickerProviderStateMixin {
  final List<String> _pin = [];
  final List<String> _confirmPin = [];
  final List<String> _oldPin = [];
  bool _isConfirming = false;
  bool _isVerifyingOld = false;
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
    if (widget.mode == PinScreenMode.change) {
      _isVerifyingOld = true;
    }
  }

  @override
  void dispose() {
    _shakeController.dispose();
    super.dispose();
  }

  List<String> get _activePin {
    if (_isVerifyingOld) return _oldPin;
    if (_isConfirming) return _confirmPin;
    return _pin;
  }

  String get _title {
    if (widget.mode == PinScreenMode.verify) return 'Enter Payment PIN';
    if (widget.mode == PinScreenMode.change) {
      if (_isVerifyingOld) return 'Enter Current PIN';
      if (_isConfirming) return 'Confirm New PIN';
      return 'Enter New PIN';
    }
    return _isConfirming ? 'Confirm PIN' : 'Create Payment PIN';
  }

  String get _subtitle {
    if (widget.mode == PinScreenMode.verify) {
      return 'Enter your 4-digit PIN to authorize this payment';
    }
    if (widget.mode == PinScreenMode.change && _isVerifyingOld) {
      return 'Enter your current 4-digit payment PIN';
    }
    return _isConfirming
        ? 'Re-enter your PIN to confirm'
        : 'Choose a 4-digit PIN to secure your payments';
  }

  void _onKeyTap(String key) {
    if (_activePin.length >= 4) return;
    setState(() {
      _hasError = false;
      _activePin.add(key);
    });
    if (_activePin.length == 4) {
      _onPinComplete();
    }
  }

  void _onDelete() {
    if (_activePin.isEmpty) return;
    setState(() {
      _hasError = false;
      _activePin.removeLast();
    });
  }

  Future<void> _onPinComplete() async {
    setState(() => _isLoading = true);
    await Future.delayed(const Duration(milliseconds: 200));

    if (widget.mode == PinScreenMode.verify) {
      final ok = await PaymentPinService.instance.verifyPin(_pin.join());
      if (mounted) {
        setState(() => _isLoading = false);
        if (ok) {
          Navigator.of(context).pop(true);
        } else {
          _triggerError();
        }
      }
      return;
    }

    if (widget.mode == PinScreenMode.change && _isVerifyingOld) {
      final ok = await PaymentPinService.instance.verifyPin(_oldPin.join());
      if (mounted) {
        setState(() => _isLoading = false);
        if (ok) {
          setState(() => _isVerifyingOld = false);
        } else {
          _triggerError();
          _oldPin.clear();
        }
      }
      return;
    }

    if (!_isConfirming) {
      setState(() {
        _isLoading = false;
        _isConfirming = true;
      });
      return;
    }

    // Confirming step
    if (_pin.join() != _confirmPin.join()) {
      setState(() => _isLoading = false);
      _triggerError();
      _confirmPin.clear();
      return;
    }

    await PaymentPinService.instance.setPin(_pin.join());
    if (mounted) {
      setState(() => _isLoading = false);
      Navigator.of(context).pop(true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            widget.mode == PinScreenMode.change
                ? 'Payment PIN updated successfully'
                : 'Payment PIN set successfully',
          ),
          backgroundColor: AppTheme.success,
        ),
      );
    }
  }

  void _triggerError() {
    setState(() => _hasError = true);
    _shakeController.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(false),
        ),
        title: Text(
          'Payment PIN',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1A1A1A),
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 40),
            _buildLockIcon(),
            const SizedBox(height: 28),
            Text(
              _title,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1A1A1A),
              ),
            ),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 40),
              child: Text(
                _subtitle,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color: AppTheme.textMuted,
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
            ),
            const SizedBox(height: 40),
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
              child: _buildPinDots(),
            ),
            if (_hasError) ...[
              const SizedBox(height: 12),
              Text(
                widget.mode == PinScreenMode.verify
                    ? 'Incorrect PIN. Try again.'
                    : _isVerifyingOld
                    ? 'Incorrect current PIN. Try again.'
                    : 'PINs do not match. Try again.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color: AppTheme.error,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            const Spacer(),
            _buildKeypad(),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildLockIcon() {
    return Container(
      width: 72,
      height: 72,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF226D64), Color(0xFF99E1D9)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withAlpha(77),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: const Icon(Icons.lock_rounded, color: Colors.white, size: 34),
    );
  }

  Widget _buildPinDots() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: List.generate(4, (i) {
        final filled = i < _activePin.length;
        return AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          margin: const EdgeInsets.symmetric(horizontal: 10),
          width: 18,
          height: 18,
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
    );
  }

  Widget _buildKeypad() {
    final keys = [
      ['1', '2', '3'],
      ['4', '5', '6'],
      ['7', '8', '9'],
      ['', '0', 'del'],
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 48),
      child: Column(
        children: keys.map((row) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: row.map((key) {
                if (key.isEmpty) return const SizedBox(width: 72, height: 72);
                if (key == 'del') {
                  return _buildKeyButton(
                    child: const Icon(
                      Icons.backspace_outlined,
                      size: 22,
                      color: Color(0xFF424242),
                    ),
                    onTap: _onDelete,
                  );
                }
                return _buildKeyButton(
                  child: _isLoading && _activePin.length == 4
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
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
      ),
    );
  }

  Widget _buildKeyButton({required Widget child, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(13),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Center(child: child),
      ),
    );
  }
}
