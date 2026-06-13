import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants/demo_credentials.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../services/biometric_service.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import '../widgets/countdown_timer.dart';
import '../widgets/eco_design_system.dart';
import 'forgot_pin_screen.dart';
import 'main_screen.dart';
import 'welcome_landing_screen.dart';

/// Stokk-style unified Login / Register screen.
class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, this.startInRegisterMode = false});

  final bool startInRegisterMode;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _isLoginMode = true;
  bool _otpPhase = false;

  final _identifierController = TextEditingController();
  final _pinController = TextEditingController();
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _confirmPinController = TextEditingController();

  bool _obscurePin = true;
  bool _obscureConfirmPin = true;
  bool _loading = false;
  bool _biometricAvailable = false;
  bool _biometricEnabled = false;
  String _biometricLabel = 'Biometrics';

  String? _registerIdentifier;
  String? _devOtp;
  int _otpTimeoutSeconds = ApiService.otpTimeoutSeconds;
  bool _otpExpired = false;

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  @override
  void initState() {
    super.initState();
    _isLoginMode = !widget.startInRegisterMode;
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkBiometrics());
  }

  void _returnToLanding() {
    if (Navigator.canPop(context)) {
      Navigator.pop(context);
      return;
    }
    AppNavigation.pushReplacement(context, const WelcomeLandingScreen());
  }

  Future<void> _checkBiometrics() async {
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

  Future<void> _loginWithBiometric({bool silent = false}) async {
    final authenticated = await BiometricService.authenticate(
      reason: 'Authenticate to login to SmartPay Utilities',
    );
    if (!authenticated) return;

    final credentials = await ApiService.getBiometricCredentials();
    if (!mounted || credentials == null) return;

    setState(() => _loading = true);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final success = await authProvider.login(credentials['identifier']!, credentials['pin']!);

    if (!mounted) return;
    setState(() => _loading = false);

    if (success) {
      AppNavigation.pushReplacement(context, MainScreen(openAdminOnLaunch: authProvider.isAdmin));
    } else if (!silent) {
      _showError(authProvider.error ?? 'Biometric login failed');
    }
  }

  Future<void> _login() async {
    if (_identifierController.text.isEmpty) {
      _showError('Please enter your phone number or email');
      return;
    }
    if (_pinController.text.isEmpty) {
      _showError('Please enter your PIN');
      return;
    }

    setState(() => _loading = true);
    final authProvider = Provider.of<AuthProvider>(context, listen: false);
    final success = await authProvider.login(
      _identifierController.text.trim(),
      _pinController.text,
    );

    if (!mounted) return;
    setState(() => _loading = false);

    if (success) {
      if (_biometricEnabled) {
        await ApiService.saveCredentialsForBiometric(
          _identifierController.text.trim(),
          _pinController.text,
        );
        if (!mounted) return;
      }
      AppNavigation.pushReplacement(context, MainScreen(openAdminOnLaunch: authProvider.isAdmin));
    } else {
      _showError(authProvider.error ?? 'Login failed');
    }
  }

  Future<void> _register() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim().toLowerCase();
    final phone = _phoneController.text.trim();
    final pin = _pinController.text;
    final confirmPin = _confirmPinController.text;

    if (name.length < 2) {
      _showError('Please enter your full name');
      return;
    }
    if (!_emailPattern.hasMatch(email)) {
      _showError('Please enter a valid email address');
      return;
    }
    if (phone.isEmpty) {
      _showError('Please enter your phone number');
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
      phone: phone,
      email: email,
    );

    if (!mounted) return;
    setState(() => _loading = false);

    if (result['success'] == true) {
      setState(() {
        _otpPhase = true;
        _registerIdentifier = result['identifier'];
        _devOtp = result['devOtp'];
        _otpTimeoutSeconds = result['expiresInSeconds'] ?? ApiService.otpTimeoutSeconds;
        _otpExpired = false;
      });
      _showSuccess('Verification code sent!');
    } else {
      _showError(result['error'] ?? 'Registration failed');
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
    final success = await authProvider.verifyRegistration(_registerIdentifier!, code);

    if (!mounted) return;
    setState(() => _loading = false);

    if (success) {
      AppNavigation.pushReplacement(context, const MainScreen());
    } else {
      _showError(authProvider.error ?? 'Verification failed');
    }
  }

  void _showMessage(String message, {required bool isError}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? AppColors.error : AppColors.primary,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showError(String message) => _showMessage(message, isError: true);
  void _showSuccess(String message) => _showMessage(message, isError: false);

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final fg = isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight;

    return Scaffold(
      backgroundColor: EcoColors.canvas(isDark),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: IconButton(
                  onPressed: _returnToLanding,
                  icon: const Icon(Icons.arrow_back_rounded),
                  tooltip: 'Back to landing',
                  style: IconButton.styleFrom(
                    backgroundColor: isDark ? AppColors.insetDark : Colors.white,
                    foregroundColor: fg,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Center(
                child: Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.cardDark : Colors.black,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: const Icon(Icons.bolt_rounded, color: AppColors.electricity, size: 30),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Get Started With SmartPay',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: fg),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 6),
              Text(
                _otpPhase ? 'Verify your email' : 'Sign in to your account',
                style: TextStyle(
                  fontSize: 14,
                  color: isDark ? AppColors.textSecondaryDark : EcoColors.muted,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),

              if (!_otpPhase) ...[
                AuthModeToggle(
                  isLogin: _isLoginMode,
                  onChanged: (login) => setState(() => _isLoginMode = login),
                ),
                const SizedBox(height: 28),
                if (_isLoginMode) _buildLoginForm(isDark) else _buildRegisterForm(isDark),
              ] else
                _buildOtpForm(isDark),

              if (kDebugMode) ...[
                const SizedBox(height: 20),
                _buildApiTargetBanner(isDark),
              ],
              if (kDebugMode && (ApiService.offlineMode || ApiService.useLocalBackend)) ...[
                const SizedBox(height: 12),
                _buildDemoCredentialsCard(isDark),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLoginForm(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EcoAuthField(
          label: 'Email or Phone',
          controller: _identifierController,
          hint: 'name@example.com or 0991234567',
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 16),
        EcoAuthField(
          label: 'PIN',
          controller: _pinController,
          hint: 'Enter your PIN',
          obscure: _obscurePin,
          keyboardType: TextInputType.number,
          maxLength: 6,
          suffix: IconButton(
            icon: Icon(_obscurePin ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            onPressed: () => setState(() => _obscurePin = !_obscurePin),
          ),
          onSubmitted: _login,
        ),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ForgotPinScreen()),
            ),
            child: const Text('Forgot PIN?'),
          ),
        ),
        const SizedBox(height: 8),
        EcoPrimaryButton(
          label: 'Login',
          loading: _loading,
          icon: Icons.arrow_forward_rounded,
          onPressed: _login,
        ),
        if (_biometricAvailable && _biometricEnabled) ...[
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: _loading ? null : _loginWithBiometric,
            icon: Icon(_biometricLabel == 'Face ID' ? Icons.face : Icons.fingerprint),
            label: Text('Login with $_biometricLabel'),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ],
        const SizedBox(height: 24),
        Text(
          "By signing in, you agree to our Terms of Service and Privacy Policy",
          style: TextStyle(
            fontSize: 11,
            color: isDark ? AppColors.textSecondaryDark : EcoColors.muted,
          ),
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget _buildRegisterForm(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        EcoAuthField(label: 'Full Name', controller: _nameController, hint: 'John Doe'),
        const SizedBox(height: 14),
        EcoAuthField(
          label: 'Email',
          controller: _emailController,
          hint: 'you@example.com',
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 14),
        EcoAuthField(
          label: 'Phone',
          controller: _phoneController,
          hint: '0994123079',
          keyboardType: TextInputType.phone,
        ),
        const SizedBox(height: 14),
        EcoAuthField(
          label: 'Create PIN',
          controller: _pinController,
          hint: '4-6 digits',
          obscure: _obscurePin,
          keyboardType: TextInputType.number,
          maxLength: 6,
          suffix: IconButton(
            icon: Icon(_obscurePin ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            onPressed: () => setState(() => _obscurePin = !_obscurePin),
          ),
        ),
        const SizedBox(height: 14),
        EcoAuthField(
          label: 'Confirm PIN',
          controller: _confirmPinController,
          hint: 'Repeat PIN',
          obscure: _obscureConfirmPin,
          keyboardType: TextInputType.number,
          maxLength: 6,
          suffix: IconButton(
            icon: Icon(_obscureConfirmPin ? Icons.visibility_off_outlined : Icons.visibility_outlined),
            onPressed: () => setState(() => _obscureConfirmPin = !_obscureConfirmPin),
          ),
          onSubmitted: _register,
        ),
        const SizedBox(height: 20),
        EcoPrimaryButton(
          label: 'Create Account',
          loading: _loading,
          onPressed: _register,
        ),
      ],
    );
  }

  Widget _buildOtpForm(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'We sent a 6-digit code to\n$_registerIdentifier',
          textAlign: TextAlign.center,
          style: TextStyle(color: isDark ? AppColors.textSecondaryDark : EcoColors.muted),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.inset(isDark),
            borderRadius: BorderRadius.circular(12),
          ),
          child: CountdownTimer(
            key: ValueKey(_otpTimeoutSeconds),
            seconds: _otpTimeoutSeconds,
            onExpire: () => setState(() => _otpExpired = true),
            label: 'Code expires in',
          ),
        ),
        if (_devOtp != null && !_otpExpired) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.primary.withValues(alpha: 0.2)),
            ),
            child: Column(
              children: [
                const Text('Demo verification code', style: TextStyle(fontSize: 12)),
                const SizedBox(height: 8),
                Text(
                  _devOtp!,
                  style: const TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    fontFamily: 'monospace',
                    color: AppColors.primary,
                    letterSpacing: 8,
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        _OtpInput(onCompleted: _verifyOtp, loading: _loading),
        TextButton(
          onPressed: () => setState(() {
            _otpPhase = false;
            _isLoginMode = false;
          }),
          child: const Text('Back to registration'),
        ),
      ],
    );
  }

  Widget _buildApiTargetBanner(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.blue.withValues(alpha: isDark ? 0.12 : 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.blue.withValues(alpha: 0.35)),
      ),
      child: Text('API: ${ApiService.baseUrl}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
    );
  }

  Widget _buildDemoCredentialsCard(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.amber.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.amber.withValues(alpha: 0.3)),
      ),
      child: Column(
        children: [
          const Text('Demo Credentials', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text('Admin: ${DemoCredentials.adminPhone} / ${DemoCredentials.adminPin}'),
          Text('User: ${DemoCredentials.testUserPhone} / ${DemoCredentials.testUserPin}'),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _identifierController.dispose();
    _pinController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _confirmPinController.dispose();
    super.dispose();
  }
}

class _OtpInput extends StatefulWidget {
  const _OtpInput({required this.onCompleted, this.loading = false});

  final Function(String) onCompleted;
  final bool loading;

  @override
  State<_OtpInput> createState() => _OtpInputState();
}

class _OtpInputState extends State<_OtpInput> {
  final _controllers = List.generate(6, (_) => TextEditingController());
  final _focusNodes = List.generate(6, (_) => FocusNode());

  String get _otp => _controllers.map((c) => c.text).join();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: List.generate(6, (i) {
            return SizedBox(
              width: 46,
              child: TextField(
                controller: _controllers[i],
                focusNode: _focusNodes[i],
                textAlign: TextAlign.center,
                keyboardType: TextInputType.number,
                maxLength: 1,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                decoration: const InputDecoration(counterText: ''),
                onChanged: (v) {
                  if (v.length == 1 && i < 5) _focusNodes[i + 1].requestFocus();
                  if (_otp.length == 6) widget.onCompleted(_otp);
                },
              ),
            );
          }),
        ),
        const SizedBox(height: 20),
        EcoPrimaryButton(
          label: 'Verify & Create Account',
          loading: widget.loading,
          onPressed: _otp.length == 6 ? () => widget.onCompleted(_otp) : null,
        ),
      ],
    );
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }
}
