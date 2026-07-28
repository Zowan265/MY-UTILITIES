import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';
import 'package:crypto/crypto.dart';

class PaymentPinService {
  static PaymentPinService? _instance;
  static PaymentPinService get instance => _instance ??= PaymentPinService._();
  PaymentPinService._();

  static const String _pinKey = 'smartpay_payment_pin_hash';
  static const String _pinSetKey = 'smartpay_payment_pin_set';

  String _hashPin(String pin) {
    final bytes = utf8.encode('${pin}smartpay_salt_2026');
    return sha256.convert(bytes).toString();
  }

  Future<bool> isPinSet() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_pinSetKey) ?? false;
  }

  Future<void> setPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_pinKey, _hashPin(pin));
    await prefs.setBool(_pinSetKey, true);
  }

  Future<bool> verifyPin(String pin) async {
    final prefs = await SharedPreferences.getInstance();
    final stored = prefs.getString(_pinKey);
    if (stored == null) return false;
    return stored == _hashPin(pin);
  }

  Future<void> clearPin() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_pinKey);
    await prefs.setBool(_pinSetKey, false);
  }
}
