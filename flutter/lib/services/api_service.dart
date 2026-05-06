import 'dart:convert';
import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../models/models.dart';

class ApiService {
  // ========== CONFIGURATION ==========
  // Change this URL to your backend server
  // For local testing: 'http://10.0.2.2:8001/api' (Android emulator)
  // For local testing: 'http://localhost:8001/api' (iOS simulator)
  // For production: Your actual backend URL
  static const String baseUrl = 'https://smartpay-utility.preview.emergentagent.com/api';
  
  // Timeout durations (in seconds)
  static const int otpTimeoutSeconds = 120;     // 2 minutes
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
  
  // ========== AUTHENTICATION ==========
  static Future<Map<String, dynamic>> login(String identifier, String pin) async {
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
      
      return {'success': false, 'error': data['detail'] ?? 'Login failed'};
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
      
      return {'success': false, 'error': data['detail'] ?? 'Registration failed'};
    } catch (e) {
      return {'success': false, 'error': 'Connection error: ${e.toString()}'};
    }
  }
  
  static Future<Map<String, dynamic>> verifyRegistration(String identifier, String code) async {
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
  
  // ========== PROVIDERS ==========
  static Future<List<Provider>> getProviders() async {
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
  static Future<Map<String, dynamic>> validateMeter(String providerCode, String meterNumber) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/paychangu/validate'),
        headers: _headers,
        body: jsonEncode({
          'provider_code': providerCode,
          'meter_number': meterNumber,
        }),
      ).timeout(const Duration(seconds: 30));
      
      return jsonDecode(response.body);
    } catch (e) {
      return {'valid': false, 'message': 'Validation error: ${e.toString()}'};
    }
  }
  
  // ========== PAYMENTS (PayChangu) ==========
  static Future<Map<String, dynamic>> createTransaction({
    required String providerCode,
    required String accountNumber,
    required double amount,
    String? packageName,
  }) async {
    try {
      final body = <String, dynamic>{
        'provider_code': providerCode,
        'account_number': accountNumber,
        'amount': amount,
      };
      if (packageName != null) body['package_name'] = packageName;
      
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
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/payments/initiate?transaction_id=$transactionId'),
        headers: _headers,
      ).timeout(const Duration(seconds: 30));
      
      final data = jsonDecode(response.body);
      
      if (response.statusCode == 200) {
        return {
          'success': true,
          'checkoutUrl': data['checkout_url'],
          'status': data['status'],
          'token': data['token'],
          'reference': data['reference'],
        };
      }
      
      return {'success': false, 'error': data['detail'] ?? 'Payment failed'};
    } catch (e) {
      return {'success': false, 'error': 'Connection error: ${e.toString()}'};
    }
  }
  
  static Future<Map<String, dynamic>> getPaymentStatus(String transactionId) async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/payments/status/$transactionId'),
        headers: _headers,
      ).timeout(const Duration(seconds: 30));
      
      return jsonDecode(response.body);
    } catch (e) {
      return {'error': 'Connection error: ${e.toString()}'};
    }
  }
  
  // ========== SAVED ACCOUNTS ==========
  static Future<List<SavedAccount>> getSavedAccounts() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/saved-accounts'),
        headers: _headers,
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

  static Future<Map<String, dynamic>> createMeterAlert(String meterNumber, String alertType, double threshold) async {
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

  static Future<Map<String, dynamic>> toggleAutoPayRule(String ruleId) async {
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

  // ========== TRUSTED BENEFICIARIES ==========
  static Future<List<dynamic>> getTrustedBeneficiaries() async {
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
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/beneficiaries?meter_number=$meterNumber&provider_code=$providerCode&nickname=$nickname'),
        headers: await _authHeaders,
      ).timeout(const Duration(seconds: 30));
      return jsonDecode(response.body);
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
}
