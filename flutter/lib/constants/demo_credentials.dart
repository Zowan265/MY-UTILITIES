/// Demo credentials for OFFLINE UI demos only.
///
/// No real credentials are embedded in source. Values are supplied at build
/// time via --dart-define and default to empty so a checked-out repo never
/// contains working PINs. These are only referenced when ApiService.offlineMode
/// is true (a UI-only demo without a backend); real logins always go through
/// the backend API.
class DemoCredentials {
  static const String adminPhone =
      String.fromEnvironment('DEMO_ADMIN_PHONE', defaultValue: '');
  static const String adminPhoneIntl =
      String.fromEnvironment('DEMO_ADMIN_PHONE_INTL', defaultValue: '');
  static const String adminPin =
      String.fromEnvironment('DEMO_ADMIN_PIN', defaultValue: '');

  static const String testUserPhone =
      String.fromEnvironment('DEMO_USER_PHONE', defaultValue: '');
  static const String testUserPin =
      String.fromEnvironment('DEMO_USER_PIN', defaultValue: '');

  static const String adminLabel = 'Admin';
  static const String testUserLabel = 'Test User';

  static bool get isConfigured =>
      adminPhone.isNotEmpty && adminPin.isNotEmpty;

  static bool matchesAdmin(String identifier, String pin) {
    if (adminPin.isEmpty) return false;
    final id = identifier.trim();
    return (id == adminPhone || id == adminPhoneIntl) && pin == adminPin;
  }

  static bool matchesTestUser(String identifier, String pin) {
    if (testUserPin.isEmpty) return false;
    return identifier.trim() == testUserPhone && pin == testUserPin;
  }

  static bool matchesAny(String identifier, String pin) {
    return matchesAdmin(identifier, pin) || matchesTestUser(identifier, pin);
  }
}
