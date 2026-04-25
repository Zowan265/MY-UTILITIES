import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../utils/theme.dart';
import '../widgets/countdown_timer.dart';
import 'main_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameController = TextEditingController();
  final _identifierController = TextEditingController();
  final _pinController = TextEditingController();
  final _confirmPinController = TextEditingController();
  
  int _step = 1; // 1: form, 2: verify OTP
  bool _loading = false;
  bool _obscurePin = true;
  bool _obscureConfirmPin = true;
  String? _devOtp;
  String? _identifier;
  bool _otpExpired = false;
  int _otpTimeoutSeconds = ApiService.otpTimeoutSeconds;

  bool get _isEmail => _identifierController.text.contains('@');

  Future<void> _register() async {
    final name = _nameController.text.trim();
    final identifier = _identifierController.text.trim();
    final pin = _pinController.text;
    final confirmPin = _confirmPinController.text;

    if (name.isEmpty || name.length < 2) {
      _showError('Please enter your full name');
      return;
    }
    if (identifier.isEmpty) {
      _showError('Please enter your phone number or email');
      return;
    }
    if (pin.length < 4 || pin.length > 6) {
      _showError('PIN must be 4-6 digits');
      return;
    }
    if (pin != confirmPin) {
      _showError('PINs do not match');
      return;
    }

    setState(() => _loading = true);

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final result = await authProvider.register(
      fullName: name,
      pin: pin,
      phone: _isEmail ? null : identifier,
      email: _isEmail ? identifier : null,
    );

    if (mounted) {
      setState(() => _loading = false);

      if (result['success'] == true) {
        setState(() {
          _step = 2;
          _identifier = result['identifier'];
          _devOtp = result['devOtp'];
          _otpTimeoutSeconds = result['expiresInSeconds'] ?? ApiService.otpTimeoutSeconds;
          _otpExpired = false;
        });
        _showSuccess('Verification code sent!');
      } else {
        _showError(result['error'] ?? 'Registration failed');
      }
    }
  }

  Future<void> _verifyOtp(String code) async {
    if (code.length != 6) {
      _showError('Please enter the complete 6-digit code');
      return;
    }
    if (_otpExpired) {
      _showError('Code expired. Please request a new one.');
      return;
    }

    setState(() => _loading = true);

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final success = await authProvider.verifyRegistration(_identifier!, code);

    if (mounted) {
      setState(() => _loading = false);

      if (success) {
        _showSuccess('Account created successfully!');
        Navigator.pushAndRemoveUntil(
          context,
          MaterialPageRoute(builder: (_) => const MainScreen()),
          (route) => false,
        );
      } else {
        _showError(authProvider.error ?? 'Verification failed');
      }
    }
  }

  Future<void> _resendOtp() async {
    setState(() => _loading = true);

    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final result = await authProvider.resendOtp(_identifier!);

    if (mounted) {
      setState(() => _loading = false);

      if (result['success'] == true) {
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
    _showError('Verification code expired!');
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
    return Scaffold(
      appBar: AppBar(
        title: Text(_step == 1 ? 'Create Account' : 'Verify'),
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
          child: _step == 1 ? _buildRegistrationForm() : _buildOtpVerification(),
        ),
      ),
    );
  }

  Widget _buildRegistrationForm() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Full Name
        TextField(
          controller: _nameController,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Full Name',
            hintText: 'John Doe',
            prefixIcon: Icon(Icons.person_outline),
          ),
        ),
        const SizedBox(height: 16),

        // Phone or Email
        TextField(
          controller: _identifierController,
          keyboardType: TextInputType.emailAddress,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Phone Number or Email',
            hintText: '0984664723 or email@example.com',
            prefixIcon: Icon(Icons.phone_outlined),
          ),
        ),
        const SizedBox(height: 16),

        // PIN
        TextField(
          controller: _pinController,
          obscureText: _obscurePin,
          keyboardType: TextInputType.number,
          maxLength: 6,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: 'Create PIN (4-6 digits)',
            hintText: '••••••',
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
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _register(),
          decoration: InputDecoration(
            labelText: 'Confirm PIN',
            hintText: '••••••',
            prefixIcon: const Icon(Icons.lock_outline),
            counterText: '',
            suffixIcon: IconButton(
              icon: Icon(_obscureConfirmPin ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscureConfirmPin = !_obscureConfirmPin),
            ),
          ),
        ),
        const SizedBox(height: 24),

        // Register button
        ElevatedButton(
          onPressed: _loading ? null : _register,
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
            backgroundColor: AppColors.success,
          ),
          child: _loading
              ? const SizedBox(
                  height: 24,
                  width: 24,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                )
              : const Text('Create Account'),
        ),
        const SizedBox(height: 16),

        // Terms
        Text(
          'By creating an account, you agree to our Terms of Service and Privacy Policy',
          style: TextStyle(
            fontSize: 12,
            color: Theme.of(context).textTheme.bodySmall?.color,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildOtpVerification() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Icon
        Container(
          width: 80,
          height: 80,
          decoration: BoxDecoration(
            color: AppColors.success.withAlpha(26),
            borderRadius: BorderRadius.circular(40),
          ),
          child: const Icon(Icons.mark_email_read, color: AppColors.success, size: 40),
        ),
        const SizedBox(height: 24),

        Text(
          'Verify Your ${_isEmail ? "Email" : "Phone"}',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          'We sent a verification code to\n$_identifier',
          style: TextStyle(
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),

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
          ),
        ),
        const SizedBox(height: 16),

        // Dev OTP display
        if (_devOtp != null && !_otpExpired)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.primary.withAlpha(26),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.primary.withAlpha(51)),
            ),
            child: Column(
              children: [
                Text(
                  'Demo Verification Code',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _devOtp!,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'monospace',
                    color: AppColors.primary,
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
                        'Verification code expired!\nRequest a new code to continue.',
                        style: TextStyle(color: AppColors.error),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: _loading ? null : _resendOtp,
                icon: const Icon(Icons.refresh),
                label: Text(_loading ? 'Sending...' : 'Resend Code'),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                ),
              ),
            ],
          )
        else
          _OtpInput(
            onCompleted: _verifyOtp,
            loading: _loading,
          ),

        if (!_otpExpired) ...[
          const SizedBox(height: 16),
          TextButton(
            onPressed: _loading ? null : _resendOtp,
            child: Text(_loading ? 'Sending...' : "Didn't receive code? Resend"),
          ),
        ],
      ],
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _identifierController.dispose();
    _pinController.dispose();
    _confirmPinController.dispose();
    super.dispose();
  }
}

