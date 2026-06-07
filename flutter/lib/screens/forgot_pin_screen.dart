import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../utils/theme.dart';
import '../widgets/countdown_timer.dart';
import 'main_screen.dart';

class ForgotPinScreen extends StatefulWidget {
  const ForgotPinScreen({super.key});

  @override
  State<ForgotPinScreen> createState() => _ForgotPinScreenState();
}

class _ForgotPinScreenState extends State<ForgotPinScreen> {
  final _identifierController = TextEditingController();
  final _newPinController = TextEditingController();
  final _confirmPinController = TextEditingController();
  final List<TextEditingController> _otpControllers = List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _otpFocusNodes = List.generate(6, (_) => FocusNode());

  int _step = 1; // 1: identifier, 2: verify & reset
  bool _loading = false;
  bool _obscurePin = true;
  bool _obscureConfirmPin = true;
  String? _devOtp;
  bool _otpExpired = false;
  int _otpTimeoutSeconds = ApiService.otpTimeoutSeconds;

  String get _otp => _otpControllers.map((c) => c.text).join();

  Future<void> _sendResetCode() async {
    final identifier = _identifierController.text.trim();
    if (identifier.isEmpty) {
      _showError('Please enter your phone number or email');
      return;
    }

    setState(() => _loading = true);

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final result = await authProvider.forgotPin(identifier);

    if (mounted) {
      setState(() => _loading = false);

      if (result['success'] == true) {
        setState(() {
          _step = 2;
          _devOtp = result['devOtp'];
          _otpTimeoutSeconds = result['expiresInSeconds'] ?? ApiService.otpTimeoutSeconds;
          _otpExpired = false;
        });
        _showSuccess('Reset code sent!');
      } else {
        _showError(result['error'] ?? 'Failed to send reset code');
      }
    }
  }

