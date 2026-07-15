import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants/demo_credentials.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../services/biometric_service.dart';
import '../utils/app_navigation.dart';
import '../utils/ios_ui.dart';
import '../utils/theme.dart';
import '../widgets/app_background.dart';
import '../widgets/app_brand_logo.dart';
import '../constants/oauth_config.dart';
import '../services/oauth_service.dart';
import 'register_screen.dart';
import 'forgot_pin_screen.dart';
import 'setup_pin_screen.dart';
import 'main_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _identifierController = TextEditingController();
  final _pinController = TextEditingController();
  bool _obscurePin = true;
  bool _loading = false;
  bool _biometricAvailable = false;
  bool _biometricEnabled = false;
  String _biometricLabel = 'Biometrics';

  bool _oauthLoading = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkBiometrics();
    });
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
      
      // Auto-trigger biometric if available and enabled
      if (available && enabled) {
        _loginWithBiometric();
      }
    }
  }

  Future<void> _loginWithBiometric() async {
    final authenticated = await BiometricService.authenticate(
      reason: 'Authenticate to login to My Utilities',
    );
    
    if (authenticated) {
      final credentials = await ApiService.getBiometricCredentials();
      if (!mounted) return;
      if (credentials == null) {
        _showError(
          '$_biometricLabel login is enabled but no saved credentials were found. '
          'Sign in with your PIN once to set it up.',
        );
        return;
      }

      setState(() => _loading = true);

      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final success = await authProvider.login(
          credentials['identifier']!,
          credentials['pin']!,
        );
        
      if (!mounted) return;
      setState(() => _loading = false);

      if (success) {
        _navigateAfterAuth(authProvider);
      } else {
        _showError(authProvider.error ?? 'Biometric login failed');
      }
    }
  }

  Future<void> _loginWithGoogle() async {
    if (!OAuthConfig.googleEnabled) {
      _showError('Google sign-in is not configured for this build');
      return;
    }
    setState(() => _loading = true);
    try {
      final idToken = await OAuthService.signInWithGoogle();
      if (!mounted) return;
      if (idToken == null) {
        setState(() => _loading = false);
        return;
      }
      final authProvider = Provider.of<AuthProvider>(context, listen: false);
      final success = await authProvider.signInWithGoogle(idToken);
      if (!mounted) return;
      setState(() => _loading = false);
      if (success) {
        _navigateAfterAuth(authProvider);
      } else {
        _showError(authProvider.error ?? 'Google sign-in failed');
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loading = false);
        _showError('Google sign-in failed');
      }
    }
  }

  void _navigateAfterAuth(AuthProvider authProvider) {
    if (authProvider.needsPinSetup) {
      AppNavigation.pushReplacement(context, const SetupPinScreen());
    } else {
      AppNavigation.pushReplacement(context, const MainScreen());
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

    if (mounted) {
      setState(() => _loading = false);

      if (success) {
        // Save credentials for biometric login if enabled
        if (_biometricEnabled) {
          await ApiService.saveCredentialsForBiometric(
            _identifierController.text.trim(),
            _pinController.text,
          );
          if (!mounted) return;
        }

        _navigateAfterAuth(authProvider);
      } else {
        _showError(authProvider.error ?? 'Login failed');
      }
    }
  }

  void _fillAdminCredentials() {
    _identifierController.text = DemoCredentials.adminPhone;
    _pinController.text = DemoCredentials.adminPin;
    _showMessage('Admin credentials filled', isError: false);
  }

  void _fillTestUserCredentials() {
    _identifierController.text = DemoCredentials.testUserPhone;
    _pinController.text = DemoCredentials.testUserPin;
    _showMessage('Test user credentials filled', isError: false);
  }

  Future<void> _quickLogin(String identifier, String pin) async {
    _identifierController.text = identifier;
    _pinController.text = pin;
    await _login();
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

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    final body = SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 40),
              
              const AppBrandLogo(banner: true),
              const SizedBox(height: 28),

              Text(
                'Welcome back',
                style: Theme.of(context).textTheme.headlineMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Pay utilities securely, in seconds',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: isDark
                          ? AppColors.textSecondaryDark
                          : AppColors.textSecondaryLight,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),

              AuthFormCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _identifierController,
                      keyboardType: TextInputType.emailAddress,
                      textInputAction: TextInputAction.next,
                      decoration: const InputDecoration(
                        labelText: 'Phone or Email',
                        hintText: '0994123079 or email@example.com',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: _pinController,
                      obscureText: _obscurePin,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      textInputAction: TextInputAction.done,
                      onSubmitted: (_) => _login(),
                      decoration: InputDecoration(
                        labelText: 'PIN',
                        hintText: 'Enter your PIN',
                        prefixIcon: const Icon(Icons.lock_outline),
                        counterText: '',
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscurePin ? Icons.visibility_off : Icons.visibility,
                          ),
                          onPressed: () => setState(() => _obscurePin = !_obscurePin),
                        ),
                      ),
                    ),
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(builder: (_) => const ForgotPinScreen()),
                          );
                        },
                        child: const Text('Forgot PIN?'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    ElevatedButton(
                      onPressed: _loading ? null : _login,
                      child: _loading
                          ? const SizedBox(
                              height: 24,
                              width: 24,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2,
                              ),
                            )
                          : const Text('Sign In'),
                    ),
                    if (_biometricAvailable && _biometricEnabled) ...[
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _loading ? null : _loginWithBiometric,
                        icon: Icon(
                          _biometricLabel == 'Face ID' ? Icons.face : Icons.fingerprint,
                        ),
                        label: Text('Login with $_biometricLabel'),
                      ),
                    ],
                    if (OAuthConfig.googleEnabled) ...[
                      const SizedBox(height: 20),
                      Row(
                        children: [
                          Expanded(child: Divider(color: Theme.of(context).dividerColor)),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text('or continue with', style: Theme.of(context).textTheme.bodySmall),
                          ),
                          Expanded(child: Divider(color: Theme.of(context).dividerColor)),
                        ],
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _loading || _oauthLoading ? null : _loginWithGoogle,
                        icon: const Icon(Icons.g_mobiledata, size: 28),
                        label: const Text('Continue with Google'),
                      ),
                    ],
                    const SizedBox(height: 24),
                    Row(
                      children: [
                        Expanded(child: Divider(color: Theme.of(context).dividerColor)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            'New here?',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                        Expanded(child: Divider(color: Theme.of(context).dividerColor)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const RegisterScreen()),
                        );
                      },
                      child: const Text('Create Account'),
                    ),
                    if (kDebugMode) ...[
                      const SizedBox(height: 16),
                      _buildApiTargetBanner(isDark),
                    ],
                    if (kDebugMode &&
                        DemoCredentials.isConfigured &&
                        (ApiService.offlineMode || ApiService.useLocalBackend)) ...[
                      const SizedBox(height: 16),
                      _buildDemoCredentialsCard(isDark),
                    ],
                  ],
                ),
              ),
            ],
          ),
        );

    return AuthScreenShell(
      child: SafeArea(child: body),
    );
  }

  Widget _buildApiTargetBanner(bool isDark) {
    final label = ApiService.apiTargetLabel;
    final isLocalDevice = ApiService.useLocalBackend &&
        !ApiService.offlineMode &&
        defaultTargetPlatform == TargetPlatform.iOS;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? Colors.blue.withValues(alpha: 0.12) : Colors.blue.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.blue.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'API: ${ApiService.baseUrl}',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: isDark ? Colors.white70 : Colors.black54,
            ),
          ),
          if (isLocalDevice) ...[
            const SizedBox(height: 6),
            Text(
              'Physical iPhone → run: ./scripts/sync-local-ip.sh\n'
              'Backend must be on: http://<mac-ip>:8001',
              style: TextStyle(
                fontSize: 11,
                color: isDark ? Colors.white70 : Colors.black54,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildDemoCredentialsCard(bool isDark) {
    final card = Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: useIosNativeChrome
            ? CupertinoColors.systemBackground.resolveFrom(context)
            : Colors.amber.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(useIosNativeChrome ? 14 : 12),
        border: Border.all(
          color: useIosNativeChrome
              ? CupertinoColors.separator.resolveFrom(context)
              : Colors.amber.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                useIosNativeChrome ? CupertinoIcons.info_circle : Icons.info_outline,
                color: useIosNativeChrome ? CupertinoColors.activeBlue : Colors.amber.shade700,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                'Demo Credentials',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: useIosNativeChrome
                      ? CupertinoColors.label.resolveFrom(context)
                      : Colors.amber.shade700,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          _demoCredentialRow(
            label: DemoCredentials.adminLabel,
            phone: DemoCredentials.adminPhone,
            pin: DemoCredentials.adminPin,
            onTap: _fillAdminCredentials,
            isDark: isDark,
          ),
          const SizedBox(height: 8),
          _demoCredentialRow(
            label: DemoCredentials.testUserLabel,
            phone: DemoCredentials.testUserPhone,
            pin: DemoCredentials.testUserPin,
            onTap: _fillTestUserCredentials,
            isDark: isDark,
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _loading
                      ? null
                      : () => _quickLogin(
                            DemoCredentials.adminPhone,
                            DemoCredentials.adminPin,
                          ),
                  child: const Text('Login as Admin'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: _loading
                      ? null
                      : () => _quickLogin(
                            DemoCredentials.testUserPhone,
                            DemoCredentials.testUserPin,
                          ),
                  child: const Text('Login as Test'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Tap a row to autofill, or use quick login — same credentials as the web app',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              color: isDark ? Colors.white60 : Colors.black54,
            ),
          ),
        ],
      ),
    );

    return card;
  }

  Widget _demoCredentialRow({
    required String label,
    required String phone,
    required String pin,
    required VoidCallback onTap,
    required bool isDark,
  }) {
    if (useIosNativeChrome) {
      return CupertinoButton(
        padding: EdgeInsets.zero,
        onPressed: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: CupertinoColors.tertiarySystemFill.resolveFrom(context),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text('Phone: $phone  •  PIN: $pin', style: const TextStyle(fontSize: 13)),
                  ],
                ),
              ),
              const Icon(CupertinoIcons.chevron_right, size: 18),
            ],
          ),
        ),
      );
    }

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isDark ? Colors.white.withValues(alpha: 0.05) : Colors.white.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text('Phone: $phone  •  PIN: $pin', style: const TextStyle(fontSize: 13)),
                ],
              ),
            ),
            Icon(Icons.touch_app, size: 18, color: Colors.amber.shade700),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _identifierController.dispose();
    _pinController.dispose();
    super.dispose();
  }
}
