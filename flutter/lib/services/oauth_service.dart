import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../constants/oauth_config.dart';

class OAuthService {
  static GoogleSignIn? _googleSignIn;

  static GoogleSignIn get _google {
    _googleSignIn ??= GoogleSignIn(
      scopes: const ['email', 'profile'],
      clientId: defaultTargetPlatform == TargetPlatform.iOS &&
              OAuthConfig.googleIosClientId.isNotEmpty
          ? OAuthConfig.googleIosClientId
          : null,
      serverClientId: OAuthConfig.googleClientId.isNotEmpty
          ? OAuthConfig.googleClientId
          : null,
    );
    return _googleSignIn!;
  }

  static Future<String?> signInWithGoogle() async {
    if (!OAuthConfig.googleEnabled) return null;
    try {
      final account = await _google.signIn();
      if (account == null) return null;
      final auth = await account.authentication;
      return auth.idToken;
    } catch (e) {
      debugPrint('Google sign-in error: $e');
      rethrow;
    }
  }

  static Future<void> signOutGoogle() async {
    if (!OAuthConfig.googleEnabled) return;
    try {
      await _google.signOut();
    } catch (_) {}
  }
}
