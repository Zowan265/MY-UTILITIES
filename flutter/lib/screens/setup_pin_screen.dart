import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../constants/marketing_images.dart';
import '../providers/auth_provider.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import '../widgets/app_background.dart';
import '../widgets/lifestyle_photo.dart';
import 'main_screen.dart';

class SetupPinScreen extends StatefulWidget {
  const SetupPinScreen({super.key});

  @override
  State<SetupPinScreen> createState() => _SetupPinScreenState();
}

class _SetupPinScreenState extends State<SetupPinScreen> {
  final _pinController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _loading = false;
  bool _obscurePin = true;
  bool _obscureConfirm = true;

  Future<void> _savePin() async {
    final pin = _pinController.text.trim();
    final confirm = _confirmController.text.trim();
    if (pin.length < 4 || pin.length > 6) {
      _showError('PIN must be 4–6 digits');
      return;
    }
    if (pin != confirm) {
      _showError('PINs do not match');
      return;
    }

    setState(() => _loading = true);
    final auth = Provider.of<AuthProvider>(context, listen: false);
    final ok = await auth.setPin(pin);
    if (!mounted) return;
    setState(() => _loading = false);

    if (ok) {
      TextInput.finishAutofillContext(shouldSave: true);
      AppNavigation.pushReplacement(context, const MainScreen());
    } else {
      _showError(auth.error ?? 'Could not set PIN');
    }
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.error),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AuthScreenShell(
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const AuthPhotoBanner(
              imageUrl: MarketingImages.heroHome,
              kicker: 'Almost there',
              headline: 'Set a PIN so only you can pay the household bills.',
              caption: 'Payments and wallet transfers use this 4–6 digit PIN.',
              height: 220,
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
              child: AuthFormCard(
                child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Set your PIN',
                      style: Theme.of(context).textTheme.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Only you should be able to pay from this phone.',
                      style: Theme.of(context).textTheme.bodySmall,
                      textAlign: TextAlign.center,
                    ),
                const SizedBox(height: 24),
                TextField(
                  controller: _pinController,
                  autofillHints: const [AutofillHints.newPassword],
                  obscureText: _obscurePin,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: InputDecoration(
                    labelText: 'New PIN',
                    counterText: '',
                    suffixIcon: IconButton(
                      icon: Icon(_obscurePin ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _obscurePin = !_obscurePin),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _confirmController,
                  autofillHints: const [AutofillHints.newPassword],
                  obscureText: _obscureConfirm,
                  autocorrect: false,
                  enableSuggestions: false,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: InputDecoration(
                    labelText: 'Confirm PIN',
                    counterText: '',
                    suffixIcon: IconButton(
                      icon: Icon(_obscureConfirm ? Icons.visibility_off : Icons.visibility),
                      onPressed: () => setState(() => _obscureConfirm = !_obscureConfirm),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: _loading ? null : _savePin,
                  child: _loading
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Save PIN & Continue'),
                ),
                  ],
                ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _pinController.dispose();
    _confirmController.dispose();
    super.dispose();
  }
}