  Future<void> _resetPin() async {
    if (_otp.length != 6) {
      _showError('Please enter the complete 6-digit code');
      return;
    }
    if (_otpExpired) {
      _showError('Code expired. Please request a new one.');
      return;
    }

    final newPin = _newPinController.text;
    final confirmPin = _confirmPinController.text;

    if (newPin.length < 4 || newPin.length > 6) {
      _showError('PIN must be 4-6 digits');
      return;
    }
    if (newPin != confirmPin) {
      _showError('PINs do not match');
      return;
    }

    setState(() => _loading = true);

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final success = await authProvider.resetPin(
      _identifierController.text.trim(),
      _otp,
      newPin,
    );

    if (mounted) {
      setState(() => _loading = false);

      if (success) {
        _showSuccess('PIN reset successfully!');
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const MainScreen()),
          (route) => false,
        );
      } else {
        _showError(authProvider.error ?? 'PIN reset failed');
      }
    }
  }

  Future<void> _resendCode() async {
    setState(() => _loading = true);

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final result = await authProvider.resendOtp(_identifierController.text.trim());

    if (mounted) {
      setState(() => _loading = false);

      if (result['success'] == true) {
        // Clear OTP inputs
        for (var c in _otpControllers) {
          c.clear();
        }
        setState(() {
          _devOtp = result['devOtp'];
          _otpTimeoutSeconds = result['expiresInSeconds'] ?? ApiService.otpTimeoutSeconds;
          _otpExpired = false;
        });
        _showSuccess('New code sent!');
      } else {
        _showError(result['error'] ?? 'Failed to resend code');
      }
    }
  }

  void _onOtpExpire() {
    setState(() => _otpExpired = true);
    _showError('Reset code expired!');
  }

  void _onOtpChanged(int index, String value) {
    if (value.length == 1 && index < 5) {
      _otpFocusNodes[index + 1].requestFocus();
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.error),
    );
  }

  void _showSuccess(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.success),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reset PIN'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (_step == 2) {
              setState(() => _step = 1);
            } else {
              Navigator.pop(context);
            }
          },
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: _step == 1 ? _buildIdentifierForm() : _buildResetForm(isDark),
        ),
      ),
    );
  }

  Widget _buildIdentifierForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Icon
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: AppColors.warning.withAlpha(26),
            borderRadius: BorderRadius.circular(40),
          ),
          child: const Icon(Icons.lock_reset, color: AppColors.warning, size: 40),
        ),
        const SizedBox(height: 24),

        Text(
          'Forgot your PIN?',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          "Enter your phone number or email and we'll send you a reset code",
          style: TextStyle(
            color: Theme.of(context).textTheme.bodyMedium?.color?.withAlpha(179),
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 32),

        TextField(
          controller: _identifierController,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _sendResetCode(),
          decoration: const InputDecoration(
            labelText: 'Phone Number or Email',
            hintText: '0994123079 or email@example.com',
            prefixIcon: Icon(Icons.person_outline),
          ),
        ),
        const SizedBox(height: 24),

        ElevatedButton(
          onPressed: _loading ? null : _sendResetCode,
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
            backgroundColor: AppColors.warning,
          ),
          child: _loading
              ? const SizedBox(
                  height: 24,
                  width: 24,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                )
              : const Text('Send Reset Code'),
        ),
      ],
    );
  }

  Widget _buildResetForm(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Countdown Timer
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? AppColors.inputDark : AppColors.inputLight,
            borderRadius: BorderRadius.circular(12),
          ),
          child: CountdownTimer(
            key: ValueKey(_otpTimeoutSeconds),
            seconds: _otpTimeoutSeconds,
            onExpire: _onOtpExpire,
            label: 'Code expires in',
            color: AppColors.warning,
          ),
        ),
        const SizedBox(height: 16),

        // Dev OTP
        if (_devOtp != null && !_otpExpired)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.warning.withAlpha(26),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.warning.withAlpha(51)),
            ),
            child: Column(
              children: [
                const Text('Demo Reset Code', style: TextStyle(fontSize: 12)),
                const SizedBox(height: 8),
                Text(
                  _devOtp!,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'monospace',
                    color: AppColors.warning,
                    letterSpacing: 8,
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: 24),

        if (_otpExpired)
          Column(
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.error.withAlpha(26),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.error_outline, color: AppColors.error),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        'Reset code expired!\nRequest a new code to continue.',
                        style: TextStyle(color: AppColors.error),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _loading ? null : _resendCode,
                icon: const Icon(Icons.refresh),
                label: Text(_loading ? 'Sending...' : 'Resend Code'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  backgroundColor: AppColors.warning,
                ),
              ),
            ],
          )
        else ...[
          // OTP Input
          const Text('Enter verification code', textAlign: TextAlign.center),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: List.generate(6, (index) {
              return SizedBox(
                width: 48,
                child: TextField(
                  controller: _otpControllers[index],
                  focusNode: _otpFocusNodes[index],
                  textAlign: TextAlign.center,
                  keyboardType: TextInputType.number,
                  maxLength: 1,
                  style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  decoration: InputDecoration(
                    counterText: '',
                    contentPadding: const EdgeInsets.symmetric(vertical: 16),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: const BorderSide(color: AppColors.warning, width: 2),
                    ),
                  ),
                  onChanged: (value) => _onOtpChanged(index, value),
                ),
              );
            }),
          ),
          const SizedBox(height: 24),

          // New PIN
          TextField(
            controller: _newPinController,
            obscureText: _obscurePin,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: InputDecoration(
              labelText: 'New PIN (4-6 digits)',
              prefixIcon: const Icon(Icons.lock_outline),
              counterText: '',
              suffixIcon: IconButton(
                icon: Icon(_obscurePin ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _obscurePin = !_obscurePin),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Confirm PIN
          TextField(
            controller: _confirmPinController,
            obscureText: _obscureConfirmPin,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: InputDecoration(
              labelText: 'Confirm New PIN',
              prefixIcon: const Icon(Icons.lock_outline),
              counterText: '',
              suffixIcon: IconButton(
                icon: Icon(_obscureConfirmPin ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _obscureConfirmPin = !_obscureConfirmPin),
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Reset button
          ElevatedButton.icon(
            onPressed: _loading ? null : _resetPin,
            icon: _loading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                  )
                : const Icon(Icons.check),
            label: Text(_loading ? 'Resetting...' : 'Reset PIN & Login'),
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
              backgroundColor: AppColors.warning,
            ),
          ),
          const SizedBox(height: 16),

          TextButton(
            onPressed: _loading ? null : _resendCode,
            child: const Text("Didn't receive code? Resend"),
          ),
        ],
      ],
    );
  }

  @override
  void dispose() {
    _identifierController.dispose();
    _newPinController.dispose();
    _confirmPinController.dispose();
    for (var c in _otpControllers) {
      c.dispose();
    }
    for (var f in _otpFocusNodes) {
      f.dispose();
    }
    super.dispose();
  }
}
