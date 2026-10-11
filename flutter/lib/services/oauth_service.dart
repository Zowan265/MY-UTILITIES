import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../constants/oauth_config.dart';

class OAuthService {
  static String _serverClientId = OAuthConfig.googleClientId;
  static String _iosClientId = OAuthConfig.googleIosClientId;
  static GoogleSignIn? _googleSignIn;

  static bool get _needsIosClient =>
      defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;

  /// Web/Android need the server (web) client id. iOS also needs its own client id.
  static bool get isReady {
    if (_serverClientId.isEmpty) return false;
    if (_needsIosClient && _iosClientId.isEmpty) return false;
    return true;
  }

  /// Dart-define values win over the IDs returned by `/auth/oauth/status`.
  static void configure({
    required String serverClientId,
    String iosClientId = '',
  }) {
    if (_serverClientId == serverClientId &&
        _iosClientId == iosClientId &&
        _googleSignIn != null) {
      return;
    }
    _serverClientId = serverClientId;
    _iosClientId = iosClientId;
    _googleSignIn = null;
  }

  static GoogleSignIn get _google {
    _googleSignIn ??= GoogleSignIn(
      scopes: const ['email', 'profile'],
      clientId: _needsIosClient && _iosClientId.isNotEmpty ? _iosClientId : null,
      serverClientId: _serverClientId.isNotEmpty ? _serverClientId : null,
    );
    return _googleSignIn!;
  }

  static Future<String?> signInWithGoogle() async {
    if (!isReady) return null;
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
    final google = _googleSignIn;
    if (google == null) return;
    try {
      await google.signOut();
    } catch (_) {}
  }
}
