import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../models/models.dart';

class ApiService {
  // CHANGE THIS URL TO YOUR BACKEND
  static const String baseUrl = 'https://smartpay-utility.preview.emergentagent.com/api';
  
  static String? _token;
  static User? _currentUser;

  static String? get token => _token;
  static User? get currentUser => _currentUser;

  static Map<String, String> get headers {
    final h = <String, String>{'Content-Type': 'application/json'};
    if (_token != null) {
      h['Authorization'] = 'Bearer $_token';
    }
    return h;
  }

  static Future<void> loadToken() async {
    final prefs = await SharedPreferences.getInstance();
    _token = prefs.getString('token');
    final userJson = prefs.getString('user');
    if (userJson != null) {
      _currentUser = User.fromJson(jsonDecode(userJson));
    }
  }

  static Future<void> saveToken(String token, User user) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('token', token);
    await prefs.setString('user', jsonEncode({
      'id': user.id,
      'phone': user.phone,
      'full_name': user.fullName,
      'email': user.email,
      'is_admin': user.isAdmin,
      'is_verified': user.isVerified,
    }));
    _token = token;
    _currentUser = user;
  }

  static Future<void> clearToken() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    await prefs.remove('user');
    _token = null;
    _currentUser = null;
  }

  static Future<Map<String, dynamic>> login(String identifier, String pin) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'identifier': identifier, 'pin': pin}),
      );
      
      final data = jsonDecode(response.body);
      
      if (response.statusCode == 200 && data['access_token'] != null) {
        final user = User.fromJson(data['user']);
        await saveToken(data['access_token'], user);
        return {'success': true, 'user': user};
      }
      
      return {'success': false, 'error': data['detail'] ?? 'Login failed'};
    } catch (e) {
      return {'success': false, 'error': 'Connection error: $e'};
    }
  }

  static Future<Map<String, dynamic>> register(String phone, String fullName, String pin, String? email) async {
    try {
      final body = <String, String>{
        'phone': phone,
        'full_name': fullName,
        'pin': pin,
      };
      if (email != null && email.isNotEmpty) {
        body['email'] = email;
      }
      
      final response = await http.post(
        Uri.parse('$baseUrl/auth/register'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(body),
      );
      
      final data = jsonDecode(response.body);
      
      if (response.statusCode == 200 && data['access_token'] != null) {
        final user = User.fromJson(data['user']);
        await saveToken(data['access_token'], user);
        return {'success': true, 'user': user};
      }
      
      return {'success': false, 'error': data['detail'] ?? 'Registration failed'};
    } catch (e) {
      return {'success': false, 'error': 'Connection error: $e'};
    }
  }

  static Future<List<Provider>> getProviders() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/providers'), headers: headers);
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((p) => Provider.fromJson(p)).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<List<Transaction>> getTransactions() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/transactions'), headers: headers);
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((t) => Transaction.fromJson(t)).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> validateMeter(String providerCode, String meterNumber) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/paychangu/validate'),
        headers: headers,
        body: jsonEncode({'provider_code': providerCode, 'meter_number': meterNumber}),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'valid': false, 'message': 'Validation error: $e'};
    }
  }

  static Future<Map<String, dynamic>> initiatePayment(String providerCode, String accountNumber, double amount) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/payments/initiate'),
        headers: headers,
        body: jsonEncode({
          'provider_code': providerCode,
          'account_number': accountNumber,
          'amount': amount,
        }),
      );
      return jsonDecode(response.body);
    } catch (e) {
      return {'success': false, 'detail': 'Payment error: $e'};
    }
  }

  static Future<List<SavedAccount>> getSavedAccounts() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/saved-accounts'), headers: headers);
      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data.map((a) => SavedAccount.fromJson(a)).toList();
      }
      return [];
    } catch (e) {
      return [];
    }
  }

  static Future<Map<String, dynamic>> getStats() async {
    try {
      final response = await http.get(Uri.parse('$baseUrl/stats'), headers: headers);
      if (response.statusCode == 200) {
        return jsonDecode(response.body);
      }
      return {};
    } catch (e) {
      return {};
    }
  }
}
