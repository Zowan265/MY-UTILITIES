import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../constants/oauth_config.dart';
import '../providers/auth_provider.dart';
import '../services/api_service.dart';
import '../services/oauth_service.dart';

/// Google button on the live login and register screens.
/// Hidden until a web client id (and, on iOS, an iOS client id) is available.
class GoogleSignInSection extends StatefulWidget {
  const GoogleSignInSection({
    super.key,
    required this.onSuccess,
    required this.onError,
    this.enabled = true,
  });

  final void Function(AuthProvider auth) onSuccess;
  final void Function(String message) onError;
  final bool enabled;

  @override
  State<GoogleSignInSection> createState() => _GoogleSignInSectionState();
}

class _GoogleSignInSectionState extends State<GoogleSignInSection> {
  bool _checking = !OAuthService.isReady;
  bool _ready = OAuthService.isReady;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final status = await ApiService.fetchOAuthClientIds();
    if (!mounted) return;
    final server = OAuthConfig.googleClientId.isNotEmpty
        ? OAuthConfig.googleClientId
        : (status['server'] ?? '');
    final ios = OAuthConfig.googleIosClientId.isNotEmpty
        ? OAuthConfig.googleIosClientId
        : (status['ios'] ?? '');
    OAuthService.configure(serverClientId: server, iosClientId: ios);
    setState(() {
      _checking = false;
      _ready = OAuthService.isReady;
    });
  }

  Future<void> _signIn() async {
    setState(() => _busy = true);
    try {
      final idToken = await OAuthService.signInWithGoogle();
      if (!mounted) return;
      if (idToken == null) {
        setState(() => _busy = false);
        return;
      }
      final auth = Provider.of<AuthProvider>(context, listen: false);
      final success = await auth.signInWithGoogle(idToken);
      if (!mounted) return;
      setState(() => _busy = false);
      if (success) {
        widget.onSuccess(auth);
      } else {
        widget.onError(auth.error ?? 'Google sign-in failed');
      }
    } catch (_) {
      if (!mounted) return;
      setState(() => _busy = false);
      widget.onError('Google sign-in failed');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_checking || !_ready) return const SizedBox.shrink();
    final disabled = _busy || !widget.enabled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        Row(
          children: [
            Expanded(child: Divider(color: Theme.of(context).dividerColor)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'or continue with',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            Expanded(child: Divider(color: Theme.of(context).dividerColor)),
          ],
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: disabled ? null : _signIn,
          icon: _busy
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.g_mobiledata, size: 28),
          label: Text(_busy ? 'Signing in…' : 'Continue with Google'),
        ),
      ],
    );
  }
}
