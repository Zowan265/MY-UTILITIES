import 'dart:convert';
import 'dart:io';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import '../models/models.dart';

class ApiService {
  // ========== CONFIGURATION ==========
  // API Mode Configuration
  // Set to true for offline/demo testing without a backend server
  static const bool offlineMode = true;
  
  // Set to true to use local backend (your PC running the server)
  static const bool useLocalBackend = false;
  
  // Your PC's local IP address (find with ipconfig on Windows)
  // Use this when testing on a real Android device connected to same WiFi
  static const String localPcIp = '192.168.1.100'; // Change this to your PC's IP
  
  // URL Configuration
  static const String _productionUrl = 'https://smartpay-utility.preview.emergentagent.com/api';
  static const String _emulatorUrl = 'http://10.0.2.2:8001/api';  // Android emulator -> host PC
  static const String _localDeviceUrl = 'http://192.168.1.100:8001/api'; // Real device -> PC (update IP)
  
  // Automatically select the right URL
  static String get baseUrl {
    if (offlineMode) return _productionUrl; // Won't be used in offline mode
    if (useLocalBackend) {
      // Check if running on emulator or real device
      return _emulatorUrl; // Use _localDeviceUrl for real devices
    }
    return _productionUrl;
  }
  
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
  
  // ========== OFFLINE DEMO DATA ==========
  static final Map<String, dynamic> _demoUser = {
    'id': 'demo_user_001',
    'full_name': 'Demo User',
    'phone': '0999123456',
    'email': 'demo@smartpay.mw',
    'is_admin': false,
    'created_at': DateTime.now().toIso8601String(),
  };
  
  static final List<Map<String, dynamic>> _demoTransactions = [
    {
      'id': 'txn_001',
      'user_id': 'demo_user_001',
      'provider_code': 'ESCOM_PREPAID',
      'account_number': '04123456789',
      'amount': 5000.0,
      'status': 'completed',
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
      'status': 'completed',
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
      'status': 'completed',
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
  };

  // ========== AUTHENTICATION ==========
  static Future<Map<String, dynamic>> login(String identifier, String pin) async {
    // OFFLINE MODE: Accept demo credentials
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 500)); // Simulate network
      if ((identifier == '0999123456' || identifier == 'demo@smartpay.mw') && pin == '1234') {
        final user = User.fromJson(_demoUser);
        await _saveAuth('demo_token_${DateTime.now().millisecondsSinceEpoch}', user);
        return {'success': true, 'user': user};
      }
      return {'success': false, 'error': 'Invalid credentials. Use phone: 0999123456, PIN: 1234'};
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
      
