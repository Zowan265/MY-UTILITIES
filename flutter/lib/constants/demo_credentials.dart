/// Demo credentials aligned with the web app (static/login.html).
class DemoCredentials {
  static const String adminPhone = '0984664723';
  static const String adminPhoneIntl = '+265984664723';
  static const String adminPin = '7575';

  static const String testUserPhone = '0888123456';
  static const String testUserPin = '1234';

  static const String adminLabel = 'Admin';
  static const String testUserLabel = 'Test User';

  static bool matchesAdmin(String identifier, String pin) {
    final id = identifier.trim();
    return (id == adminPhone || id == adminPhoneIntl) && pin == adminPin;
  }

  static bool matchesTestUser(String identifier, String pin) {
    return identifier.trim() == testUserPhone && pin == testUserPin;
  }

  static bool matchesAny(String identifier, String pin) {
    return matchesAdmin(identifier, pin) || matchesTestUser(identifier, pin);
  }
}
