/// Google OAuth client configuration — set via --dart-define at build time.
class OAuthConfig {
  static const String googleClientId = String.fromEnvironment(
    'GOOGLE_CLIENT_ID',
    defaultValue: '',
  );

  static const String googleIosClientId = String.fromEnvironment(
    'GOOGLE_IOS_CLIENT_ID',
    defaultValue: '',
  );

  static bool get googleEnabled => googleClientId.isNotEmpty;
}
