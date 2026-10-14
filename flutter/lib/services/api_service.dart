import 'dart:convert';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:http_parser/http_parser.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../config/api_config.dart';
import '../constants/demo_credentials.dart';
import '../models/models.dart';
import '../utils/app_error.dart';
import 'app_unlock_service.dart';

class ApiService {
  // Set offlineMode=true only for UI demos without a backend.
  static const bool offlineMode = false;

  /// Invoked once when an authenticated request comes back 401 with an
  /// invalid/expired token — lets the app clear its session and redirect to
  /// login instead of every screen independently surfacing its own
  /// "session expired" error. Registered by the app root (see main.dart).
  static void Function()? onUnauthorized;
  static bool _sessionExpiredHandled = false;

  static void _notifyUnauthorizedIfNeeded(AppError error) {
    if (error.kind != AppErrorKind.unauthorized || _token == null) return;
    if (_sessionExpiredHandled) return;
    _sessionExpiredHandled = true;
    clearAuth();
    onUnauthorized?.call();
  }

  static String get _localPcIp => const String.fromEnvironment(
        'LOCAL_PC_IP',
        defaultValue: ApiConfig.localPcIp,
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

  /// Classifies a non-200 response and throws an [ApiException] — used by
  /// read methods whose callers need to tell "failed to load" apart from
  /// "loaded, and there's nothing here".
  static Never _throwForResponse(http.Response response, {String? fallback}) {
    dynamic decoded;
    try {
      decoded = jsonDecode(response.body);
    } catch (_) {
      decoded = null;
    }
    final detail = _responseErrorDetail(decoded) ?? fallback;
    final error = AppError.fromStatusCode(response.statusCode, detail: detail);
    _notifyUnauthorizedIfNeeded(error);
    throw ApiException(error);
  }

  /// Classifies a thrown exception (network/timeout/decode failure) and
  /// (re)throws it as an [ApiException].
  static Never _throwForException(Object e) {
    if (e is ApiException) throw e;
    throw ApiException(AppError.fromException(e));
  }
  
  // Timeout durations (in seconds) — fallbacks only; the backend is the source
  // of truth via expires_in_seconds / payment_timeout_seconds in responses.
  static const int otpTimeoutSeconds = 600;     // global OTP timer (10 minutes)
  static const int paymentTimeoutSeconds = 600; // 10 minutes: platform → PayChangu checkout

  static Future<Map<String, dynamic>> getPlatformLimits() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/limits'), headers: _headers)
          .timeout(const Duration(seconds: 10));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is Map<String, dynamic>) return data;
      }
    } catch (_) {}
    return const {};
  }
  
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

  /// Backend category buckets use `{total, count, fees, providers}` — flatten for UI.
  static Map<String, dynamic> _normalizeInsightsPayload(Map<String, dynamic> raw) {
    final normalized = Map<String, dynamic>.from(raw);
    final summary = Map<String, dynamic>.from(raw['summary'] as Map? ?? {});

    if (!summary.containsKey('this_month_total') &&
        summary.containsKey('current_month_total')) {
      summary['this_month_total'] = summary['current_month_total'];
    }
    normalized['summary'] = summary;
    normalized['total_spent_this_month'] =
        summary['current_month_total'] ?? summary['this_month_total'];

    final byCategory = raw['by_category'] as Map<String, dynamic>? ?? {};
    final flatCategory = <String, dynamic>{};
    final byProvider =
        Map<String, dynamic>.from(raw['by_provider'] as Map? ?? {});

    for (final entry in byCategory.entries) {
      final value = entry.value;
      if (value is Map) {
        flatCategory[entry.key] = value['total'] ?? 0;
        final providers = value['providers'] as List? ?? [];
        for (final provider in providers) {
          if (provider is Map && provider['provider'] != null) {
            byProvider[provider['provider'].toString()] = {
              'total': provider['total'] ?? 0,
              'count': provider['count'] ?? 0,
            };
          }
        }
      } else {
        flatCategory[entry.key] = value;
      }
    }

    if (flatCategory.isNotEmpty) {
      normalized['by_category'] = flatCategory;
    }
    if (byProvider.isNotEmpty) {
      normalized['by_provider'] = byProvider;
    }

    final rawTips = raw['tips'];
    if (rawTips is List) {
      normalized['tips'] = rawTips.map((tip) {
        if (tip is! Map) return tip;
        if (tip.containsKey('title')) return tip;
        return {
          'type': 'info',
          'title': (tip['category'] ?? 'Tip').toString().toUpperCase(),
          'description': tip['tip'] ?? tip['description'] ?? '',
        };
      }).toList();
    }

    final prediction = raw['prediction_next_month'] ?? raw['next_month_prediction'];
    if (prediction is num) {
      normalized['prediction_next_month'] = prediction;
    }

    return normalized;
  }

  static String? _adminApiErrorMessage(http.Response response, String fallback) {
    String? detail;
    try {
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final d = body['detail']?.toString() ?? '';
      if (d.isNotEmpty) detail = d;
    } catch (_) {}
    if (response.statusCode == 403 &&
        detail != null &&
        detail.toLowerCase().contains('admin area locked')) {
      return 'Admin area locked. Enter the master passphrase to continue.';
    }
    return AppError.fromStatusCode(response.statusCode, detail: detail ?? fallback).message;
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
    _sessionExpiredHandled = false;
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

  static Future<void> clearBiometricCredentials() async {
    await _storage.delete(key: 'bio_identifier');
    await _storage.delete(key: 'bio_pin');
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
      'provider_code': 'ESCOM_PREPAID',
      'nickname': 'Home Meter',
      'current_balance': 125.5,
      'average_daily_usage': 12.3,
      'last_reading': DateTime.now().subtract(const Duration(hours: 1)).toIso8601String(),
      'status': 'normal',
    },
    {
      'meter_number': '12345678',
      'provider_code': 'WATERBOARD_PREPAID',
      'nickname': 'Office Water',
      'current_balance': 45.2,
      'average_daily_usage': 5.1,
      'last_reading': DateTime.now().subtract(const Duration(hours: 3)).toIso8601String(),
      'status': 'low_balance',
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
        'error': 'Invalid credentials.',
      };
    }
    
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'identifier': identifier, 'pin': pin}),
      ).timeout(const Duration(seconds: 30));
      
      final data = jsonDecode(response.body);
      
      if (response.statusCode == 200 && data['access_token'] != null) {
        final user = User.fromJson(data['user']);
        await _saveAuth(data['access_token'], user);
        return {'success': true, 'user': user};
      }
      
      return {
        'success': false,
        'error': _responseErrorDetail(data) ?? 'Login failed',
      };
    } catch (e) {
      return {
        'success': false,
        'error':
            'Cannot reach $baseUrl — is the backend running on your Mac?\n'
            'Start: cd backend && source .venv/bin/activate && '
            'uvicorn server:app --reload --host 0.0.0.0 --port 8001\n'
            'Physical iPhone: run ./scripts/sync-local-ip.sh then restart the app.\n'
            '($e)',
      };
    }
  }

  static Future<Map<String, dynamic>> updateProfile({
    String? fullName,
    String? email,
    String? phone,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      if (_currentUser != null) {
        final updated = User(
          id: _currentUser!.id,
          fullName: fullName ?? _currentUser!.fullName,
          phone: phone ?? _currentUser!.phone,
          email: email ?? _currentUser!.email,
          isAdmin: _currentUser!.isAdmin,
          isVerified: _currentUser!.isVerified,
        );
        if (_token != null) {
          await _saveAuth(_token!, updated);
        }
        return {'success': true, 'user': updated};
      }
      return {'success': false, 'error': 'Not logged in'};
    }

    try {
      final params = <String, String>{};
      if (fullName != null && fullName.trim().isNotEmpty) {
        params['full_name'] = fullName.trim();
      }
      if (email != null && email.trim().isNotEmpty) {
        params['email'] = email.trim().toLowerCase();
      }
      if (phone != null && phone.trim().isNotEmpty) {
        params['phone'] = phone.trim();
      }

      final uri = Uri.parse('$baseUrl/auth/profile').replace(queryParameters: params);
      final response = await http
          .put(uri, headers: await _authHeaders)
          .timeout(const Duration(seconds: 30));

      final data = jsonDecode(response.body);

      if (response.statusCode == 200) {
        final user = User.fromJson(data);
        if (_token != null) {
          await _saveAuth(_token!, user);
        }
        return {'success': true, 'user': user};
      }

      return {
        'success': false,
        'error': _responseErrorDetail(data) ?? 'Failed to update profile',
      };
    } catch (e) {
      return {'success': false, 'error': 'Connection error: ${e.toString()}'};
    }
  }

  /// Permanently delete the authenticated account (App Store / Play requirement).
  static Future<Map<String, dynamic>> deleteAccount(String pin) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      await clearAuth();
      await clearBiometricCredentials();
      return {'success': true};
    }

    try {
      final response = await http
          .delete(
            Uri.parse('$baseUrl/auth/account'),
            headers: await _authHeaders,
            body: jsonEncode({'pin': pin}),
          )
          .timeout(const Duration(seconds: 30));

      final data = jsonDecode(response.body);

      if (response.statusCode == 200 && data['success'] == true) {
        await clearAuth();
        await clearBiometricCredentials();
        return {'success': true, 'message': data['message'] ?? 'Account deleted'};
      }

      return {
        'success': false,
        'error': _responseErrorDetail(data) ?? 'Failed to delete account',
      };
    } catch (e) {
      return {'success': false, 'error': 'Connection error: ${e.toString()}'};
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
          'expiresInSeconds': data['expires_in_seconds'] ?? otpTimeoutSeconds,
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

  static Future<Map<String, dynamic>> oauthGoogle(String idToken) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/oauth/google'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'id_token': idToken}),
      ).timeout(const Duration(seconds: 30));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data['access_token'] != null) {
        final user = User.fromJson(data['user']);
        await _saveAuth(data['access_token'], user);
        return {
          'success': true,
          'user': user,
          'needs_pin_setup': data['needs_pin_setup'] == true || user.needsPinSetup,
        };
      }
      return {'success': false, 'error': _responseErrorDetail(data) ?? 'Google sign-in failed'};
    } catch (e) {
      return {'success': false, 'error': 'Connection error: ${e.toString()}'};
    }
  }

  static Future<Map<String, bool>> getOAuthStatus() async {
    try {
      final response = await http
          .get(Uri.parse('$baseUrl/auth/oauth/status'))
          .timeout(const Duration(seconds: 15));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        return {'google': data['google'] == true};
      }
    } catch (_) {}
    return {'google': false};
  }

  static Future<void> launchOAuthUrl(String url) async {
    final uri = Uri.parse(url);
    if (!await canLaunchUrl(uri)) {
      throw Exception('Cannot open OAuth URL');
    }
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  static Future<Map<String, dynamic>> setPin(String pin) async {
    if (offlineMode) {
      return {'success': true};
    }
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/set-pin'),
        headers: await _authHeaders,
        body: jsonEncode({'pin': pin}),
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        if (_currentUser != null && _token != null) {
          final updated = User(
            id: _currentUser!.id,
            phone: _currentUser!.phone,
            email: _currentUser!.email,
            fullName: _currentUser!.fullName,
            isAdmin: _currentUser!.isAdmin,
            isVerified: _currentUser!.isVerified,
            needsPinSetup: false,
            authProvider: _currentUser!.authProvider,
          );
          await _saveAuth(_token!, updated);
        }
        return {'success': true};
      }
      final data = jsonDecode(response.body);
      return {'success': false, 'error': _responseErrorDetail(data) ?? 'Could not set PIN'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }
  
  // ========== PROVIDERS ==========
  static Future<List<Provider>> getProviders() async {
    // OFFLINE MODE: Return demo providers
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return [
        Provider(code: 'ESCOM', name: 'ESCOM Prepaid', type: 'electricity', icon: 'bolt'),
        Provider(code: 'LWB', name: 'Lilongwe Water Board', type: 'water', icon: 'water_drop'),
        Provider(code: 'BWB', name: 'Blantyre Water Board', type: 'water', icon: 'water_drop'),
        Provider(code: 'NRWB', name: 'Northern Region Water Board', type: 'water', icon: 'water_drop'),
        Provider(code: 'DSTV', name: 'DStv', type: 'tv', icon: 'tv'),
        Provider(code: 'GOTV', name: 'GOtv', type: 'tv', icon: 'tv'),
        Provider(code: 'STARTIMES', name: 'StarTimes', type: 'tv', icon: 'tv'),
        Provider(
          code: 'MRA',
          name: 'Malawi Revenue Authority',
          type: 'tax',
          icon: 'account_balance',
          accountLabel: 'Duty Payment Reference (PRN)',
        ),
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
      _throwForResponse(response, fallback: 'Failed to load providers');
    } catch (e) {
      _throwForException(e);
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
      _throwForResponse(response, fallback: 'Failed to load packages');
    } catch (e) {
      _throwForException(e);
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
      _throwForResponse(response, fallback: 'Failed to load transactions');
    } catch (e) {
      _throwForException(e);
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
      final headers = await _authHeaders;
      final statsResponse = await http
          .get(Uri.parse('$baseUrl/dashboard/stats'), headers: headers)
          .timeout(const Duration(seconds: 30));

      if (statsResponse.statusCode != 200) {
        _throwForResponse(statsResponse, fallback: 'Failed to load stats');
      }

      final stats = Map<String, dynamic>.from(
        jsonDecode(statsResponse.body) as Map<String, dynamic>,
      );

      try {
        final insightsResponse = await http
            .get(Uri.parse('$baseUrl/insights/dashboard'), headers: headers)
            .timeout(const Duration(seconds: 30));
        if (insightsResponse.statusCode == 200) {
          final insights = _normalizeInsightsPayload(
            jsonDecode(insightsResponse.body) as Map<String, dynamic>,
          );
          final summary = insights['summary'] as Map<String, dynamic>? ?? {};
          stats['this_month'] = summary['current_month_total'] ??
              summary['this_month_total'] ??
              0;
          stats['last_month'] = summary['last_month_total'] ?? 0;
        }
      } catch (_) {
        // Home still works if insights is unavailable.
      }

      stats['total_amount'] = stats['total_spent'] ?? stats['total_amount'] ?? 0;
      return stats;
    } catch (e) {
      _throwForException(e);
    }
  }

  // ========== SMARTPAY WALLET ==========
  static Future<Map<String, dynamic>> getWallet() async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'balance': 48250.0,
        'currency': 'MWK',
        'fee_percent': 4.0,
        'auto_topup_enabled': false,
      };
    }

    try {
      final response = await http
          .get(Uri.parse('$baseUrl/wallet'), headers: await _authHeaders)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      _throwForResponse(response, fallback: 'Failed to load wallet');
    } catch (e) {
      _throwForException(e);
    }
  }

  static Future<Map<String, dynamic>> getWalletBalance() async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      return {'balance': 48250.0, 'currency': 'MWK', 'fee_percent': 4.0};
    }

    try {
      final response = await http
          .get(Uri.parse('$baseUrl/wallet/balance'), headers: await _authHeaders)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      _throwForResponse(response, fallback: 'Failed to load wallet balance');
    } catch (e) {
      _throwForException(e);
    }
  }

  static Future<Map<String, dynamic>> updateAutoTopUp({
    required bool enabled,
    required double threshold,
    required double amount,
    String paymentMethod = 'paychangu',
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {'success': true, 'message': 'Auto top-up settings updated'};
    }

    try {
      final response = await http
          .put(
            Uri.parse('$baseUrl/wallet/auto-topup'),
            headers: await _authHeaders,
            body: jsonEncode({
              'enabled': enabled,
              'threshold': threshold,
              'amount': amount,
              'payment_method': paymentMethod,
            }),
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      _throwForResponse(response, fallback: 'Failed to update auto top-up settings');
    } catch (e) {
      _throwForException(e);
    }
  }

  static Future<Map<String, dynamic>> addWalletFunds(double amount) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 400));
      final fee = amount * 0.04;
      return {
        'success': true,
        'transaction_id': 'demo_topup_${DateTime.now().millisecondsSinceEpoch}',
        'reference': 'WAL${DateTime.now().millisecondsSinceEpoch}',
        'amount': amount,
        'fee': fee,
        'fee_percent': 4.0,
        'total': amount + fee,
        'message': 'Demo top-up initiated',
      };
    }

    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/wallet/add-funds'),
            headers: await _authHeaders,
            body: jsonEncode({'amount': amount, 'payment_method': 'paychangu'}),
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return {
        'success': false,
        'error': _responseErrorDetail(jsonDecode(response.body)) ?? 'Top-up failed',
      };
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> initiateWalletTopUp(String transactionId) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 500));
      return {
        'success': true,
        'checkout_url': null,
        'reference': 'WAL${DateTime.now().millisecondsSinceEpoch}',
        'transaction_id': transactionId,
        'message': 'Demo top-up — completing automatically',
      };
    }

    try {
      final uri = Uri.parse('$baseUrl/wallet/add-funds/$transactionId/initiate').replace(
        queryParameters: {'client': 'app'},
      );
      final response = await http
          .post(uri, headers: await _authHeaders)
          .timeout(const Duration(seconds: 30));
      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        final map = Map<String, dynamic>.from(data as Map);
        map['checkout_url'] ??= map['payment_url'];
        return map;
      }
      return {
        'success': false,
        'error': _responseErrorDetail(data) ?? 'Could not start PayChangu checkout',
      };
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> syncWalletTopUp(
    String transactionId, {
    bool sync = true,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 400));
      return {
        'success': true,
        'status': 'completed',
        'new_balance': 48250.0,
        'amount': 10000.0,
        'message': 'Wallet topped up (demo)',
      };
    }

    try {
      final uri = Uri.parse('$baseUrl/wallet/add-funds/$transactionId/status').replace(
        queryParameters: {'sync': sync.toString()},
      );
      final response = await http
          .get(uri, headers: await _authHeaders)
          .timeout(const Duration(seconds: 45));
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      }
      final data = jsonDecode(response.body);
      return {'success': false, 'error': _responseErrorDetail(data) ?? 'Status check failed'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> syncWalletTopUpByReference(String reference) async {
    if (offlineMode) {
      return {
        'success': true,
        'status': 'completed',
        'new_balance': 48250.0,
        'reference': reference,
      };
    }

    try {
      final uri = Uri.parse(
        '$baseUrl/wallet/add-funds/status/ref/${Uri.encodeComponent(reference)}',
      ).replace(queryParameters: {'sync': 'true'});
      final response = await http
          .get(uri, headers: await _authHeaders)
          .timeout(const Duration(seconds: 45));
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      }
      final data = jsonDecode(response.body);
      return {'success': false, 'error': _responseErrorDetail(data) ?? 'Top-up sync failed'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<List<dynamic>> getWalletTransactions({int limit = 20}) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return [
        {
          'type': 'credit',
          'amount': 50000.0,
          'description': 'Wallet top-up via Airtel Money',
          'reference': 'TOP-556621',
          'created_at': DateTime.now().subtract(const Duration(days: 2)).toIso8601String(),
        },
        {
          'type': 'debit',
          'amount': 12000.0,
          'description': 'Payment for ESCOM - 04123456789',
          'reference': 'ESP-8842190',
          'created_at': DateTime.now().subtract(const Duration(hours: 2)).toIso8601String(),
        },
      ];
    }

    try {
      final response = await http
          .get(
            Uri.parse('$baseUrl/wallet/transactions').replace(
              queryParameters: {'limit': limit.toString()},
            ),
            headers: await _authHeaders,
          )
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is List) return data;
        if (data is Map && data['transactions'] is List) {
          return data['transactions'] as List;
        }
        return [];
      }
      _throwForResponse(response, fallback: 'Failed to load wallet transactions');
    } catch (e) {
      _throwForException(e);
    }
  }

  static Future<Map<String, dynamic>> payFromWallet({
    required String providerCode,
    required String accountNumber,
    required double amount,
    required String paymentPin,
    String? pinVerificationToken,
    String? customerName,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 500));
      return {
        'success': true,
        'token': 'DEMO-${DateTime.now().millisecondsSinceEpoch}',
        'amount': amount,
      };
    }

    try {
      final body = <String, dynamic>{
        'provider_code': providerCode,
        'account_number': accountNumber,
        'amount': amount,
        'payment_pin': paymentPin,
      };
      if (pinVerificationToken != null) {
        body['pin_verification_token'] = pinVerificationToken;
      }
      if (customerName != null && customerName.trim().isNotEmpty) {
        body['customer_name'] = customerName.trim();
      }

      final response = await http
          .post(
            Uri.parse('$baseUrl/wallet/pay'),
            headers: await _authHeaders,
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 120));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(data as Map);
      }
      return {
        'success': false,
        'error': _responseErrorDetail(data) ?? 'Wallet payment failed',
        'detail': _responseErrorDetail(data),
      };
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> transferWalletFunds({
    required String recipientPhone,
    required double amount,
    String? note,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 400));
      return {'success': true, 'recipient': recipientPhone};
    }

    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/wallet/transfer'),
            headers: await _authHeaders,
            body: jsonEncode({
              'recipient_phone': recipientPhone,
              'amount': amount,
              if (note != null && note.isNotEmpty) 'note': note,
            }),
          )
          .timeout(const Duration(seconds: 30));

      final data = jsonDecode(response.body);
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(data as Map);
      }
      return {
        'success': false,
        'error': _responseErrorDetail(data) ?? 'Transfer failed',
      };
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Monthly spending budget stored locally until backend endpoint exists.
  static Future<double> getMonthlyBudget() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble('monthly_budget') ?? 60000.0;
  }

  static Future<void> setMonthlyBudget(double amount) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('monthly_budget', amount);
  }

  // ========== METER VALIDATION (PayChangu) ==========
  static String? _billerIdForProvider(String providerCode) {
    const map = {
      'ESCOM': 'escom',
      'ESCOM_PREPAID': 'escom',
      'ESCOM_POSTPAID': 'escom',
      'LWB': 'llwb',
      'LLWB': 'llwb',
      'LWB_PREPAID': 'llwb',
      'LWB_POSTPAID': 'llwb',
      'WATERBOARD_PREPAID': 'llwb',
      'WATERBOARD_POSTPAID': 'llwb',
      'BWB': 'bwb',
      'BWB_PREPAID': 'bwb',
      'BWB_POSTPAID': 'bwb',
      'NRWB': 'nrwb',
      'NRWB_PREPAID': 'nrwb',
      'NRWB_POSTPAID': 'nrwb',
      'MRA': 'mra',
      'MASM': 'masm',
    };
    final normalized = providerCode.toUpperCase();
    if (map.containsKey(normalized)) {
      return map[normalized];
    }
    if (normalized.startsWith('WATER')) {
      return 'llwb';
    }
    return providerCode.toLowerCase();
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
        'meter_type': 'Prepaid',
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
            headers: await _authHeaders,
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
    for (final key in ['details', 'account_name', 'account_holder', 'name']) {
      final v = validation[key];
      if (v != null && v.toString().trim().isNotEmpty) {
        return v.toString().trim();
      }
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
        };
      }
      
      return {'success': false, 'error': data['detail'] ?? 'Failed to create transaction'};
    } catch (e) {
      return {'success': false, 'error': 'Connection error: ${e.toString()}'};
    }
  }
  
  static Future<Map<String, dynamic>> initiatePayment(String transactionId) async {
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

  /// Supported Airtel Money / TNM Mpamba operators for in-app direct charge.
  static Future<Map<String, dynamic>> getMobileMoneyOperators() async {
    if (offlineMode) {
      return {
        'success': true,
        'operators': [
          {'ref_id': 'airtel-demo', 'name': 'Airtel Money', 'short_code': 'airtel'},
          {'ref_id': 'tnm-demo', 'name': 'TNM Mpamba', 'short_code': 'tnm'},
        ],
      };
    }

    try {
      final response = await http
          .get(
            Uri.parse('$baseUrl/payments/mobile-money/operators'),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      }
      final data = jsonDecode(response.body);
      return {
        'success': false,
        'operators': <dynamic>[],
        'error': _responseErrorDetail(data) ?? 'Could not load operators',
      };
    } catch (e) {
      return {
        'success': false,
        'operators': <dynamic>[],
        'error': 'Connection error: ${e.toString()}',
      };
    }
  }

  /// In-app mobile money charge — customer approves on their phone, no redirect.
  static Future<Map<String, dynamic>> initiateDirectCharge({
    required String transactionId,
    required String mobile,
    String? operatorRefId,
    String? operator,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 800));
      return {
        'success': true,
        'chargeStatus': 'pending',
        'operator': 'Airtel Money',
        'message': 'Approve on your phone (demo)',
      };
    }

    try {
      final body = <String, dynamic>{
        'transaction_id': transactionId,
        'mobile': mobile,
      };
      if (operatorRefId != null && operatorRefId.isNotEmpty) {
        body['operator_ref_id'] = operatorRefId;
      }
      if (operator != null && operator.isNotEmpty) {
        body['operator'] = operator;
      }

      final response = await http
          .post(
            Uri.parse('$baseUrl/payments/direct-charge'),
            headers: _headers,
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 30));

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200 && data['success'] == true) {
        return {
          'success': true,
          'chargeStatus': data['charge_status']?.toString() ?? 'pending',
          'operator': data['operator']?.toString(),
          'message': data['message']?.toString(),
          'reference': data['reference']?.toString(),
        };
      }
      return {
        'success': false,
        'error': _responseErrorDetail(data) ?? 'Mobile money charge failed',
      };
    } catch (e) {
      return {'success': false, 'error': 'Connection error: ${e.toString()}'};
    }
  }

  /// Normalize stored phone (+265…) to local mobile money format (0XXXXXXXXX).
  static String normalizeMomoPhone(String? phone) {
    if (phone == null || phone.trim().isEmpty) return '';
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.startsWith('265') && digits.length == 12) {
      return '0${digits.substring(3)}';
    }
    if (digits.length == 10 && digits.startsWith('0')) return digits;
    return phone.trim();
  }

  static bool isValidMomoPhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    if (digits.length == 10 && digits.startsWith('0')) return true;
    if (digits.length == 12 && digits.startsWith('265')) return true;
    return false;
  }

  /// Generate unique bank account for instant transfer (MWK). Recommended for MRA.
  static Future<Map<String, dynamic>> initiateBankTransferCharge({
    required String transactionId,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 800));
      return {
        'success': true,
        'chargeStatus': 'pending',
        'bankAccount': {
          'bank_name': 'Centenary Bank',
          'account_number': '2652455380',
          'account_name': 'PayChangu',
          'amount': 5000,
        },
        'message': 'Transfer the exact amount (demo)',
      };
    }

    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/payments/bank-transfer-charge'),
            headers: _headers,
            body: jsonEncode({'transaction_id': transactionId}),
          )
          .timeout(const Duration(seconds: 30));

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      if (response.statusCode == 200 && data['success'] == true) {
        return {
          'success': true,
          'chargeStatus': data['charge_status']?.toString() ?? 'pending',
          'bankAccount': data['bank_account'],
          'message': data['message']?.toString(),
          'reference': data['reference']?.toString(),
        };
      }
      return {
        'success': false,
        'error': _responseErrorDetail(data) ?? 'Bank transfer setup failed',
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
              '$baseUrl/transactions/status/$transactionId?sync=true',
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
              '$baseUrl/transactions/status/ref/${Uri.encodeComponent(txRef)}?sync=true',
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

  static Future<Map<String, dynamic>> requestPaymentRefund(
    String transactionId,
  ) async {
    try {
      final response = await http
          .post(
            Uri.parse('$baseUrl/payments/refund/$transactionId'),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 45));
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      }
      final data = jsonDecode(response.body);
      return {'error': data['detail'] ?? 'Refund failed'};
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
      _throwForResponse(response, fallback: 'Failed to load saved accounts');
    } catch (e) {
      _throwForException(e);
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
      _throwForResponse(response, fallback: 'Failed to load subscriptions');
    } catch (e) {
      _throwForException(e);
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
      _throwForResponse(response, fallback: 'Failed to load monitoring dashboard');
    } catch (e) {
      _throwForException(e);
    }
  }

  static Future<Map<String, dynamic>> getLiveMeters() async {
    // OFFLINE MODE: Return demo meters shaped like the live projection
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      final now = DateTime.now().toUtc().toIso8601String();
      final meters = _demoMeters.map((m) {
        final balance = (m['current_balance'] as num?)?.toDouble() ?? 0;
        final daily = (m['average_daily_usage'] as num?)?.toDouble() ?? 0;
        return {
          ...m,
          'balance_units': balance,
          'projected_balance_units': balance,
          'daily_average': daily,
          'usage_per_hour': daily / 24,
          'projected_days_remaining': daily > 0 ? balance / daily : null,
          'projection_at': now,
          'projection_active': daily > 0,
          'is_estimate': daily > 0,
          'meter_mode': 'prepaid',
        };
      }).toList();
      return {
        'meters': meters,
        'summary': {
          'total_meters': meters.length,
          'total_balance_units': meters.fold<double>(
            0, (sum, m) => sum + ((m['projected_balance_units'] as num?)?.toDouble() ?? 0)),
          'low_balance_count': 1,
        },
        'generated_at': now,
      };
    }

    try {
      final response = await http.get(
        Uri.parse('$baseUrl/monitoring/meters/live'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      _throwForResponse(response, fallback: 'Failed to load live meters');
    } catch (e) {
      _throwForException(e);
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
      _throwForResponse(response, fallback: 'Failed to load meter history');
    } catch (e) {
      _throwForException(e);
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

  static Future<Map<String, dynamic>> createMeterAlert(String meterNumber, String alertType, double threshold) async {
    // OFFLINE MODE: Simulate alert creation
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
      _throwForResponse(response, fallback: 'Failed to load organizations');
    } catch (e) {
      _throwForException(e);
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
      _throwForResponse(response, fallback: 'Failed to load organization');
    } catch (e) {
      _throwForException(e);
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
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/organizations/$orgId/cheque-request'),
        headers: await _authHeaders,
        body: jsonEncode(data),
      ).timeout(const Duration(seconds: 30));
      
      return jsonDecode(response.body);
    } catch (e) {
      return {'success': false, 'error': e.toString()};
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
      _throwForResponse(response, fallback: 'Failed to load auto-pay rules');
    } catch (e) {
      _throwForException(e);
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
      final headers = await _authHeaders;
      final responses = await Future.wait([
        http
            .get(Uri.parse('$baseUrl/insights/dashboard'), headers: headers)
            .timeout(const Duration(seconds: 30)),
        http
            .get(Uri.parse('$baseUrl/insights/tips'), headers: headers)
            .timeout(const Duration(seconds: 30)),
        http
            .get(Uri.parse('$baseUrl/insights/predictions'), headers: headers)
            .timeout(const Duration(seconds: 30)),
      ]);

      final dashboardResponse = responses[0];
      if (dashboardResponse.statusCode != 200) {
        _throwForResponse(dashboardResponse, fallback: 'Failed to load insights');
      }

      final payload = Map<String, dynamic>.from(
        jsonDecode(dashboardResponse.body) as Map<String, dynamic>,
      );

      if (responses[1].statusCode == 200) {
        final tips = jsonDecode(responses[1].body);
        if (tips is List) payload['tips'] = tips;
      }
      if (responses[2].statusCode == 200) {
        final predictions = jsonDecode(responses[2].body);
        if (predictions is Map) {
          payload['prediction_next_month'] = predictions['next_month_prediction'];
        }
      }

      return _normalizeInsightsPayload(payload);
    } catch (e) {
      _throwForException(e);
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
      _throwForResponse(response, fallback: 'Failed to load payment groups');
    } catch (e) {
      _throwForException(e);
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
      final uri = Uri.parse('$baseUrl/groups/$groupId/meters').replace(
        queryParameters: {
          'meter_number': meterNumber,
          'provider_code': providerCode,
          'name': name,
        },
      );
      final response = await http
          .post(uri, headers: await _authHeaders)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return {'success': false, 'error': 'Failed to add meter'};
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
      return {'success': true};
    }
    try {
      final params = <String, String>{
        'meter_number': meterNumber,
        'provider_code': providerCode,
        'total_amount': totalAmount.toString(),
      };
      if (dueDate != null && dueDate.isNotEmpty) params['due_date'] = dueDate;
      final uri = Uri.parse('$baseUrl/groups/$groupId/contributions')
          .replace(queryParameters: params);
      final response = await http
          .post(uri, headers: await _authHeaders)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return {'success': false, 'error': 'Failed to create split'};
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
      _throwForResponse(response, fallback: 'Failed to load trusted beneficiaries');
    } catch (e) {
      _throwForException(e);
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
      _throwForResponse(response, fallback: 'Failed to load fraud alerts');
    } catch (e) {
      _throwForException(e);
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
      _throwForResponse(response, fallback: 'Failed to load security settings');
    } catch (e) {
      _throwForException(e);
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
          'read': false,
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
        if (data is List) {
          return List<Map<String, dynamic>>.from(data);
        }
        return List<Map<String, dynamic>>.from(data['notifications'] ?? []);
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<List<Map<String, dynamic>>> getUnreadNotifications() async {
    if (offlineMode) {
      final all = await getNotifications();
      return all.where((n) => n['is_read'] != true && n['read'] != true).toList();
    }

    try {
      final response = await http.get(
        Uri.parse('$baseUrl/notifications?unread_only=true&limit=20'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        return List<Map<String, dynamic>>.from(data['notifications'] ?? []);
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  static MediaType _meterPhotoMediaType(String path) {
    final lower = path.toLowerCase();
    if (lower.endsWith('.heic') || lower.endsWith('.heif')) {
      return MediaType('image', 'heic');
    }
    if (lower.endsWith('.png')) return MediaType('image', 'png');
    if (lower.endsWith('.webp')) return MediaType('image', 'webp');
    return MediaType('image', 'jpeg');
  }

  static Future<Map<String, dynamic>> scanMeterPhoto({
    required String meterNumber,
    required String providerCode,
    required String imagePath,
    String? extractedText,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 400));
      return {
        'success': true,
        'detected': {
          'current_reading': 1234.5,
          'balance_units': 48.2,
          'confidence': 0.5,
          'method': 'demo',
        },
        'requires_confirmation': true,
      };
    }

    try {
      final request = http.MultipartRequest(
        'POST',
        Uri.parse('$baseUrl/monitoring/meters/$meterNumber/ocr'),
      );
      request.headers.addAll(await _authHeaders);
      request.fields['provider_code'] = providerCode;
      if (extractedText != null && extractedText.trim().isNotEmpty) {
        request.fields['extracted_text'] = extractedText.trim();
      }
      request.files.add(await http.MultipartFile.fromPath(
        'file',
        imagePath,
        contentType: _meterPhotoMediaType(imagePath),
      ));

      final streamed = await request.send().timeout(const Duration(seconds: 60));
      final response = await http.Response.fromStream(streamed);
      if (response.statusCode == 413) {
        return {
          'success': false,
          'error':
              'That photo is too large (max 3.5 MB). Try a closer shot of the meter display.',
        };
      }
      Map<String, dynamic> data;
      try {
        data = Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      } catch (_) {
        return {
          'success': false,
          'error': response.statusCode >= 500
              ? 'Our servers are having trouble right now. Please try again shortly.'
              : 'Could not read meter photo',
        };
      }

      if (response.statusCode == 200) {
        return data;
      }
      // Soft-fail: if the body still has a detected payload, let the UI open
      // the confirm dialog for manual entry instead of only showing an error.
      if (data['detected'] is Map) {
        return {
          'success': false,
          'detected': Map<String, dynamic>.from(data['detected'] as Map),
          'requires_confirmation': true,
          'ocr_message': data['ocr_message'] ?? data['detail'] ?? data['message'],
          'error': data['detail'] ?? data['message'] ?? 'OCR failed',
        };
      }
      return {'success': false, 'error': data['detail'] ?? 'OCR failed'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> confirmMeterReading({
    required String meterNumber,
    required String providerCode,
    double? currentReading,
    double? balanceUnits,
    bool acknowledgeAnomaly = false,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      return {'success': true};
    }

    try {
      final response = await http.post(
        Uri.parse('$baseUrl/monitoring/meters/$meterNumber/reading/confirm'),
        headers: await _authHeaders,
        body: jsonEncode({
          'provider_code': providerCode,
          if (currentReading != null) 'current_reading': currentReading,
          if (balanceUnits != null) 'balance_units': balanceUnits,
          if (acknowledgeAnomaly) 'acknowledge_anomaly': true,
        }),
      ).timeout(const Duration(seconds: 30));

      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      }
      final data = jsonDecode(response.body);
      final detail = data['detail'];
      if (detail is Map) {
        return {
          'success': false,
          'error': detail['message']?.toString() ?? 'Failed to save reading',
          'code': detail['code'],
          'can_override': detail['can_override'] == true,
        };
      }
      return {'success': false, 'error': detail?.toString() ?? 'Failed to save reading'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static String _responseDetail(http.Response response, String fallback) {
    try {
      final data = jsonDecode(response.body);
      if (data is Map) {
        final detail = data['detail'];
        if (detail is String && detail.trim().isNotEmpty) return detail;
        if (detail is Map && detail['message'] is String) return detail['message'] as String;
      }
    } catch (_) {}
    return fallback;
  }

  static Future<Map<String, dynamic>> importEscomTokenSms(String text) async {
    if (offlineMode) {
      return {'success': false, 'error': 'Token SMS import needs a connection'};
    }
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/monitoring/escom/sms'),
        headers: await _authHeaders,
        body: jsonEncode({'text': text}),
      ).timeout(const Duration(seconds: 30));
      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data is Map) {
        return Map<String, dynamic>.from(data);
      }
      return {
        'success': false,
        'error': _responseDetail(response, 'Could not import that SMS'),
      };
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> importEscomTokenSmsBatch(List<String> messages) async {
    if (offlineMode) {
      return {'success': false, 'error': 'Token SMS import needs a connection'};
    }
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/monitoring/escom/sms/batch'),
        headers: await _authHeaders,
        body: jsonEncode({'messages': messages}),
      ).timeout(const Duration(seconds: 30));
      final data = jsonDecode(response.body);
      if (response.statusCode == 200 && data is Map) {
        return Map<String, dynamic>.from(data);
      }
      return {
        'success': false,
        'error': _responseDetail(response, 'Could not import ESCOM SMS'),
      };
    } catch (e) {
      return {'success': false, 'error': e.toString()};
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
      _throwForResponse(response, fallback: 'Failed to load insights');
    } catch (e) {
      _throwForException(e);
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

  static Future<Map<String, dynamic>> getAdminEarnings({
    int days = 90,
    int limit = 100,
    int skip = 0,
  }) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 200));
      final txns = [..._demoAdminTransactions, ..._demoTransactions];
      final fees = txns.fold<double>(
        0,
        (sum, t) => sum + ((t['fee'] as num?)?.toDouble() ?? 0),
      );
      return {
        'success': true,
        'period_days': days,
        'platform_fee_percent': 4,
        'summary': {
          'successful_only': {
            'count': txns.where((t) => t['status'] == 'success').length,
            'platform_fees_mwk': fees,
            'utility_volume_mwk': txns.fold<double>(
              0,
              (s, t) => s + ((t['amount'] as num?)?.toDouble() ?? 0),
            ),
            'total_charged_mwk': txns.fold<double>(
              0,
              (s, t) => s + ((t['total'] as num?)?.toDouble() ?? 0),
            ),
          },
        },
        'by_provider': [],
        'daily_fees': [],
        'transactions': txns.take(limit).toList(),
      };
    }
    try {
      final headers = await _adminAuthHeaders;
      final uri = Uri.parse('$baseUrl/admin/earnings').replace(
        queryParameters: {
          'days': '$days',
          'limit': '$limit',
          'skip': '$skip',
        },
      );
      final response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {
        'error': _adminApiErrorMessage(response, 'Failed to load earnings'),
      };
    } catch (e) {
      return {'error': e.toString()};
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
      _throwForResponse(response, fallback: 'Failed to load transactions');
    } catch (e) {
      _throwForException(e);
    }
  }

  // ========== REWARDS ==========
  static Future<Map<String, dynamic>> getRewardsSummary() async {
    if (offlineMode) {
      return {
        'points': 1250,
        'total_earned_points': 2500,
        'points_value_mwk': 625,
        'referrals': 2,
        'referral_code': 'REFDEMO01',
        'achievements_earned': 3,
        'achievements_total': 9,
      };
    }
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/rewards/summary'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      }
      return {'error': _responseErrorDetail(jsonDecode(response.body)) ?? 'Failed to load rewards'};
    } catch (e) {
      return {'error': e.toString()};
    }
  }

  static Future<List<Map<String, dynamic>>> getRewardsAchievements() async {
    if (offlineMode) return [];
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/rewards/achievements'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data is List) {
          return data.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
        return List<Map<String, dynamic>>.from(data['achievements'] ?? []);
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> redeemRewardsPoints(int points, {String type = 'cash'}) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/rewards/redeem'),
        headers: await _authHeaders,
        body: jsonEncode({'points': points, 'redemption_type': type}),
      ).timeout(const Duration(seconds: 30));
      final data = jsonDecode(response.body);
      if (response.statusCode == 200) return Map<String, dynamic>.from(data as Map);
      return {'success': false, 'error': _responseErrorDetail(data) ?? 'Redemption failed'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> applyReferralCode(String code) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/rewards/apply-referral'),
        headers: await _authHeaders,
        body: jsonEncode({'referral_code': code}),
      ).timeout(const Duration(seconds: 30));
      final data = jsonDecode(response.body);
      if (response.statusCode == 200) return Map<String, dynamic>.from(data as Map);
      return {'success': false, 'error': _responseErrorDetail(data) ?? 'Invalid referral code'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // ========== SPLIT BILLS ==========
  static Future<List<Map<String, dynamic>>> getSplitBillGroups() async {
    if (offlineMode) return [];
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/split-bills/groups'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return List<Map<String, dynamic>>.from(jsonDecode(response.body) as List);
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> createSplitBillGroup({
    required String name,
    required List<String> memberPhones,
    String? description,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/split-bills/groups'),
        headers: await _authHeaders,
        body: jsonEncode({
          'name': name,
          'members': memberPhones,
          if (description != null) 'description': description,
        }),
      ).timeout(const Duration(seconds: 30));
      final data = jsonDecode(response.body);
      if (response.statusCode == 200) return Map<String, dynamic>.from(data as Map);
      return {'success': false, 'error': _responseErrorDetail(data) ?? 'Failed to create group'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> createSplitBill({
    required String groupId,
    required String providerCode,
    required String accountNumber,
    required double totalAmount,
    String? description,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/split-bills/bills'),
        headers: await _authHeaders,
        body: jsonEncode({
          'group_id': groupId,
          'provider_code': providerCode,
          'account_number': accountNumber,
          'total_amount': totalAmount,
          if (description != null) 'description': description,
        }),
      ).timeout(const Duration(seconds: 30));
      final data = jsonDecode(response.body);
      if (response.statusCode == 200) return Map<String, dynamic>.from(data as Map);
      return {'success': false, 'error': _responseErrorDetail(data) ?? 'Failed to create bill'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<List<Map<String, dynamic>>> getPendingSplitBills() async {
    if (offlineMode) return [];
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/split-bills/my-pending'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return List<Map<String, dynamic>>.from(jsonDecode(response.body) as List);
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> contributeToSplitBill(String billId, double amount) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/split-bills/bills/$billId/contribute'),
        headers: await _authHeaders,
        body: jsonEncode({'amount': amount}),
      ).timeout(const Duration(seconds: 30));
      final data = jsonDecode(response.body);
      if (response.statusCode == 200) return Map<String, dynamic>.from(data as Map);
      return {'success': false, 'error': _responseErrorDetail(data) ?? 'Contribution failed'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  // ========== SCHEDULING ==========
  static Future<List<Map<String, dynamic>>> getScheduledPayments() async {
    if (offlineMode) return [];
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/scheduling/scheduled'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return List<Map<String, dynamic>>.from(jsonDecode(response.body) as List);
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> createScheduledPayment({
    required String providerCode,
    required String accountNumber,
    required double amount,
    required String frequency,
    required String startDate,
    String? nickname,
  }) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/scheduling/scheduled'),
        headers: await _authHeaders,
        body: jsonEncode({
          'provider_code': providerCode,
          'account_number': accountNumber,
          'amount': amount,
          'frequency': frequency,
          'start_date': startDate,
          if (nickname != null) 'nickname': nickname,
        }),
      ).timeout(const Duration(seconds: 30));
      final data = jsonDecode(response.body);
      if (response.statusCode == 200) return Map<String, dynamic>.from(data as Map);
      return {'success': false, 'error': _responseErrorDetail(data) ?? 'Failed to schedule payment'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> toggleScheduledPayment(String scheduleId) async {
    try {
      final response = await http.put(
        Uri.parse('$baseUrl/scheduling/scheduled/$scheduleId/toggle'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      final data = jsonDecode(response.body);
      if (response.statusCode == 200) return Map<String, dynamic>.from(data as Map);
      return {'success': false, 'error': _responseErrorDetail(data) ?? 'Toggle failed'};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<List<Map<String, dynamic>>> getSchedulingUpcoming() async {
    if (offlineMode) return [];
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/scheduling/upcoming'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) {
        return List<Map<String, dynamic>>.from(jsonDecode(response.body) as List);
      }
      return [];
    } catch (_) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> updateNotificationSettings({
    bool? pushEnabled,
    bool? emailEnabled,
    bool? smsEnabled,
  }) async {
    try {
      final body = <String, dynamic>{};
      if (pushEnabled != null) body['push_enabled'] = pushEnabled;
      if (emailEnabled != null) body['email_enabled'] = emailEnabled;
      if (smsEnabled != null) body['sms_enabled'] = smsEnabled;

      final response = await http.put(
        Uri.parse('$baseUrl/notifications/settings'),
        headers: await _authHeaders,
        body: jsonEncode(body),
      ).timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      }
      return {'success': false};
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  static Future<Map<String, dynamic>> getNotificationSettings() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/notifications/settings'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 20));
      if (response.statusCode == 200) {
        return Map<String, dynamic>.from(jsonDecode(response.body) as Map);
      }
      return {};
    } catch (_) {
      return {};
    }
  }
}
