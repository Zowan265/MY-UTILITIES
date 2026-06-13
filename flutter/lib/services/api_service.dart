import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../config/api_config.dart';
import '../constants/demo_credentials.dart';
import '../models/models.dart';
import 'app_unlock_service.dart';

class ApiService {
  // Set offlineMode=true only for UI demos without a backend.
  static const bool offlineMode = false;

  static String get _localPcIp => const String.fromEnvironment(
        'LOCAL_PC_IP',
        defaultValue: ApiConfig.localPcIp,
      );

  static String get _tunnelUrl => const String.fromEnvironment(
        'TUNNEL_URL',
        defaultValue: ApiConfig.tunnelUrl,
      );

  static bool get _useLocal {
    if (offlineMode) return false;
    if (const bool.fromEnvironment('USE_PRODUCTION')) return false;
    if (const bool.fromEnvironment('USE_LOCAL_BACKEND')) return true;
    return ApiConfig.useLocalBackend;
  }

  /// Whether the app targets the local backend (for UI hints).
  static bool get useLocalBackend => _useLocal;

  static String get _androidEmulatorUrl =>
      'http://10.0.2.2:${ApiConfig.localPort}/api';
  static String get _iosSimulatorUrl =>
      'http://127.0.0.1:${ApiConfig.localPort}/api';
  static String get _localDeviceUrl =>
      'http://$_localPcIp:${ApiConfig.localPort}/api';

  static bool get _isIosSimulator {
    if (!Platform.isIOS) return false;
    return Platform.environment.containsKey('SIMULATOR_DEVICE_NAME') ||
        Platform.environment['SIMULATOR_DEVICE_NAME'] != null;
  }

  static String get baseUrl {
    if (offlineMode) return ApiConfig.productionUrl;
    if (_useLocal) {
      // A Cloudflare tunnel (if configured) wins: it works on any network.
      final tunnel = _tunnelUrl.replaceAll(RegExp(r'/+$'), '');
      if (tunnel.isNotEmpty) return '$tunnel/api';
      if (Platform.isAndroid) return _androidEmulatorUrl;
      if (Platform.isIOS) {
        return _isIosSimulator ? _iosSimulatorUrl : _localDeviceUrl;
      }
      return _localDeviceUrl;
    }
    return ApiConfig.productionUrl;
  }

  static String get apiTargetLabel {
    if (offlineMode) return 'offline demo';
    if (_useLocal) {
      if (_tunnelUrl.isNotEmpty) return 'tunnel ${_tunnelUrl}';
      if (Platform.isIOS && !_isIosSimulator) {
        return 'local Mac at $_localPcIp:${ApiConfig.localPort}';
      }
      return 'local backend (port ${ApiConfig.localPort})';
    }
    return ApiConfig.productionUrl;
  }

  static String? _responseErrorDetail(dynamic data) {
    if (data is! Map<String, dynamic>) return null;
    final detail = data['detail'];
    if (detail is String && detail.isNotEmpty) return detail;
    if (detail is List && detail.isNotEmpty) {
      final first = detail.first;
      if (first is Map && first['msg'] != null) {
        return first['msg'].toString();
      }
    }
    return null;
  }
  
  // Timeout durations (in seconds)
  static const int otpTimeoutSeconds = 120;     // 2 minutes (registration)
  static const int passwordResetTimeoutSeconds = 1800; // 30 minutes
  static const int paymentTimeoutSeconds = 120; // 2 minutes
  
  // Secure storage for sensitive data with platform-specific options
  static FlutterSecureStorage get _storage {
    if (Platform.isAndroid) {
      return const FlutterSecureStorage(
        aOptions: AndroidOptions(
          encryptedSharedPreferences: true,
          keyCipherAlgorithm: KeyCipherAlgorithm.RSA_ECB_PKCS1Padding,
          storageCipherAlgorithm: StorageCipherAlgorithm.AES_GCM_NoPadding,
        ),
      );
    }
    return const FlutterSecureStorage(
      iOptions: IOSOptions(
        accessibility: KeychainAccessibility.first_unlock,
        accountName: 'my_utilities_app',
      ),
    );
  }
  
  static String? _token;
  static User? _currentUser;
  
  // ========== GETTERS ==========
  static String? get token => _token;
  static User? get currentUser => _currentUser;
  static bool get isLoggedIn => _token != null;
  
  // ========== HEADERS ==========
  static Map<String, String> get _headers {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    if (_token != null) {
      headers['Authorization'] = 'Bearer $_token';
    }
    return headers;
  }
  
  // Async version for methods that need to ensure token is loaded
  static Future<Map<String, String>> get _authHeaders async {
    if (_token == null) {
      await loadStoredAuth();
    }
    return _headers;
  }

  static String? _adminApiErrorMessage(http.Response response, String fallback) {
    if (response.statusCode == 403) {
      try {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        final detail = body['detail']?.toString() ?? '';
        if (detail.toLowerCase().contains('admin area locked')) {
          return 'Admin area locked. Enter the master passphrase to continue.';
        }
        if (detail.isNotEmpty) return detail;
      } catch (_) {}
      return 'Admin access denied';
    }
    return fallback;
  }

  /// Auth headers plus admin unlock token (only for /admin/* API routes).
  static Future<Map<String, String>> get _adminAuthHeaders async {
    await AppUnlockService.initialize();
    final headers = Map<String, String>.from(await _authHeaders);
    final unlock = AppUnlockService.unlockToken;
    if (unlock != null &&
        unlock.isNotEmpty &&
        unlock != 'disabled' &&
        unlock != 'offline') {
      headers['X-App-Unlock-Token'] = unlock;
    }
    return headers;
  }
  
  // ========== TOKEN MANAGEMENT ==========
  static Future<void> loadStoredAuth() async {
    try {
      _token = await _storage.read(key: 'auth_token');
      final userJson = await _storage.read(key: 'user_data');
      if (userJson != null) {
        _currentUser = User.fromJson(jsonDecode(userJson));
      }
    } catch (e) {
      // Clear corrupted data
      await clearAuth();
    }
  }
  
  static Future<void> _saveAuth(String token, User user) async {
    _token = token;
    _currentUser = user;
    await _storage.write(key: 'auth_token', value: token);
    await _storage.write(key: 'user_data', value: jsonEncode(user.toJson()));
  }
  
  static Future<void> clearAuth() async {
    _token = null;
    _currentUser = null;
    await _storage.delete(key: 'auth_token');
    await _storage.delete(key: 'user_data');
  }
  
  // ========== BIOMETRIC SETTINGS ==========
  static Future<bool> isBiometricEnabled() async {
    final value = await _storage.read(key: 'biometric_enabled');
    return value == 'true';
  }
  
  static Future<void> setBiometricEnabled(bool enabled) async {
    await _storage.write(key: 'biometric_enabled', value: enabled.toString());
  }
  
  static Future<void> saveCredentialsForBiometric(String identifier, String pin) async {
    await _storage.write(key: 'bio_identifier', value: identifier);
    await _storage.write(key: 'bio_pin', value: pin);
  }
  
  static Future<Map<String, String>?> getBiometricCredentials() async {
    final identifier = await _storage.read(key: 'bio_identifier');
    final pin = await _storage.read(key: 'bio_pin');
    if (identifier != null && pin != null) {
      return {'identifier': identifier, 'pin': pin};
    }
    return null;
  }
  
  // ========== OFFLINE DEMO DATA ==========
  static final Map<String, dynamic> _demoAdminUser = {
    'id': 'admin_001',
    'full_name': 'Admin User',
    'phone': DemoCredentials.adminPhone,
    'email': 'info.utilities.mw@gmail.com',
    'is_admin': true,
    'created_at': DateTime.now().toIso8601String(),
  };

  static final Map<String, dynamic> _demoUser = {
    'id': 'demo_user_001',
    'full_name': 'Test User',
    'phone': DemoCredentials.testUserPhone,
    'email': 'info.utilities.mw@gmail.com',
    'is_admin': false,
    'created_at': DateTime.now().toIso8601String(),
  };
  
  static final List<Map<String, dynamic>> _demoUsers = [
    _demoAdminUser,
    _demoUser,
    {
      'id': 'user_002',
      'full_name': 'Grace Phiri',
      'phone': '0991234567',
      'email': 'grace@example.mw',
      'is_admin': false,
      'created_at': DateTime.now().subtract(const Duration(days: 14)).toIso8601String(),
    },
    {
      'id': 'user_003',
      'full_name': 'James Banda',
      'phone': '0887654321',
      'email': 'james@example.mw',
      'is_admin': false,
      'created_at': DateTime.now().subtract(const Duration(days: 7)).toIso8601String(),
    },
  ];