      return {'success': false, 'error': data['detail'] ?? 'Registration failed'};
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
  static Future<Map<String, dynamic>> validateMeter(String providerCode, String meterNumber) async {
    // OFFLINE MODE: Simulate meter validation
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 500));
      return {
        'valid': true,
        'customer_name': 'Demo Customer',
        'address': 'Area 49, Lilongwe',
        'meter_type': providerCode.contains('PREPAID') ? 'Prepaid' : 'Postpaid',
      };
    }
    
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
    // OFFLINE MODE: Simulate payment success
    if (offlineMode) {
      await Future.delayed(const Duration(seconds: 1));
      return {
        'success': true,
        'checkoutUrl': null, // No URL needed in demo
        'status': 'completed',
        'token': '${_generateDemoToken()}-${_generateDemoToken()}-${_generateDemoToken()}-${_generateDemoToken()}',
        'reference': 'DEMO${DateTime.now().millisecondsSinceEpoch}',
      };
    }
    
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
  
  // Helper to generate demo tokens
  static String _generateDemoToken() {
    final chars = '0123456789';
    return List.generate(4, (i) => chars[(DateTime.now().microsecond + i * 7) % chars.length]).join();
  }
  
  static Future<Map<String, dynamic>> getPaymentStatus(String transactionId) async {
    // OFFLINE MODE: Always return completed
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'status': 'completed',
        'token': '1234-5678-9012-3456',
      };
    }
    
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
    // OFFLINE MODE: Return demo saved accounts
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return _demoSavedAccounts.map((a) => SavedAccount.fromJson(a)).toList();
    }
    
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
          {'name': 'Admin User', 'role': 'admin', 'email': 'admin@demo.com'},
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
        {'id': 'rule_001', 'meter_number': '04123456789', 'provider_code': 'ESCOM_PREPAID', 'threshold': 50.0, 'amount': 5000.0, 'enabled': true, 'last_triggered': null},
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
        {'id': 'grp_001', 'name': 'Family Utilities', 'member_count': 3, 'total_contribution': 15000.0},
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
        'two_factor_enabled': false,
        'biometric_enabled': true,
        'transaction_limit': 100000.0,
        'notifications_enabled': true,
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
        return List<Map<String, dynamic>>.from(jsonDecode(response.body));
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

  // ========== WALLET ==========
  static Future<Map<String, dynamic>> getWallet(String token) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'balance': 15000.0,
        'pending_balance': 0.0,
        'currency': 'MWK',
        'auto_topup_enabled': false,
      };
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/wallet'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {'balance': 0.0};
    } catch (e) {
      return {'balance': 0.0};
    }
  }

  static Future<List<dynamic>> getWalletTransactions(String token) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return [
        {'id': 'wt1', 'type': 'credit', 'amount': 10000, 'description': 'Top up', 'created_at': DateTime.now().subtract(const Duration(days: 1)).toIso8601String()},
        {'id': 'wt2', 'type': 'debit', 'amount': 5000, 'description': 'ESCOM Payment', 'created_at': DateTime.now().subtract(const Duration(days: 2)).toIso8601String()},
      ];
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/wallet/transactions'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> addWalletFunds(String token, double amount) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 500));
      return {'success': true, 'message': 'Funds added (Demo)'};
    }
    
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/wallet/add-funds?amount=$amount'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
      ).timeout(const Duration(seconds: 30));
      return jsonDecode(response.body);
    } catch (e) {
      return {'error': e.toString()};
    }
  }

  // ========== REWARDS ==========
  static Future<Map<String, dynamic>> getRewardsSummary(String token) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return {
        'total_points': 2500,
        'points_this_month': 450,
        'rank': 12,
        'level': 'Gold',
      };
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/rewards/summary'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return {'total_points': 0};
    } catch (e) {
      return {'total_points': 0};
    }
  }

  static Future<List<dynamic>> getAchievements(String token) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return [
        {'id': 'a1', 'name': 'First Payment', 'icon': '🎉', 'unlocked': true},
        {'id': 'a2', 'name': 'Regular User', 'icon': '⭐', 'unlocked': true},
        {'id': 'a3', 'name': 'Power User', 'icon': '⚡', 'unlocked': false},
        {'id': 'a4', 'name': 'Top Saver', 'icon': '💰', 'unlocked': false},
      ];
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/rewards/achievements'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<List<dynamic>> getLeaderboard(String token) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 300));
      return [
        {'name': 'John M.', 'total_points': 5200, 'is_current_user': false},
        {'name': 'Sarah K.', 'total_points': 4800, 'is_current_user': false},
        {'name': 'You', 'total_points': 2500, 'is_current_user': true},
      ];
    }
    
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/rewards/leaderboard'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
      ).timeout(const Duration(seconds: 30));
      if (response.statusCode == 200) return jsonDecode(response.body);
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> redeemPoints(String token, int points, String type) async {
    if (offlineMode) {
      await Future.delayed(const Duration(milliseconds: 500));
      return {'success': true, 'amount': points * 0.5};
    }
    
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/rewards/redeem'),
        headers: {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'},
        body: jsonEncode({'points': points, 'redemption_type': type}),
      ).timeout(const Duration(seconds: 30));
      return jsonDecode(response.body);
    } catch (e) {
      return {'error': e.toString()};
    }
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
