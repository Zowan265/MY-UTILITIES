import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants/legal_urls.dart';
import '../constants/marketing_images.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../utils/theme.dart';
import '../widgets/app_background.dart';
import '../widgets/countdown_timer.dart';
import '../widgets/fintech_components.dart';
import '../widgets/google_sign_in_section.dart';
import '../widgets/lifestyle_photo.dart';
import '../widgets/otp_input.dart';
import 'main_screen.dart';
import 'setup_pin_screen.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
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

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  bool _isValidEmail(String email) => _emailPattern.hasMatch(email.trim());

  bool _isValidPhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'[\s\-+]'), '');
    return RegExp(r'^(265)?0?\d{9}$').hasMatch(digits);
  }

  Future<void> _register() async {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim().toLowerCase();
    final phone = _phoneController.text.trim();
    final pin = _pinController.text;
    final confirmPin = _confirmPinController.text;

    if (name.isEmpty || name.length < 2) {
      _showError('Please enter your full name');
      return;
    }
    if (email.isEmpty) {
      _showError('Please enter your email address');
      return;
    }
    if (!_isValidEmail(email)) {
      _showError('Please enter a valid email address');
      return;
    }
    if (phone.isNotEmpty && !_isValidPhone(phone)) {
      _showError('Please enter a valid Malawi phone number (e.g. 0994123079)');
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
      phone: phone.isNotEmpty ? phone : null,
      email: email,
    );

    if (mounted) {
      setState(() => _loading = false);

      if (result['success'] == true) {
        TextInput.finishAutofillContext(shouldSave: true);
        setState(() {
          _step = 2;
          _identifier = result['identifier'];
          _devOtp = result['devOtp'];
          _otpTimeoutSeconds = result['expiresInSeconds'] ?? ApiService.otpTimeoutSeconds;
          _otpExpired = false;
        });
        _showSuccess('Verification code sent!');
      } else {
        final err = (result['error'] ?? 'Registration failed').toString();
        _showError(err);
        if (err.toLowerCase().contains('already exists') && mounted) {
          Future.delayed(const Duration(milliseconds: 1500), () {
            if (!mounted) return;
            Navigator.pop(context);
          });
        }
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
    return AuthScreenShell(
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              children: [
                AuthPhotoBanner(
                  imageUrl: MarketingImages.kitchen,
                  kicker: 'Join free',
                  headline: _step == 1
                      ? 'Create an account. Pay your first bill before the kettle boils.'
                      : 'Check your email — then you are in.',
                  caption: 'No queues. No paperwork. Just a home that stays on.',
                  height: 220,
                ),
                SafeArea(
                  child: IconButton(
                    icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                    onPressed: () {
                      if (_step == 2) {
                        setState(() => _step = 1);
                      } else {
                        Navigator.pop(context);
                      }
                    },
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
              child: AuthFormCard(
                child: _step == 1 ? _buildRegistrationForm() : _buildOtpVerification(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _openAfterGoogle(AuthProvider auth) {
    final next = auth.needsPinSetup ? const SetupPinScreen() : const MainScreen();
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => next),
      (route) => false,
    );
  }

  Widget _buildRegistrationForm() {
    return AutofillGroup(
      child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Full Name
        TextField(
          controller: _nameController,
          autofillHints: const [AutofillHints.name],
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Full Name',
            hintText: 'John Doe',
            prefixIcon: Icon(Icons.person_outline),
          ),
        ),
        const SizedBox(height: 16),

        // Email (OTP sent here)
        TextField(
          controller: _emailController,
          autofillHints: const [AutofillHints.email],
          keyboardType: TextInputType.emailAddress,
          autocorrect: false,
          enableSuggestions: false,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Email Address',
            hintText: 'you@example.com',
            helperText: 'We send your verification code to this email',
            prefixIcon: Icon(Icons.email_outlined),
          ),
        ),
        const SizedBox(height: 16),

        // Phone number (optional — add here or later in Profile)
        TextField(
          controller: _phoneController,
          autofillHints: const [AutofillHints.telephoneNumber],
          keyboardType: TextInputType.phone,
          autocorrect: false,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(
            labelText: 'Phone Number (optional)',
            hintText: '0994123079',
            helperText: 'Add now or later in Profile to log in with phone + PIN',
            prefixIcon: Icon(Icons.phone_outlined),
          ),
        ),
        const SizedBox(height: 16),

        // PIN
        TextField(
          controller: _pinController,
          autofillHints: const [AutofillHints.newPassword],
          obscureText: _obscurePin,
          autocorrect: false,
          enableSuggestions: false,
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
          autofillHints: const [AutofillHints.newPassword],
          obscureText: _obscureConfirmPin,
          autocorrect: false,
          enableSuggestions: false,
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
        GoogleSignInSection(
          enabled: !_loading,
          onSuccess: _openAfterGoogle,
          onError: _showError,
        ),
        const SizedBox(height: 16),

        // Terms (tappable links — App Store / Play requirement)
        RichText(
          textAlign: TextAlign.center,
          text: TextSpan(
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).textTheme.bodySmall?.color,
            ),
            children: [
              const TextSpan(text: 'By creating an account, you agree to our '),
              TextSpan(
                text: 'Terms of Service',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  decoration: TextDecoration.underline,
                ),
                recognizer: TapGestureRecognizer()
                  ..onTap = () => launchUrl(Uri.parse(LegalUrls.terms)),
              ),
              const TextSpan(text: ' and '),
              TextSpan(
                text: 'Privacy Policy',
                style: TextStyle(
                  color: Theme.of(context).colorScheme.primary,
                  decoration: TextDecoration.underline,
                ),
                recognizer: TapGestureRecognizer()
                  ..onTap = () => launchUrl(Uri.parse(LegalUrls.privacy)),
              ),
              const TextSpan(text: '.'),
            ],
          ),
        ),
      ],
      ),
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
          'Verify Your Email',
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.bold,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          'We sent a 6-digit verification code to\n$_identifier',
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
          FintechBanner(
            type: FintechBannerType.info,
            icon: Icons.pin,
            title: 'Demo Verification Code',
            message: 'Use this code for development testing',
            child: Text(
              _devOtp!,
              style: AppTypography.mono(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: AppColors.primary,
                letterSpacing: 8,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        const SizedBox(height: 24),

        if (_otpExpired)
          Column(
            children: [
              const FintechBanner(
                type: FintechBannerType.error,
                icon: Icons.error_outline,
                title: 'Code Expired',
                message: 'Verification code expired!\nRequest a new code to continue.',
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
          OtpInputWithButton(
            onSubmit: _verifyOtp,
            loading: _loading,
            enabled: !_otpExpired,
            buttonColor: AppColors.success,
            buttonLabel: 'Verify & Create Account',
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
    _emailController.dispose();
    _phoneController.dispose();
    _pinController.dispose();
    _confirmPinController.dispose();
    super.dispose();
  }
}