  static final List<Map<String, dynamic>> _demoAdminTransactions = [
    {
      'id': 'txn_p001',
      'user_id': 'demo_user_001',
      'provider_code': 'ESCOM_PREPAID',
      'account_number': '04199887766',
      'amount': 10000.0,
      'status': 'pending',
      'reference': 'ESP-PENDING-001',
      'customer_name': 'Test User',
      'created_at': DateTime.now().subtract(const Duration(hours: 1)).toIso8601String(),
    },
    {
      'id': 'txn_p002',
      'user_id': 'user_002',
      'provider_code': 'WATERBOARD_PREPAID',
      'account_number': '87654321',
      'amount': 2500.0,
      'status': 'pending',
      'reference': 'WBP-PENDING-002',
      'customer_name': 'Grace Phiri',
      'created_at': DateTime.now().subtract(const Duration(minutes: 30)).toIso8601String(),
    },
    {
      'id': 'txn_s001',
      'user_id': 'demo_user_001',
      'provider_code': 'DSTV',
      'account_number': '1122334455',
      'amount': 8500.0,
      'status': 'success',
      'reference': 'DSTV-OK-001',
      'token': '4455-6677-8899-0011-2233',
      'customer_name': 'Test User',
      'created_at': DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
    },
  ];

  static final List<Map<String, dynamic>> _demoTransactions = [
    {
      'id': 'txn_001',
      'user_id': 'demo_user_001',
      'provider_code': 'ESCOM_PREPAID',
      'account_number': '04123456789',
      'amount': 5000.0,
      'status': 'success',
      'reference': 'ESP123456789',
      'token': '1234-5678-9012-3456-7890',
      'customer_name': 'Demo Customer',
      'created_at': DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
    },
    {
      'id': 'txn_002',
      'user_id': 'demo_user_001',
      'provider_code': 'WATERBOARD_PREPAID',
      'account_number': '12345678',
      'amount': 3500.0,
      'status': 'success',
      'reference': 'WBP987654321',
      'token': '9876-5432-1098-7654-3210',
      'customer_name': 'Demo Customer',
      'created_at': DateTime.now().subtract(const Duration(days: 1)).toIso8601String(),
    },
    {
      'id': 'txn_003',
      'user_id': 'demo_user_001',
      'provider_code': 'DSTV',
      'account_number': '1234567890',
      'amount': 15000.0,
      'status': 'success',
      'reference': 'DSTV456789123',
      'package_name': 'Compact Plus',
      'customer_name': 'Demo Customer',
      'created_at': DateTime.now().subtract(const Duration(days: 3)).toIso8601String(),
    },
  ];
  
  static final List<Map<String, dynamic>> _demoSavedAccounts = [
    {
      'id': 'acc_001',
      'user_id': 'demo_user_001',
      'nickname': 'Home Electricity',
      'provider_code': 'ESCOM_PREPAID',
      'account_number': '04123456789',
      'customer_name': 'Demo Customer',
    },
    {
      'id': 'acc_002',
      'user_id': 'demo_user_001',
      'nickname': 'Office Water',
      'provider_code': 'WATERBOARD_PREPAID',
      'account_number': '12345678',
      'customer_name': 'Demo Customer',
    },
  ];
  
  static final List<Map<String, dynamic>> _demoMeters = [
    {
      'meter_number': '04123456789',
      'provider_code': 'ESCOM',
      'nickname': 'Home Meter',
      'balance_units': 54.0,
      'effective_balance_units': 54.0,
      'balance_source': 'estimated',
      'balance_estimate': {
        'estimated_balance_units': 54.0,
        'needs_recharge': false,
        'estimated_days_remaining': 6,
        'days_since_check_in': 12,
        'avg_daily_usage': 8.0,
      },
    },
    {
      'meter_number': '12345678',
      'provider_code': 'LWB',
      'nickname': 'Office Water',
      'balance_units': 1.8,
      'effective_balance_units': 1.8,
      'balance_source': 'estimated',
      'balance_estimate': {
        'estimated_balance_units': 1.8,
        'needs_recharge': true,
        'estimated_days_remaining': 1,
        'days_since_check_in': 5,
        'avg_daily_usage': 1.5,
      },
    },
  ];
  
  static final Map<String, dynamic> _demoInsights = {
    'total_spent_this_month': 23500.0,
    'average_monthly': 21000.0,
    'trend': 'up',
    'trend_percentage': 11.9,
    'by_category': {
      'electricity': 12000.0,
      'water': 6500.0,
      'tv': 5000.0,
    },
    'prediction_next_month': 24500.0,
    'summary': {
      'this_month_total': 23500,
      'last_month_total': 21000,
      'change_percentage': 11.9,
      'transaction_count': 12,
      'average_transaction': 1958,
      'total_spent_all_time': 125000,
    },
    'by_provider': {
      'ESCOM': {'total': 12000, 'count': 5},
      'LLWB': {'total': 6500, 'count': 4},
      'DSTV': {'total': 5000, 'count': 3},
    },
    'tips': [
      {
        'type': 'success',
        'title': 'Good job!',
        'description': 'You spent less on water this month',
      },
      {
        'type': 'warning',
        'title': 'Electricity usage up',
        'description': 'Your electricity spending increased by 15%',
      },
    ],
    'low_balance_meters': [],
  };

  // ========== AUTHENTICATION ==========

  static Future<Map<String, dynamic>> _devFallbackLogin(String identifier, String pin) async {
    if (!_useLocal || offlineMode) return {'success': false};
    if (DemoCredentials.matchesAdmin(identifier, pin)) {
      final user = User.fromJson(_demoAdminUser);
      await _saveAuth('demo_admin_token_${DateTime.now().millisecondsSinceEpoch}', user);
      return {'success': true, 'user': user, 'offline_fallback': true};
    }
    if (DemoCredentials.matchesTestUser(identifier, pin)) {
      final user = User.fromJson(_demoUser);
      await _saveAuth('demo_token_${DateTime.now().millisecondsSinceEpoch}', user);
      return {'success': true, 'user': user, 'offline_fallback': true};
    }
    return {'success': false};
  }

  static Future<http.Response> _postJson(
    Uri uri,
    Map<String, dynamic> body, {
    Duration timeout = const Duration(seconds: 15),
  }) async {
    return http
        .post(
          uri,
          headers: {'Content-Type': 'application/json', 'Connection': 'close'},
          body: jsonEncode(body),
        )
        .timeout(timeout);
  }

