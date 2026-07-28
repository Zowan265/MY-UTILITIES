import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../services/session_timeout_service.dart';
import '../models/models.dart';

class AuthProvider extends ChangeNotifier {
  User? _user;
  bool _isLoading = false;
  String? _error;
  
  User? get user => _user;
  bool get isLoading => _isLoading;
  String? get error => _error;
  bool get isLoggedIn => _user != null && ApiService.token != null;
  bool get isAdmin => _user?.isAdmin ?? false;
  bool get needsPinSetup => _user?.needsPinSetup ?? false;
  String? get token => ApiService.token;
  
  AuthProvider() {
    _loadUser();
  }
  
  Future<void> _loadUser() async {
    _isLoading = true;
    notifyListeners();
    
    await ApiService.loadStoredAuth();
    _user = ApiService.currentUser;
    
    _isLoading = false;
    notifyListeners();
  }
  
  Future<bool> login(String identifier, String pin) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    
    final result = await ApiService.login(identifier, pin);
    
    _isLoading = false;
    
    if (result['success'] == true) {
      _user = result['user'];
      await SessionTimeoutService.instance.recordActivity();
      notifyListeners();
      return true;
    } else {
      _error = result['error'];
      notifyListeners();
      return false;
    }
  }
  
  Future<Map<String, dynamic>> register({
    required String fullName,
    required String pin,
    String? phone,
    String? email,
  }) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    
    final result = await ApiService.register(
      fullName: fullName,
      pin: pin,
      phone: phone,
      email: email,
    );
    
    _isLoading = false;
    notifyListeners();
    
    return result;
  }
  
  Future<bool> verifyRegistration(String identifier, String code) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    
    final result = await ApiService.verifyRegistration(identifier, code);
    
    _isLoading = false;
    
    if (result['success'] == true) {
      _user = result['user'];
      notifyListeners();
      return true;
    } else {
      _error = result['error'];
      notifyListeners();
      return false;
    }
  }
  
  Future<Map<String, dynamic>> resendOtp(String identifier) async {
    return await ApiService.resendOtp(identifier);
  }
  
  Future<Map<String, dynamic>> forgotPin(String identifier) async {
    return await ApiService.forgotPin(identifier);
  }
  
  Future<bool> resetPin(String identifier, String code, String newPin) async {
    _isLoading = true;
    _error = null;
    notifyListeners();
    
    final result = await ApiService.resetPin(identifier, code, newPin);
    
    _isLoading = false;
    
    if (result['success'] == true) {
      _user = result['user'];
      await SessionTimeoutService.instance.recordActivity();
      notifyListeners();
      return true;
    } else {
      _error = result['error'];
      notifyListeners();
      return false;
    }
  }

  Future<bool> signInWithGoogle(String idToken) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    final result = await ApiService.oauthGoogle(idToken);
    _isLoading = false;

    if (result['success'] == true) {
      _user = result['user'];
      await SessionTimeoutService.instance.recordActivity();
      notifyListeners();
      return true;
    }
    _error = result['error'];
    notifyListeners();
    return false;
  }

  Future<bool> setPin(String pin) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    final result = await ApiService.setPin(pin);
    _isLoading = false;

    if (result['success'] == true) {
      if (_user != null) {
        _user = User(
          id: _user!.id,
          phone: _user!.phone,
          email: _user!.email,
          fullName: _user!.fullName,
          isAdmin: _user!.isAdmin,
          isVerified: _user!.isVerified,
          needsPinSetup: false,
          authProvider: _user!.authProvider,
        );
      }
      notifyListeners();
      return true;
    }
    _error = result['error'];
    notifyListeners();
    return false;
  }
  
  Future<void> logout() async {
    SessionTimeoutService.instance.stop();
    await SessionTimeoutService.instance.clearLastActivity();
    await ApiService.clearAuth();
    _user = null;
    _error = null;
    notifyListeners();
  }

  Future<Map<String, dynamic>> updateProfile({
    String? fullName,
    String? email,
    String? phone,
  }) async {
    final result = await ApiService.updateProfile(
      fullName: fullName,
      email: email,
      phone: phone,
    );
    if (result['success'] == true) {
      _user = result['user'];
      notifyListeners();
    }
    return result;
  }

  Future<Map<String, dynamic>> deleteAccount(String pin) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    final result = await ApiService.deleteAccount(pin);

    _isLoading = false;
    if (result['success'] == true) {
      _user = null;
      _error = null;
    } else {
      _error = result['error'];
    }
    notifyListeners();
    return result;
  }
  
  void clearError() {
    _error = null;
    notifyListeners();
  }
}
