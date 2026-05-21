import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'api_service.dart';

class AppUnlockService {
  static const _storage = FlutterSecureStorage();
  static const _tokenKey = 'app_unlock_token';
  static const _expiresKey = 'app_unlock_expires_at';

  static bool _guardEnabled = false;
  static String? _unlockToken;

  static bool get guardEnabled => _guardEnabled;
  static String? get unlockToken => _unlockToken;

  static Future<void> initialize() async {
    _unlockToken = await _storage.read(key: _tokenKey);
    final expires = await _storage.read(key: _expiresKey);
    if (_unlockToken != null && expires != null) {
      if (DateTime.parse(expires).isBefore(DateTime.now())) {
        await clearUnlock();
      }
    } else {
      _unlockToken = null;
    }
    try {
      final res = await http.get(Uri.parse('${ApiService.baseUrl}/app/status'));
      if (res.statusCode == 200) {
        final data = json.decode(res.body) as Map<String, dynamic>;
        _guardEnabled = data['requires_unlock'] == true;
        if (!_guardEnabled) {
          _unlockToken = 'disabled';
        }
      }
    } catch (_) {
      _guardEnabled = false;
      _unlockToken ??= 'offline';
    }
  }

  static bool get isUnlocked {
    if (!_guardEnabled) return true;
    return _unlockToken != null && _unlockToken!.isNotEmpty;
  }

  static Future<bool> unlock(String passphrase) async {
    final res = await http.post(
      Uri.parse('${ApiService.baseUrl}/app/unlock'),
      headers: {'Content-Type': 'application/json'},
      body: json.encode({'passphrase': passphrase.trim()}),
    );
    if (res.statusCode != 200) return false;
    final data = json.decode(res.body) as Map<String, dynamic>;
    _unlockToken = data['unlock_token'] as String?;
    final minutes = (data['expires_in_minutes'] as num?)?.toInt() ?? 480;
    final expiresAt = DateTime.now().add(Duration(minutes: minutes));
    await _storage.write(key: _tokenKey, value: _unlockToken);
    await _storage.write(key: _expiresKey, value: expiresAt.toIso8601String());
    return _unlockToken != null;
  }

  static Future<void> clearUnlock() async {
    _unlockToken = null;
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _expiresKey);
  }
}
