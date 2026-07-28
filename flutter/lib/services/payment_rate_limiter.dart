import 'package:shared_preferences/shared_preferences.dart';

/// Payment rate limiter to prevent rapid duplicate payments.
/// Rules:
///   - Max 3 payments per 60 seconds globally
///   - Min 5 seconds between payments for the same account
///   - Cooldown resets after 60 seconds
class PaymentRateLimiter {
  PaymentRateLimiter._();
  static final PaymentRateLimiter instance = PaymentRateLimiter._();

  static const int _maxPaymentsPerWindow = 3;
  static const int _windowSeconds = 60;
  static const int _sameAccountCooldownSeconds = 5;
  static const String _prefKeyTimestamps = 'rate_limit_timestamps';
  static const String _prefKeyLastAccount = 'rate_limit_last_account';
  static const String _prefKeyLastAccountTime = 'rate_limit_last_account_time';

  /// Returns null if allowed, or an error message string if rate-limited.
  Future<String?> checkLimit(String accountRef) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;

    // --- Same-account cooldown check ---
    final lastAccount = prefs.getString(_prefKeyLastAccount) ?? '';
    final lastAccountTime = prefs.getInt(_prefKeyLastAccountTime) ?? 0;
    if (lastAccount == accountRef) {
      final elapsed = (now - lastAccountTime) ~/ 1000;
      if (elapsed < _sameAccountCooldownSeconds) {
        final remaining = _sameAccountCooldownSeconds - elapsed;
        return 'Please wait $remaining second${remaining == 1 ? '' : 's'} before paying this account again.';
      }
    }

    // --- Global window check ---
    final rawTimestamps = prefs.getStringList(_prefKeyTimestamps) ?? [];
    final windowStart = now - (_windowSeconds * 1000);
    final recentTimestamps = rawTimestamps
        .map(int.parse)
        .where((ts) => ts > windowStart)
        .toList();

    if (recentTimestamps.length >= _maxPaymentsPerWindow) {
      final oldestInWindow = recentTimestamps.reduce((a, b) => a < b ? a : b);
      final resetIn =
          ((_windowSeconds * 1000) - (now - oldestInWindow)) ~/ 1000;
      return 'Too many payments. Please wait $resetIn second${resetIn == 1 ? '' : 's'} before trying again.';
    }

    return null; // allowed
  }

  /// Record a successful payment attempt.
  Future<void> recordPayment(String accountRef) async {
    final prefs = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    final windowStart = now - (_windowSeconds * 1000);

    final rawTimestamps = prefs.getStringList(_prefKeyTimestamps) ?? [];
    final updated =
        rawTimestamps.map(int.parse).where((ts) => ts > windowStart).toList()
          ..add(now);

    await prefs.setStringList(
      _prefKeyTimestamps,
      updated.map((ts) => ts.toString()).toList(),
    );
    await prefs.setString(_prefKeyLastAccount, accountRef);
    await prefs.setInt(_prefKeyLastAccountTime, now);
  }

  /// Clear all rate limit data (e.g., on sign-out).
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_prefKeyTimestamps);
    await prefs.remove(_prefKeyLastAccount);
    await prefs.remove(_prefKeyLastAccountTime);
  }
}