  static Future<Map<String, dynamic>> login(String identifier, String pin) async {
    // OFFLINE MODE: Accept demo credentials
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 500));
      if (DemoCredentials.matchesAdmin(identifier, pin)) {
        final user = User.fromJson(_demoAdminUser);
        await _saveAuth('demo_admin_token_${DateTime.now().millisecondsSinceEpoch}', user);
        return {'success': true, 'user': user};
      }
      if (DemoCredentials.matchesTestUser(identifier, pin)) {
        final user = User.fromJson(_demoUser);
        await _saveAuth('demo_token_${DateTime.now().millisecondsSinceEpoch}', user);
        return {'success': true, 'user': user};
      }
      return {
        'success': false,
        'error': 'Invalid credentials. Admin: ${DemoCredentials.adminPhone} / ${DemoCredentials.adminPin}',
      };
    }
    
    try {
      http.Response response;
      try {
        response = await _postJson(
          Uri.parse('$baseUrl/auth/login'),
          {'identifier': identifier, 'pin': pin},
        );
      } catch (_) {
        // One quick retry — helps when the server drops a keep-alive connection.
        response = await _postJson(
          Uri.parse('$baseUrl/auth/login'),
          {'identifier': identifier, 'pin': pin},
          timeout: const Duration(seconds: 20),
        );
      }

      if (response.body.isEmpty) {
        final fallback = await _devFallbackLogin(identifier, pin);
        if (fallback['success'] == true) return fallback;
        return {
          'success': false,
          'error': 'Server returned an empty response. Check that the backend is running at $baseUrl',
        };
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        final fallback = await _devFallbackLogin(identifier, pin);
        if (fallback['success'] == true) return fallback;
        return {
          'success': false,
          'error': 'Invalid response from server.',
        };
      }
      final data = decoded;
      
      if (response.statusCode == 200 && data['access_token'] != null) {
        final userJson = data['user'];
        if (userJson is! Map<String, dynamic>) {
          return {
            'success': false,
            'error': 'Login response missing user profile.',
          };
        }
        final user = User.fromJson(userJson);
        await _saveAuth(data['access_token'] as String, user);
        return {'success': true, 'user': user};
      }
      
      return {
        'success': false,
        'error': _responseErrorDetail(data) ?? 'Login failed (${response.statusCode})',
      };
    } catch (e) {
      final fallback = await _devFallbackLogin(identifier, pin);
      if (fallback['success'] == true) return fallback;
      return {
        'success': false,
        'error':
            'Cannot reach $baseUrl\n'
            '• Start backend: cd backend && uvicorn server:app --reload --host 0.0.0.0 --port 8001\n'
            '• Physical iPhone: run flutter/scripts/sync-local-ip.sh then fully restart the app\n'
            '• Same Wi‑Fi as your Mac (current IP: $_localPcIp)',
      };
    }
  }
  
  static Future<Map<String, dynamic>> register({
    required String fullName,
    required String pin,
    String? phone,
    String? email,
  }) async {
    // OFFLINE MODE: Simulate registration
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 500));
      return {
        'success': true,
        'message': 'Demo registration successful',
        'identifier': phone ?? email ?? 'demo_user',
        'devOtp': '123456',
        'expiresInSeconds': otpTimeoutSeconds,
      };
    }
    
    try {
      final body = <String, dynamic>{
        'full_name': fullName,
        'pin': pin,
      };
      if (phone != null) body['phone'] = phone;
      if (email != null) body['email'] = email;
      
      final response = await http.post(
        Uri.parse('$baseUrl/auth/register'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 30));
      
      final data = jsonDecode(response.body);
      
      if (response.statusCode == 200) {
        return {
          'success': true,
          'message': data['message'],
          'identifier': data['identifier'],
          'devOtp': data['dev_otp'],
          'expiresInSeconds': data['expires_in_seconds'] ?? otpTimeoutSeconds,
        };
      }
      
      return {
        'success': false,
        'error': _responseErrorDetail(data) ?? 'Registration failed',
      };
    } catch (e) {
      return {'success': false, 'error': 'Connection error: ${e.toString()}'};
    }
  }
  
  static Future<Map<String, dynamic>> verifyRegistration(String identifier, String code) async {
    // OFFLINE MODE: Accept any OTP
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 500));
      if (code == '123456') {
        final user = User.fromJson(_demoUser);
        await _saveAuth('demo_token_${DateTime.now().millisecondsSinceEpoch}', user);
        return {'success': true, 'user': user};
      }
      return {'success': false, 'error': 'Invalid OTP. Use: 123456'};
    }
    
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/verify-registration'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'identifier': identifier, 'code': code}),
      ).timeout(const Duration(seconds: 30));
      
      final data = jsonDecode(response.body);
      
      if (response.statusCode == 200 && data['access_token'] != null) {
        final user = User.fromJson(data['user']);
        await _saveAuth(data['access_token'], user);
        return {'success': true, 'user': user};
      }
      
      return {'success': false, 'error': data['detail'] ?? 'Verification failed'};
    } catch (e) {
      return {'success': false, 'error': 'Connection error: ${e.toString()}'};
    }
  }
  
  static Future<Map<String, dynamic>> resendOtp(String identifier) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/resend-otp?identifier=${Uri.encodeComponent(identifier)}'),
        headers: {'Content-Type': 'application/json'},
      ).timeout(const Duration(seconds: 30));
      
      final data = jsonDecode(response.body);
      
      if (response.statusCode == 200) {
        return {
          'success': true,
          'devOtp': data['dev_otp'],
          'expiresInSeconds': data['expires_in_seconds'] ?? otpTimeoutSeconds,
        };
      }
      
      return {'success': false, 'error': data['detail'] ?? 'Failed to resend code'};
    } catch (e) {
      return {'success': false, 'error': 'Connection error: ${e.toString()}'};
    }
  }
  
  static Future<Map<String, dynamic>> forgotPin(String identifier) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/forgot-pin'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'identifier': identifier}),
      ).timeout(const Duration(seconds: 30));
      
      final data = jsonDecode(response.body);
      
      if (response.statusCode == 200) {
        return {
          'success': true,
          'devOtp': data['dev_otp'],
          'expiresInSeconds': data['expires_in_seconds'] ?? passwordResetTimeoutSeconds,
        };
      }
      
      return {'success': false, 'error': data['detail'] ?? 'Failed to send reset code'};
    } catch (e) {
      return {'success': false, 'error': 'Connection error: ${e.toString()}'};
    }
  }
  
  static Future<Map<String, dynamic>> resetPin(String identifier, String code, String newPin) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/reset-pin'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'identifier': identifier,
          'code': code,
          'new_pin': newPin,
        }),
      ).timeout(const Duration(seconds: 30));
      
      final data = jsonDecode(response.body);
      
      if (response.statusCode == 200 && data['access_token'] != null) {
        final user = User.fromJson(data['user']);
        await _saveAuth(data['access_token'], user);
        return {'success': true, 'user': user};
      }
      
      return {'success': false, 'error': data['detail'] ?? 'PIN reset failed'};
    } catch (e) {
      return {'success': false, 'error': 'Connection error: ${e.toString()}'};
    }
  }
  
  // ========== PROVIDERS ==========
  static Future<List<Provider>> getProviders() async {
    // OFFLINE MODE: Return demo providers
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return [
        Provider(code: 'ESCOM_PREPAID', name: 'ESCOM Prepaid', type: 'electricity', icon: 'bolt'),
        Provider(code: 'ESCOM_POSTPAID', name: 'ESCOM Postpaid', type: 'electricity', icon: 'bolt'),
        Provider(code: 'WATERBOARD_PREPAID', name: 'Water Board Prepaid', type: 'water', icon: 'water_drop'),
        Provider(code: 'WATERBOARD_POSTPAID', name: 'Water Board Postpaid', type: 'water', icon: 'water_drop'),
        Provider(code: 'DSTV', name: 'DStv', type: 'tv', icon: 'tv'),
        Provider(code: 'GOTV', name: 'GOtv', type: 'tv', icon: 'tv'),
        Provider(code: 'STARTIMES', name: 'StarTimes', type: 'tv', icon: 'tv'),
      ];
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/providers'),
        headers: _headers,
      ).timeout(const Duration(seconds: 30));
      
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((p) => Provider.fromJson(p)).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }
  
  static Future<List<TvPackage>> getTvPackages(String providerCode) async {
    // OFFLINE MODE: Return demo TV packages
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      if (providerCode == 'DSTV') {
        return [
          TvPackage(id: 'DSTV_ACCESS', providerCode: 'DSTV', name: 'DStv Access', price: 4500),
          TvPackage(id: 'DSTV_FAMILY', providerCode: 'DSTV', name: 'DStv Family', price: 9500),
          TvPackage(id: 'DSTV_COMPACT', providerCode: 'DSTV', name: 'DStv Compact', price: 15000),
          TvPackage(id: 'DSTV_COMPACT_PLUS', providerCode: 'DSTV', name: 'DStv Compact Plus', price: 22000),
          TvPackage(id: 'DSTV_PREMIUM', providerCode: 'DSTV', name: 'DStv Premium', price: 35000),
        ];
      } else if (providerCode == 'GOTV') {
        return [
          TvPackage(id: 'GOTV_LITE', providerCode: 'GOTV', name: 'GOtv Lite', price: 1500),
          TvPackage(id: 'GOTV_VALUE', providerCode: 'GOTV', name: 'GOtv Value', price: 3500),
          TvPackage(id: 'GOTV_PLUS', providerCode: 'GOTV', name: 'GOtv Plus', price: 6500),
          TvPackage(id: 'GOTV_MAX', providerCode: 'GOTV', name: 'GOtv Max', price: 9000),
        ];
      }
      return [];
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/tv-packages/$providerCode'),
        headers: _headers,
      ).timeout(const Duration(seconds: 30));
      
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((p) => TvPackage.fromJson(p)).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }
  
  // ========== TRANSACTIONS ==========
  static Future<List<Transaction>> getTransactions() async {
    // OFFLINE MODE: Return demo transactions
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return _demoTransactions.map((t) => Transaction.fromJson(t)).toList();
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/transactions'),
        headers: _headers,
      ).timeout(const Duration(seconds: 30));
      
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((t) => Transaction.fromJson(t)).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }
  
  static Future<Map<String, dynamic>> getStats() async {
    // OFFLINE MODE: Return demo stats
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'total_transactions': 47,
        'total_amount': 156000.0,
        'this_month': 23500.0,
        'last_month': 21000.0,
        'pending': 0,
        'completed': 47,
        'failed': 2,
      };
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/stats'),
        headers: _headers,
      ).timeout(const Duration(seconds: 30));
      
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return {};
    } catch (e) {
      return {};
    }
  }
  
  // ========== METER VALIDATION (PayChangu) ==========
  static String? _billerIdForProvider(String providerCode) {
    const map = {
      'ESCOM': 'escom',
      'LWB': 'llwb',
      'LLWB': 'llwb',
      'BWB': 'bwb',
      'NRWB': 'nrwb',
      'MRA': 'mra',
      'MASM': 'masm',
    };
    return map[providerCode.toUpperCase()] ?? providerCode.toLowerCase();
  }

  static Future<Map<String, dynamic>> validateMeter(
    String providerCode,
    String meterNumber, {
    double? amount,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 500));
      return {
        'valid': true,
        'customer_name': 'Demo Customer',
        'address': 'Area 49, Lilongwe',
        'meter_type': providerCode.contains('PREPAID') ? 'Prepaid' : 'Postpaid',
      };
    }

    final billerId = _billerIdForProvider(providerCode);
    if (billerId == null) {
      return {'success': true, 'valid': true, 'skipped': true};
    }

    try {
      final body = <String, dynamic>{
        'biller_id': billerId,
        'account_number': meterNumber,
      };
      if (amount != null) body['amount'] = amount;

      final response = await http
          .post(
            Uri.parse('$baseUrl/paychangu/validate'),
            headers: _headers,
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 120));

      final decoded = jsonDecode(response.body) as Map<String, dynamic>;
      final name = decoded['customer_name'] ??
          (decoded['data'] is Map ? decoded['data']['customer_name'] : null);
      if (name != null && decoded['customer_name'] == null) {
        decoded['customer_name'] = name;
      }
      return decoded;
    } catch (e) {
      return {
        'success': true,
        'valid': true,
        'validation_degraded': true,
        'message':
            'Validation timed out. You can continue — your meter will be checked at payment.',
      };
    }
  }

  static String? customerNameFromValidation(Map<String, dynamic>? validation) {
    if (validation == null) return null;
    final direct = validation['customer_name'];
    if (direct != null && direct.toString().trim().isNotEmpty) {
      return direct.toString().trim();
    }
    final data = validation['data'];
    if (data is Map) {
      for (final key in [
        'customer_name',
        'account_name',
        'account_holder',
        'account_holder_name',
        'holder_name',
        'name',
        'full_name',
        'subscriber_name',
        'meter_owner',
        'details',
      ]) {
        final v = data[key];
        if (v != null && v.toString().trim().isNotEmpty) {
          return v.toString().trim();
        }
      }
    }
    return null;
  }
  
  // ========== PAYMENTS (PayChangu) ==========
  static Future<Map<String, dynamic>> createTransaction({
    required String providerCode,
    required String accountNumber,
    required double amount,
    String? packageName,
    String? customerName,
  }) async {
    // OFFLINE MODE: Create demo transaction
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 500));
      final txnId = 'demo_txn_${DateTime.now().millisecondsSinceEpoch}';
      return {
        'success': true,
        'transaction': Transaction.fromJson({
          'id': txnId,
          'user_id': 'demo_user_001',
          'provider_code': providerCode,
          'account_number': accountNumber,
          'amount': amount,
          'status': 'pending',
          'reference': 'DEMO${DateTime.now().millisecondsSinceEpoch}',
          'customer_name': 'Demo Customer',
          'created_at': DateTime.now().toIso8601String(),
        }),
        'paymentTimeoutSeconds': paymentTimeoutSeconds,
      };
    }
    
    try {
      final body = <String, dynamic>{
        'provider_code': providerCode,
        'account_number': accountNumber,
        'amount': amount,
      };
      if (packageName != null) body['package_name'] = packageName;
      if (customerName != null && customerName.trim().isNotEmpty) {
        body['customer_name'] = customerName.trim();
      }

      final response = await http.post(
        Uri.parse('$baseUrl/transactions'),
        headers: _headers,
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 30));
      
      final data = jsonDecode(response.body);
      
      if (response.statusCode == 200) {
        return {
          'success': true,
          'transaction': Transaction.fromJson(data),
          'paymentTimeoutSeconds': data['payment_timeout_seconds'] ?? paymentTimeoutSeconds,
          'creditRepayment': (data['credit_repayment'] ?? 0).toDouble(),
          'hasOutstandingCredit': data['has_outstanding_credit'] == true,
          'fee': (data['fee'] ?? 0).toDouble(),
          'total': (data['total'] ?? 0).toDouble(),
          'chargeBase': (data['charge_base'] ?? data['amount'] ?? 0).toDouble(),
        };
      }
      
      return {'success': false, 'error': data['detail'] ?? 'Failed to create transaction'};
    } catch (e) {
      return {'success': false, 'error': 'Connection error: ${e.toString()}'};
    }
  }
  
  static Future<Map<String, dynamic>> initiatePayment(String transactionId) async {
    // OFFLINE MODE: Simulate payment success
    if (offlineMode) {
      await Future.delayed(const Duration(seconds: 1));
      return {
        'success': true,
        'checkoutUrl': null,
        'status': 'success',
        'token': '${_generateDemoToken()}-${_generateDemoToken()}-${_generateDemoToken()}-${_generateDemoToken()}',
        'reference': 'DEMO${DateTime.now().millisecondsSinceEpoch}',
      };
    }

    try {
      final uri = Uri.parse('$baseUrl/payments/initiate').replace(
        queryParameters: {
          'transaction_id': transactionId,
          'client': 'app',
        },
      );
      final response = await http
          .post(uri, headers: _headers)
          .timeout(const Duration(seconds: 30));

      final data = jsonDecode(response.body) as Map<String, dynamic>;

      if (response.statusCode == 200 && data['success'] == true) {
        final checkout =
            data['payment_url'] ?? data['checkout_url'] ?? data['paymentUrl'];
        return {
          'success': true,
          'checkoutUrl': checkout?.toString(),
          'status': data['status']?.toString(),
          'token': data['token']?.toString(),
          'reference': data['reference']?.toString(),
        };
      }

      return {
        'success': false,
        'error': data['detail']?.toString() ?? 'Payment failed',
      };
    } catch (e) {
      return {'success': false, 'error': 'Connection error: ${e.toString()}'};
    }
  }

  /// Poll PayChangu + fulfillment (public status endpoint, works with auth header).
  static Future<Map<String, dynamic>> syncPaymentByTransactionId(
    String transactionId,
  ) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'status': 'success',
        'token': '1234-5678-9012-3456',
        'id': transactionId,
      };
    }

    try {
      final response = await http
          .get(
            Uri.parse(
              '$baseUrl/transactions/status/$transactionId?sync=true&quick=true',
            ),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 45));
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      }
      final data = jsonDecode(response.body);
      return {'error': data['detail'] ?? 'Status check failed'};
    } catch (e) {
      return {'error': 'Connection error: ${e.toString()}'};
    }
  }

  static Future<Map<String, dynamic>> syncPaymentByReference(String txRef) async {
    if (offlineMode) {
      return {'status': 'success', 'token': '1234-5678-9012-3456', 'reference': txRef};
    }

    try {
      final response = await http
          .get(
            Uri.parse(
              '$baseUrl/transactions/status/ref/${Uri.encodeComponent(txRef)}?sync=true&quick=true',
            ),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 45));
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      }
      final data = jsonDecode(response.body);
      return {'error': data['detail'] ?? 'Status check failed'};
    } catch (e) {
      return {'error': 'Connection error: ${e.toString()}'};
    }
  }

  static Future<Map<String, dynamic>> verifyPayment(String transactionId) async {
    if (offlineMode) {
      return {
        'success': true,
        'transaction': {'status': 'success', 'token': '1234-5678-9012-3456'},
      };
    }

    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/payments/verify/$transactionId'),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 45));
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      }
      final data = jsonDecode(response.body);
      return {'error': data['detail'] ?? 'Verify failed'};
    } catch (e) {
      return {'error': 'Connection error: ${e.toString()}'};
    }
  }

  static Future<Map<String, dynamic>> retryPaymentFulfillment(
    String transactionId,
  ) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/payments/fulfill/$transactionId'),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 60));
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      }
      final data = jsonDecode(response.body);
      return {'error': data['detail'] ?? 'Fulfillment retry failed'};
    } catch (e) {
      return {'error': 'Connection error: ${e.toString()}'};
    }
  }
  
  // Helper to generate demo tokens
  static String _generateDemoToken() {
    const chars = '0123456789';
    return List.generate(4, (i) => chars[(DateTime.now().microsecond + i * 7) % chars.length]).join();
  }
  
  static Future<Map<String, dynamic>> getPaymentStatus(String transactionId) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'status': 'success',
        'token': '1234-5678-9012-3456',
      };
    }

    try {
      final response = await http
          .get(
            Uri.parse(
              '$baseUrl/payments/status/$transactionId?sync=true',
            ),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 45));

      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      }
      final data = jsonDecode(response.body);
      return {'error': data['detail'] ?? 'Status check failed'};
    } catch (e) {
      return {'error': 'Connection error: ${e.toString()}'};
    }
  }
  
  // ========== SAVED ACCOUNTS ==========
  static Future<List<SavedAccount>> getSavedAccounts() async {
    // OFFLINE MODE: Return demo saved accounts
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return _demoSavedAccounts.map((a) => SavedAccount.fromJson(a)).toList();
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/accounts'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((a) => SavedAccount.fromJson(a)).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }
  
  // ========== SUBSCRIPTIONS ==========
  static Future<List<Subscription>> getSubscriptions() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/subscriptions'),
        headers: _headers,
      ).timeout(const Duration(seconds: 30));
      
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((s) => Subscription.fromJson(s)).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  // ========== REAL-TIME MONITORING ==========
  static Future<Map<String, dynamic>> getMonitoringDashboard() async {
    // OFFLINE MODE: Return demo monitoring data
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'meters': _demoMeters,
        'alerts': [
          {'id': 'alert_001', 'type': 'low_balance', 'meter_number': '12345678', 'message': 'Water meter balance low', 'created_at': DateTime.now().subtract(const Duration(hours: 2)).toIso8601String()},
        ],
        'summary': {
          'total_meters': 2,
          'active_alerts': 1,
          'average_usage': 8.7,
        },
      };
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/monitoring/dashboard'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return {'meters': [], 'alerts': [], 'summary': {}};
    } catch (e) {
      return {'meters': [], 'alerts': [], 'summary': {}};
    }
  }

  static Future<Map<String, dynamic>> getMeterHistory(String meterNumber, String providerCode, String period) async {
    // OFFLINE MODE: Return demo history
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      final readings = List.generate(7, (i) => {
        'date': DateTime.now().subtract(Duration(days: i)).toIso8601String(),
        'reading': 100 - (i * 12.5),
        'usage': 12.5,
      });
      return {
        'readings': readings,
        'statistics': {
          'average_daily': 12.5,
          'total_period': 87.5,
          'trend': 'stable',
        },
      };
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/monitoring/meters/$meterNumber/history?provider_code=$providerCode&period=$period'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return {'readings': [], 'statistics': {}};
    } catch (e) {
      return {'readings': [], 'statistics': {}};
    }
  }

  static Future<Map<String, dynamic>> addMeterForMonitoring(
    String meterNumber,
    String providerCode,
  ) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      return {'success': true, 'message': 'Meter added for monitoring'};
    }

    try {
      final uri = Uri.parse('$baseUrl/monitoring/meters/add').replace(
        queryParameters: {
          'meter_number': meterNumber,
          'provider_code': providerCode,
        },
      );
      final response = await http.post(
        uri,
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return {'success': false};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> syncMeterLive(
    String meterNumber,
    String providerCode, {
    bool force = false,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'success': true,
        'synced': true,
        'has_live_balance': true,
        'balance_units': 25.5,
        'live_sync': {'source': 'demo', 'has_live_balance': true},
      };
    }

    try {
      final uri = Uri.parse('$baseUrl/monitoring/meters/$meterNumber/sync').replace(
        queryParameters: {
          'provider_code': providerCode,
          'force': force.toString(),
        },
      );
      final response = await http.post(
        uri,
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 120));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return {
        'success': false,
        'message': response.body,
      };
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> physicalMeterCheckIn(
    String meterNumber,
    String providerCode,
    double currentBalance, {
    String? checkInDate,
    bool useLiveBalance = false,
    bool linkLive = true,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'success': true,
        'estimate': {
          'estimated_balance_units': currentBalance,
          'needs_recharge': currentBalance <= 15,
          'days_since_check_in': 0,
        },
      };
    }

    try {
      final params = <String, String>{
        'provider_code': providerCode,
        'current_balance': currentBalance.toString(),
        'use_live_balance': useLiveBalance.toString(),
        'link_live': linkLive.toString(),
      };
      if (checkInDate != null && checkInDate.isNotEmpty) {
        params['check_in_date'] = checkInDate;
      }
      final uri = Uri.parse('$baseUrl/monitoring/meters/$meterNumber/check-in')
          .replace(queryParameters: params);
      final response = await http.post(
        uri,
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      final body = jsonDecode(response.body);
      if (body is Map<String, dynamic>) {
        return {
          'success': false,
          'message': _responseErrorDetail(body) ?? response.body,
        };
      }
      return {'success': false, 'message': response.body};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> getMeterBalanceEstimate(
    String meterNumber,
    String providerCode, {
    double? avgDailyUsage,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      return {
        'success': true,
        'estimate': {
          'estimated_balance_units': 54.0,
          'days_since_check_in': 12,
          'needs_recharge': false,
          'avg_daily_usage': 8.0,
        },
      };
    }

    try {
      final params = <String, String>{'provider_code': providerCode};
      if (avgDailyUsage != null) {
        params['avg_daily_usage'] = avgDailyUsage.toString();
      }
      final uri = Uri.parse('$baseUrl/monitoring/meters/$meterNumber/estimate')
          .replace(queryParameters: params);
      final response = await http.get(
        uri,
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return {'success': false};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> getCheckInPrefill(
    String meterNumber,
    String providerCode,
  ) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      return {
        'success': true,
        'supports_live_sync': true,
        'paychangu_available': true,
        'paychangu_balance_units': 54.0,
        'customer_name': 'Demo Customer',
      };
    }

    try {
      final uri = Uri.parse(
        '$baseUrl/monitoring/meters/$meterNumber/check-in/prefill',
      ).replace(queryParameters: {'provider_code': providerCode});
      final response = await http.get(
        uri,
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return {'success': false, 'paychangu_available': false};
    } catch (e) {
      return {'success': false, 'paychangu_available': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> createMeterAlert(String meterNumber, String alertType, double threshold) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {'success': true, 'message': 'Alert created successfully'};
    }
    
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/monitoring/alerts?meter_number=$meterNumber&alert_type=$alertType&threshold=$threshold'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      
      return jsonDecode(response.body);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // ========== ORGANIZATION / CHEQUE PAYMENTS ==========
  static Future<List<dynamic>> getMyOrganizations() async {
    // OFFLINE MODE: Return demo organizations
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return [
        {'id': 'org_001', 'name': 'Demo Company Ltd', 'type': 'business', 'role': 'admin', 'members': 5},
      ];
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/organizations/my'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> getOrganizationDetails(String orgId) async {
    // OFFLINE MODE: Return demo organization details
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'id': orgId,
        'name': 'Demo Company Ltd',
        'type': 'business',
        'members': [
          {'name': 'Admin User', 'role': 'admin', 'email': 'info.utilities.mw@gmail.com'},
          {'name': 'Staff User', 'role': 'member', 'email': 'staff@demo.com'},
        ],
        'pending_payments': [],
        'balance': 50000.0,
      };
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/organizations/$orgId'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return {};
    } catch (e) {
      return {};
    }
  }

  static Future<Map<String, dynamic>> registerOrganization(Map<String, dynamic> data) async {
    // OFFLINE MODE: Simulate organization registration
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 500));
      return {'success': true, 'id': 'org_demo_${DateTime.now().millisecondsSinceEpoch}', 'message': 'Organization registered'};
    }
    
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/organizations/register'),
        headers: await _authHeaders,
        body: jsonEncode(data),
      ).timeout(const Duration(seconds: 30));
      
      return jsonDecode(response.body);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> addOrganizationMeter(String orgId, Map<String, dynamic> data) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/organizations/$orgId/meters'),
        headers: await _authHeaders,
        body: jsonEncode(data),
      ).timeout(const Duration(seconds: 30));
      
      return jsonDecode(response.body);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> createChequeRequest(String orgId, Map<String, dynamic> data) async {
    return createOrganizationPayment(orgId, data, paymentMethod: 'cheque');
  }

  static Future<Map<String, dynamic>> createOrganizationPayment(
    String orgId,
    Map<String, dynamic> data, {
    required String paymentMethod,
  }) async {
    try {
      final body = Map<String, dynamic>.from(data);
      body['payment_method'] = paymentMethod;

      final response = await http.post(
        Uri.parse('$baseUrl/organizations/$orgId/payments'),
        headers: await _authHeaders,
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 60));

      final decoded = jsonDecode(response.body);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (decoded is Map && decoded['transaction'] is Map) {
          return {
            ...Map<String, dynamic>.from(decoded),
            'success': decoded['success'] ?? true,
            'transaction': Transaction.fromJson(
              Map<String, dynamic>.from(decoded['transaction'] as Map),
            ),
          };
        }
        return {
          ...Map<String, dynamic>.from(decoded as Map),
          'success': (decoded as Map)['success'] ?? true,
        };
      }
      return {
        'success': false,
        'error': _responseErrorDetail(decoded),
      };
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // ========== LANDLORD & TENANT ==========

  static Future<Map<String, dynamic>> getLandlordProperties() async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'owned': [
          {
            'id': 'prop_demo_1',
            'name': 'Airbnb Block A',
            'address': 'Area 47, Lilongwe',
            'district': 'Lilongwe',
            'units': [
              {
                'id': 'unit_demo_1',
                'unit_name': 'Unit 1',
                'meter_number': '12345678901',
                'provider_code': 'ESCOM',
                'tenant': null,
              },
              {
                'id': 'unit_demo_2',
                'unit_name': 'Unit 2',
                'meter_number': '12345678902',
                'provider_code': 'ESCOM',
                'tenant': {'name': 'Guest Tenant'},
              },
            ],
          },
        ],
        'rented': [],
        'tenant_assignments': [],
      };
    }

    try {
      final response = await http
          .get(
            Uri.parse('$baseUrl/landlord/properties'),
            headers: await _authHeaders,
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      }
      return {'owned': [], 'rented': [], 'tenant_assignments': []};
    } catch (e) {
      return {'owned': [], 'rented': [], 'tenant_assignments': []};
    }
  }

  static Future<List<Map<String, dynamic>>> getLandlordPayableUnits() async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      return [
        {
          'unit_id': 'unit_demo_1',
          'unit_name': 'Unit 1',
          'meter_number': '12345678901',
          'provider_code': 'ESCOM',
          'property_id': 'prop_demo_1',
          'property_name': 'Airbnb Block A',
        },
        {
          'unit_id': 'unit_demo_2',
          'unit_name': 'Unit 2',
          'meter_number': '12345678902',
          'provider_code': 'ESCOM',
          'property_id': 'prop_demo_1',
          'property_name': 'Airbnb Block A',
        },
      ];
    }

    try {
      final response = await http
          .get(
            Uri.parse('$baseUrl/landlord/units'),
            headers: await _authHeaders,
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
        return List<Map<String, dynamic>>.from(data['units'] ?? []);
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> createLandlordProperty(
    Map<String, dynamic> data,
  ) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 400));
      return {'success': true, 'property': {'id': 'prop_demo_new', ...data}};
    }

    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/landlord/properties'),
            headers: await _authHeaders,
            body: jsonEncode(data),
          )
          .timeout(const Duration(seconds: 30));
      return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> addLandlordUnit(
    String propertyId,
    Map<String, dynamic> data,
  ) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 400));
      return {'success': true};
    }

    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/landlord/properties/$propertyId/units'),
            headers: await _authHeaders,
            body: jsonEncode(data),
          )
          .timeout(const Duration(seconds: 30));
      return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> createLandlordPayment(
    Map<String, dynamic> data, {
    required String paymentMethod,
  }) async {
    try {
      final body = Map<String, dynamic>.from(data);
      body['payment_method'] = paymentMethod;

      final response = await http
          .post(
            Uri.parse('$baseUrl/landlord/payments'),
            headers: await _authHeaders,
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 60));

      final decoded = jsonDecode(response.body);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        if (decoded is Map && decoded['transaction'] is Map) {
          return {
            ...Map<String, dynamic>.from(decoded),
            'success': decoded['success'] ?? true,
            'transaction': Transaction.fromJson(
              Map<String, dynamic>.from(decoded['transaction'] as Map),
            ),
          };
        }
        return {
          ...Map<String, dynamic>.from(decoded as Map),
          'success': (decoded as Map)['success'] ?? true,
        };
      }
      return {
        'success': false,
        'error': _responseErrorDetail(decoded),
      };
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // ========== EMERGENCY CREDIT (LINE OF CREDIT) ==========

  static Future<Map<String, dynamic>> getEmergencyCreditEligibility() async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      return {
        'eligible': true,
        'max_amount': 15000,
        'credit_term_days': 21,
        'outstanding': {'has_outstanding': false, 'remaining': 0},
      };
    }
    try {
      final response = await http
          .get(
            Uri.parse('$baseUrl/emergency-credit/eligibility'),
            headers: await _authHeaders,
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      }
      return {'eligible': false, 'reason': _responseErrorDetail(jsonDecode(response.body))};
    } catch (e) {
      return {'eligible': false, 'reason': 'Connection error: $e'};
    }
  }

  static Future<Map<String, dynamic>> getEmergencyCreditCheckoutPreview(
    double amount,
  ) async {
    if (offlineMode) {
      final fee = amount * 0.04;
      return {
        'utility_amount': amount,
        'credit_repayment': 0.0,
        'fee': fee,
        'total': amount + fee,
        'has_outstanding_credit': false,
      };
    }
    try {
      final uri = Uri.parse('$baseUrl/emergency-credit/checkout-preview').replace(
        queryParameters: {'amount': amount.toString()},
      );
      final response = await http
          .get(uri, headers: await _authHeaders)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      }
      return {};
    } catch (e) {
      return {};
    }
  }

  static Future<List<Map<String, dynamic>>> getEmergencyCredits() async {
    if (offlineMode) return [];
    try {
      final response = await http
          .get(
            Uri.parse('$baseUrl/emergency-credit'),
            headers: await _authHeaders,
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as List;
        return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> requestEmergencyCredit({
    required String providerCode,
    required String accountNumber,
    required double amount,
    String? reason,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 500));
      return {
        'success': true,
        'message': 'Demo credit disbursed',
        'credit': {
          'amount': amount,
          'provider_code': providerCode,
          'status': 'disbursed',
          'token': _generateDemoToken(),
        },
      };
    }
    try {
      final body = <String, dynamic>{
        'provider_code': providerCode,
        'account_number': accountNumber,
        'amount': amount,
      };
      if (reason != null && reason.trim().isNotEmpty) {
        body['reason'] = reason.trim();
      }
      final response = await http
          .post(
            Uri.parse('$baseUrl/emergency-credit/request'),
            headers: await _authHeaders,
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 120));
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return {'success': true, ...data};
      }
      return {
        'success': false,
        'error': _responseErrorDetail(data) ?? 'Credit request failed',
      };
    } catch (e) {
      return {'success': false, 'error': 'Connection error: $e'};
    }
  }

  // ========== COMMUNITY / SERVICE REQUESTS ==========
  static Future<List<Map<String, dynamic>>> getMyCommunityReports() async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return [
        {
          'id': 'demo_report_1',
          'report_type': 'outage',
          'provider_code': 'ESCOM',
          'title': 'Power outage in Area 47',
          'area': 'Area 47, Lilongwe',
          'status': 'submitted',
          'created_at': DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
        },
      ];
    }
    try {
      final response = await http
          .get(
            Uri.parse('$baseUrl/community/reports/mine'),
            headers: await _authHeaders,
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return List<Map<String, dynamic>>.from(jsonDecode(response.body) as List);
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> createCommunityReport({
    required String reportType,
    required String providerCode,
    required String title,
    String description = '',
    String area = '',
    String district = '',
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 400));
      return {'success': true};
    }
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/community/reports'),
            headers: await _authHeaders,
            body: jsonEncode({
              'report_type': reportType,
              'provider_code': providerCode,
              'title': title,
              'description': description,
              'area': area,
              'district': district,
            }),
          )
          .timeout(const Duration(seconds: 30));
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200) {
        return {'success': true, ...data};
      }
      return {
        'success': false,
        'error': _responseErrorDetail(data) ?? 'Failed to submit request',
      };
    } catch (e) {
      return {'success': false, 'error': 'Connection error: $e'};
    }
  }

  // ========== SMART AUTOMATION ==========
  static Future<List<dynamic>> getAutoPayRules() async {
    // OFFLINE MODE: Return demo auto-pay rules
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return [
        {
          'id': 'rule_001',
          'meter_number': '04123456789',
          'provider_code': 'ESCOM',
          'rule_name': 'Home electricity',
          'trigger_type': 'low_balance',
          'balance_threshold': 50.0,
          'payment_amount': 5000.0,
          'is_active': true,
        },
      ];
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/automation/auto-pay-rules'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> createAutoPayRule({
    required String meterNumber,
    required String providerCode,
    required String ruleName,
    required double paymentAmount,
    required double balanceThreshold,
    String triggerType = 'low_balance',
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'success': true,
        'rule': {
          'id': 'rule_demo_${DateTime.now().millisecondsSinceEpoch}',
          'meter_number': meterNumber,
          'provider_code': providerCode,
          'rule_name': ruleName,
          'trigger_type': triggerType,
          'payment_amount': paymentAmount,
          'balance_threshold': balanceThreshold,
          'is_active': true,
        },
      };
    }
    try {
      final uri = Uri.parse('$baseUrl/automation/auto-pay-rules').replace(
        queryParameters: {
          'meter_number': meterNumber,
          'provider_code': providerCode,
          'rule_name': ruleName,
          'trigger_type': triggerType,
          'payment_amount': paymentAmount.toString(),
          'balance_threshold': balanceThreshold.toString(),
        },
      );
      final response = await http
          .post(uri, headers: await _authHeaders)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return {'success': false, 'error': 'Failed to create rule'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> deleteAutoPayRule(String ruleId) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      return {'success': true};
    }
    try {
      final response = await http
          .delete(
            Uri.parse('$baseUrl/automation/auto-pay-rules/$ruleId'),
            headers: await _authHeaders,
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return {'success': false};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> toggleAutoPayRule(String ruleId) async {
    // OFFLINE MODE: Simulate toggle
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {'success': true, 'enabled': true};
    }
    
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/automation/auto-pay-rules/$ruleId/toggle'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      return jsonDecode(response.body);
    } catch (e) {
      return {'success': false};
    }
  }

  static Future<Map<String, dynamic>> getInsightsDashboard() async {
    // OFFLINE MODE: Return demo insights
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return _demoInsights;
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/insights/dashboard'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {};
    } catch (e) {
      return {};
    }
  }

  // ========== PAYMENT GROUPS ==========
  static Future<List<dynamic>> getPaymentGroups() async {
    // OFFLINE MODE: Return demo groups
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return [
        {
          'id': 'grp_001',
          'name': 'Family Utilities',
          'group_type': 'household',
          'split_method': 'equal',
          'description': 'Shared home bills',
          'members': [{'name': 'You'}],
        },
      ];
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/groups'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> createPaymentGroup({
    required String name,
    String groupType = 'household',
    String splitMethod = 'equal',
    String? description,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'success': true,
        'group': {
          'id': 'grp_demo_${DateTime.now().millisecondsSinceEpoch}',
          'name': name,
          'group_type': groupType,
          'split_method': splitMethod,
          'description': description,
          'members': [],
        },
      };
    }
    try {
      final params = <String, String>{
        'name': name,
        'group_type': groupType,
        'split_method': splitMethod,
      };
      if (description != null && description.isNotEmpty) {
        params['description'] = description;
      }
      final uri = Uri.parse('$baseUrl/groups').replace(queryParameters: params);
      final response = await http
          .post(uri, headers: await _authHeaders)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return {'success': false, 'error': 'Failed to create group'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> addGroupMember({
    required String groupId,
    required String name,
    required String phone,
    double? sharePercentage,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'success': true,
        'member': {
          'name': name,
          'phone': phone,
          'share_percentage': sharePercentage,
          'is_admin': false,
        },
      };
    }
    try {
      final params = <String, String>{'name': name, 'phone': phone};
      if (sharePercentage != null) {
        params['share_percentage'] = sharePercentage.toString();
      }
      final uri = Uri.parse(
        '$baseUrl/groups/$groupId/members',
      ).replace(queryParameters: params);
      final response = await http
          .post(uri, headers: await _authHeaders)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      try {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': false,
          'error': data['detail']?.toString() ?? 'Failed to add member',
        };
      } catch (_) {
        return {'success': false, 'error': 'Failed to add member'};
      }
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> addGroupMeter({
    required String groupId,
    required String meterNumber,
    required String providerCode,
    required String name,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'success': true,
        'meter': {
          'meter_number': meterNumber,
          'provider_code': providerCode,
          'name': name,
        },
      };
    }
    try {
      final params = <String, String>{
        'meter_number': meterNumber,
        'provider_code': providerCode,
        'name': name,
      };
      final uri = Uri.parse(
        '$baseUrl/groups/$groupId/meters',
      ).replace(queryParameters: params);
      final response = await http
          .post(uri, headers: await _authHeaders)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      try {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': false,
          'error': data['detail']?.toString() ?? 'Failed to add meter',
        };
      } catch (_) {
        return {'success': false, 'error': 'Failed to add meter'};
      }
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> createGroupContribution({
    required String groupId,
    required String meterNumber,
    required String providerCode,
    required double totalAmount,
    String? dueDate,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'success': true,
        'contribution': {
          'meter_number': meterNumber,
          'provider_code': providerCode,
          'total_amount': totalAmount,
        },
      };
    }
    try {
      final params = <String, String>{
        'meter_number': meterNumber,
        'provider_code': providerCode,
        'total_amount': totalAmount.toString(),
      };
      if (dueDate != null && dueDate.isNotEmpty) {
        params['due_date'] = dueDate;
      }
      final uri = Uri.parse(
        '$baseUrl/groups/$groupId/contributions',
      ).replace(queryParameters: params);
      final response = await http
          .post(uri, headers: await _authHeaders)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      try {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {
          'success': false,
          'error': data['detail']?.toString() ?? 'Failed to create split bill',
        };
      } catch (_) {
        return {'success': false, 'error': 'Failed to create split bill'};
      }
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // ========== TRUSTED BENEFICIARIES ==========
  static Future<List<dynamic>> getTrustedBeneficiaries() async {
    // OFFLINE MODE: Return demo beneficiaries
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return [
        {'id': 'ben_001', 'meter_number': '04123456789', 'provider_code': 'ESCOM_PREPAID', 'nickname': 'Mom\'s House', 'is_verified': true},
      ];
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/beneficiaries'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> addTrustedBeneficiary(String meterNumber, String providerCode, String nickname) async {
    // OFFLINE MODE: Simulate adding beneficiary
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {'success': true, 'id': 'ben_demo_${DateTime.now().millisecondsSinceEpoch}'};
    }
    
    try {
      final uri = Uri.parse('$baseUrl/beneficiaries').replace(
        queryParameters: {
          'meter_number': meterNumber,
          'provider_code': providerCode,
          'nickname': nickname,
        },
      );
      final response = await http
          .post(uri, headers: await _authHeaders)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      try {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        return {'success': false, 'error': body['detail']?.toString()};
      } catch (_) {
        return {'success': false, 'error': 'Failed to add beneficiary'};
      }
    } catch (e) {
      return {'success': false};
    }
  }

  static Future<void> removeTrustedBeneficiary(String id) async {
    try {
      await http.delete(
        Uri.parse('$baseUrl/beneficiaries/$id'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
    } catch (e) {
      // ignore
    }
  }

  // ========== FRAUD PROTECTION ==========
  static Future<List<dynamic>> getFraudAlerts() async {
    // OFFLINE MODE: Return demo fraud alerts
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return []; // No alerts in demo mode
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/security/fraud-alerts'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> getSecuritySettings() async {
    // OFFLINE MODE: Return demo security settings
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'require_confirmation_above': 50000,
        'max_daily_transactions': 10,
        'max_daily_amount': 500000,
      };
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/security/settings'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {};
    } catch (e) {
      return {};
    }
  }

  static Future<Map<String, dynamic>> updateSecuritySettings({
    double? requireConfirmationAbove,
    int? maxDailyTransactions,
    double? maxDailyAmount,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      return {'success': true};
    }
    try {
      final params = <String, String>{};
      if (requireConfirmationAbove != null) {
        params['require_confirmation_above'] = requireConfirmationAbove.toString();
      }
      if (maxDailyTransactions != null) {
        params['max_daily_transactions'] = maxDailyTransactions.toString();
      }
      if (maxDailyAmount != null) {
        params['max_daily_amount'] = maxDailyAmount.toString();
      }
      final uri = Uri.parse('$baseUrl/security/settings').replace(
        queryParameters: params,
      );
      final response = await http
          .put(uri, headers: await _authHeaders)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return {'success': false, 'error': 'Failed to update settings'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // ========== NOTIFICATIONS ==========
  static Future<List<Map<String, dynamic>>> getNotifications() async {
    // OFFLINE MODE: Return demo notifications
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return [
        {
          'id': 'notif_001',
          'title': 'Payment Successful!',
          'message': 'Your ESCOM payment of MWK 5,000 was successful. Your token is ready!',
          'type': 'payment_success',
          'is_read': false,
          'data': {
            'transaction_id': 'demo_txn_001',
            'token': '1234567890123456789',
            'amount': 5000.0,
            'provider_code': 'ESCOM_PREPAID',
          },
          'created_at': DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
        },
      ];
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/notifications'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map<String, dynamic> && data['notifications'] is List) {
          return List<Map<String, dynamic>>.from(data['notifications']);
        }
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<void> markNotificationRead(String notificationId) async {
    if (offlineMode) return;
    
    try {
      await http.put(
        Uri.parse('$baseUrl/notifications/$notificationId/read'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
    } catch (e) {
      // ignore
    }
  }

  static Future<void> markAllNotificationsRead() async {
    if (offlineMode) return;

    try {
      await http.put(
        Uri.parse('$baseUrl/notifications/read-all'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
    } catch (e) {
      // ignore
    }
  }

  static Future<int> getUnreadNotificationCount() async {
    if (offlineMode) return 1;
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/notifications/unread-count'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return data['count'] ?? 0;
      }
      return 0;
    } catch (e) {
      return 0;
    }
  }

  // ========== RECEIPTS ==========
  static String getReceiptUrl(String transactionId) {
    return '$baseUrl/transactions/$transactionId/receipt';
  }

  // ========== INSIGHTS ==========
  static Future<Map<String, dynamic>> getInsights(String token) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'summary': {
          'this_month_total': 23500,
          'last_month_total': 21000,
          'change_percentage': 11.9,
          'transaction_count': 12,
          'average_transaction': 1958,
        },
        'by_provider': {
          'ESCOM': {'total': 12000, 'count': 5},
          'LLWB': {'total': 6500, 'count': 4},
          'DSTV': {'total': 5000, 'count': 3},
        },
        'tips': [
          {'type': 'success', 'title': 'Good job!', 'description': 'You spent less on water this month'},
          {'type': 'warning', 'title': 'Electricity usage up', 'description': 'Your electricity spending increased by 15%'},
        ],
      };
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/insights/dashboard'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {};
    } catch (e) {
      return {};
    }
  }

  // ========== ADMIN ==========
  static Future<Map<String, dynamic>> getAdminAnalytics() async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      final users = _demoUsers.length;
      final admins = _demoUsers.where((u) => u['is_admin'] == true).length;
      final txns = [..._demoAdminTransactions, ..._demoTransactions];
      final pending = txns.where((t) => t['status'] == 'pending').length;
      final success = txns.where((t) => t['status'] == 'success').length;
      final revenue = txns
          .where((t) => t['status'] == 'success')
          .fold<double>(0, (s, t) => s + (t['amount'] as num).toDouble());
      return {
        'users': {'total': users, 'admins': admins, 'new_last_30_days': 2},
        'transactions': {
          'total': txns.length,
          'successful': success,
          'pending': pending,
          'failed': 0,
        },
        'revenue': {'total': revenue, 'currency': 'MWK'},
        'recent_transactions': txns.take(5).toList(),
        'recent_users': _demoUsers.take(3).toList(),
      };
    }
    try {
      final headers = await _adminAuthHeaders;
      final response = await http
          .get(Uri.parse('$baseUrl/admin/analytics'), headers: headers)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {
        'error': _adminApiErrorMessage(response, 'Failed to load analytics'),
      };
    } catch (e) {
      return {'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> getAdminUsers({
    int skip = 0,
    int limit = 50,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      final users = _demoUsers.skip(skip).take(limit).toList();
      return {'users': users, 'total': _demoUsers.length};
    }
    try {
      final headers = await _adminAuthHeaders;
      final uri = Uri.parse('$baseUrl/admin/users').replace(
        queryParameters: {'skip': '$skip', 'limit': '$limit'},
      );
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {
        'users': [],
        'total': 0,
        'error': _adminApiErrorMessage(response, 'Failed to load users'),
      };
    } catch (e) {
      return {'users': [], 'total': 0, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> getAdminTransactions({
    int skip = 0,
    int limit = 50,
    String? status,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      var txns = [..._demoAdminTransactions, ..._demoTransactions];
      if (status != null && status.isNotEmpty) {
        txns = txns.where((t) => t['status'] == status).toList();
      }
      txns.sort((a, b) => (b['created_at'] as String).compareTo(a['created_at'] as String));
      return {
        'transactions': txns.skip(skip).take(limit).toList(),
        'total': txns.length,
      };
    }
    try {
      final headers = await _adminAuthHeaders;
      final params = <String, String>{'skip': '$skip', 'limit': '$limit'};
      if (status != null) params['status'] = status;
      final uri = Uri.parse('$baseUrl/admin/transactions').replace(
        queryParameters: params,
      );
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {
        'transactions': [],
        'total': 0,
        'error': _adminApiErrorMessage(response, 'Failed to load transactions'),
      };
    } catch (e) {
      return {'transactions': [], 'total': 0, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> toggleUserAdmin(String userId) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      final idx = _demoUsers.indexWhere((u) => u['id'] == userId);
      if (idx < 0) return {'success': false, 'error': 'User not found'};
      if (userId == _demoAdminUser['id']) {
        return {'success': false, 'error': 'Cannot change your own admin status'};
      }
      final newStatus = !(_demoUsers[idx]['is_admin'] as bool? ?? false);
      _demoUsers[idx] = {..._demoUsers[idx], 'is_admin': newStatus};
      return {'success': true, 'user_id': userId, 'is_admin': newStatus};
    }
    try {
      final headers = await _adminAuthHeaders;
      final response = await http
          .put(
            Uri.parse('$baseUrl/admin/users/$userId/toggle-admin'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 30));
      return jsonDecode(response.body);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> completeTransaction(
    String transactionId,
  ) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      final lists = [_demoAdminTransactions, _demoTransactions];
      for (final list in lists) {
        final idx = list.indexWhere((t) => t['id'] == transactionId);
        if (idx >= 0) {
          if (list[idx]['status'] != 'pending') {
            return {'success': false, 'error': 'Not pending'};
          }
          final token =
              '${1000 + idx}-${2000 + idx}-${3000 + idx}-${4000 + idx}';
          list[idx] = {
            ...list[idx],
            'status': 'success',
            'token': token,
            'completed_at': DateTime.now().toIso8601String(),
          };
          return {'success': true, 'transaction_id': transactionId, 'token': token};
        }
      }
      return {'success': false, 'error': 'Transaction not found'};
    }
    try {
      final headers = await _adminAuthHeaders;
      final response = await http
          .post(
            Uri.parse('$baseUrl/admin/transactions/$transactionId/complete'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 30));
      return jsonDecode(response.body);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> getStuckPayments({int limit = 100}) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      return {'transactions': [], 'count': 0, 'wallet': {'success': true}};
    }
    try {
      final headers = await _adminAuthHeaders;
      final uri = Uri.parse('$baseUrl/admin/stuck-payments').replace(
        queryParameters: {'limit': '$limit'},
      );
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {
        'error': _adminApiErrorMessage(response, 'Failed to load stuck payments'),
      };
    } catch (e) {
      return {'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> retryStuckFulfillment(
    String transactionId,
  ) async {
    try {
      final headers = await _adminAuthHeaders;
      final response = await http
          .post(
            Uri.parse(
              '$baseUrl/admin/stuck-payments/$transactionId/retry-fulfillment',
            ),
            headers: headers,
          )
          .timeout(const Duration(seconds: 180));
      return jsonDecode(response.body);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> syncStuckTokenFromPaychangu(
    String transactionId,
  ) async {
    try {
      final headers = await _adminAuthHeaders;
      final response = await http
          .post(
            Uri.parse(
              '$baseUrl/admin/stuck-payments/$transactionId/sync-token',
            ),
            headers: headers,
          )
          .timeout(const Duration(seconds: 60));
      return jsonDecode(response.body);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> closeStuckAsRefunded(
    String transactionId, {
    String? note,
  }) async {
    try {
      final headers = await _adminAuthHeaders;
      final response = await http
          .post(
            Uri.parse(
              '$baseUrl/admin/stuck-payments/$transactionId/close-refunded',
            ),
            headers: headers,
            body: jsonEncode(
              note != null ? <String, dynamic>{'note': note} : <String, dynamic>{},
            ),
          )
          .timeout(const Duration(seconds: 30));
      return jsonDecode(response.body);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> getSettlementReconciliation({
    String? settlementStatus,
    int limit = 100,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      return {
        'transactions': [],
        'reconciliation': {'not_settled_count': 0},
      };
    }
    try {
      final headers = await _adminAuthHeaders;
      final params = <String, String>{'limit': '$limit'};
      if (settlementStatus != null && settlementStatus.isNotEmpty) {
        params['settlement_status'] = settlementStatus;
      }
      final uri = Uri.parse('$baseUrl/admin/settlements/reconciliation')
          .replace(queryParameters: params);
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {
        'error':
            _adminApiErrorMessage(response, 'Failed to load settlements'),
      };
    } catch (e) {
      return {'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> syncSettlementCharges({
    int limit = 50,
  }) async {
    try {
      final headers = await _adminAuthHeaders;
      final response = await http
          .post(
            Uri.parse('$baseUrl/admin/settlements/sync-charges'),
            headers: headers,
            body: jsonEncode({'limit': limit}),
          )
          .timeout(const Duration(seconds: 120));
      return jsonDecode(response.body);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> markSettlements({
    required List<String> transactionIds,
    required String settlementStatus,
    String? note,
    String? settledAt,
  }) async {
    try {
      final headers = await _adminAuthHeaders;
      final body = <String, dynamic>{
        'transaction_ids': transactionIds,
        'settlement_status': settlementStatus,
      };
      if (note != null) body['note'] = note;
      if (settledAt != null) body['settled_at'] = settledAt;
      final response = await http
          .post(
            Uri.parse('$baseUrl/admin/settlements/mark-settled'),
            headers: headers,
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 60));
      return jsonDecode(response.body);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> deleteSavedAccount(String accountId) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      _demoSavedAccounts.removeWhere((a) => a['id'] == accountId);
      return {'success': true};
    }
    try {
      final response = await http.delete(
        Uri.parse('$baseUrl/accounts/$accountId'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {'success': false, 'error': 'Failed to delete account'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> createSavedAccount({
    required String providerCode,
    required String accountNumber,
    String? nickname,
    String? customerName,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      final id = 'acc_${DateTime.now().millisecondsSinceEpoch}';
      _demoSavedAccounts.add({
        'id': id,
        'user_id': 'user_001',
        'provider_code': providerCode,
        'account_number': accountNumber,
        'nickname': nickname,
        'customer_name': customerName,
      });
      return {'success': true, 'id': id};
    }
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/accounts'),
        headers: await _authHeaders,
        body: jsonEncode({
          'provider_code': providerCode,
          'account_number': accountNumber,
          if (nickname != null) 'nickname': nickname,
          if (customerName != null) 'customer_name': customerName,
        }),
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return {'success': true, ...jsonDecode(response.body)};
      }
      return {'success': false, 'error': 'Failed to save account'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> completeAllPendingTransactions() async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 400));
      final pending = _demoAdminTransactions
          .where((t) => t['status'] == 'pending')
          .map((t) => t['id'] as String)
          .toList();
      final completed = <Map<String, dynamic>>[];
      for (final id in pending) {
        final res = await completeTransaction(id);
        if (res['success'] == true) {
          completed.add({
            'transaction_id': id,
            'token': res['token'],
          });
        }
      }
      return {
        'success': true,
        'completed': completed,
        'completed_count': completed.length,
      };
    }
    try {
      final headers = await _adminAuthHeaders;
      final response = await http
          .post(
            Uri.parse('$baseUrl/admin/transactions/complete-all-pending'),
            headers: headers,
          )
          .timeout(const Duration(seconds: 60));
      return jsonDecode(response.body);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // ========== TRANSACTIONS WITH SEARCH/FILTER ==========
  static Future<List<Transaction>> getTransactionsFiltered({
    String? search,
    String? status,
    String? providerCode,
    String? startDate,
    String? endDate,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      var txns = _demoTransactions;
      
      if (search != null && search.isNotEmpty) {
        txns = txns.where((t) => 
          (t['reference'] ?? '').toString().toLowerCase().contains(search.toLowerCase()) ||
          (t['account_number'] ?? '').toString().toLowerCase().contains(search.toLowerCase())
        ).toList();
      }
      
      if (status != null && status.isNotEmpty) {
        txns = txns.where((t) => t['status'] == status).toList();
      }
      
      if (providerCode != null && providerCode.isNotEmpty) {
        txns = txns.where((t) => t['provider_code'] == providerCode).toList();
      }
      
      return txns.map((t) => Transaction.fromJson(t)).toList();
    }
    
    try {
      final params = <String, String>{};
      if (search != null) params['search'] = search;
      if (status != null) params['status'] = status;
      if (providerCode != null) params['provider_code'] = providerCode;
      if (startDate != null) params['start_date'] = startDate;
      if (endDate != null) params['end_date'] = endDate;
      
      final uri = Uri.parse('$baseUrl/transactions').replace(queryParameters: params);
      final response = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 30));
      
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((t) => Transaction.fromJson(t)).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }
}