class _OtpInput extends StatefulWidget {
  final Function(String) onCompleted;
  final bool loading;

  const _OtpInput({required this.onCompleted, this.loading = false});

  @override
  State<_OtpInput> createState() => _OtpInputState();
}

class _OtpInputState extends State<_OtpInput> {
  final List<TextEditingController> _controllers = List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _focusNodes = List.generate(6, (_) => FocusNode());

  String get _otp => _controllers.map((c) => c.text).join();

  void _onChanged(int index, String value) {
    if (value.length == 1 && index < 5) {
      _focusNodes[index + 1].requestFocus();
    }
    if (_otp.length == 6) {
      widget.onCompleted(_otp);
    }
  }

  void _onKeyDown(int index, RawKeyEvent event) {
    if (event.logicalKey.keyLabel == 'Backspace' && _controllers[index].text.isEmpty && index > 0) {
      _focusNodes[index - 1].requestFocus();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: List.generate(6, (index) {
            return SizedBox(
              width: 48,
              child: TextField(
                controller: _controllers[index],
                focusNode: _focusNodes[index],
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
                ),
                onChanged: (value) => _onChanged(index, value),
              ),
            );
          }),
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: widget.loading || _otp.length != 6 ? null : () => widget.onCompleted(_otp),
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 48),
            backgroundColor: AppColors.success,
          ),
          child: widget.loading
              ? const SizedBox(
                  height: 24,
                  width: 24,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                )
              : const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('Verify & Create Account'),
                    SizedBox(width: 8),
                    Icon(Icons.check),
                  ],
                ),
        ),
      ],
    );
  }

  @override
  void dispose() {
    for (var c in _controllers) {
      c.dispose();
    }
    for (var f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }
}
