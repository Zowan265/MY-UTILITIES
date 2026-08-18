import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'api_service.dart';

class SessionTimeoutService {
  static final SessionTimeoutService _instance =
      SessionTimeoutService._internal();
  static SessionTimeoutService get instance => _instance;
  SessionTimeoutService._internal();

  static const _lastActivityKey = 'session_last_activity_ms';
  static const int defaultTimeoutMinutes = 20;

  Timer? _timer;
  int _timeoutMinutes = defaultTimeoutMinutes;
  VoidCallback? _onTimeout;
  bool _isActive = false;
  bool _initialized = false;
  int _lastPersistMs = 0;

  int get timeoutMinutes => _timeoutMinutes;

  Future<void> initialize() async {
    if (_initialized) return;
    try {
      final limits = await ApiService.getPlatformLimits();
      final minutes = limits['session_inactivity_timeout_minutes'];
      if (minutes is num && minutes > 0) {
        _timeoutMinutes = minutes.toInt();
      }
    } catch (_) {
      _timeoutMinutes = defaultTimeoutMinutes;
    }
    _initialized = true;
  }

  /// Starts the in-memory timer and checks persisted inactivity on startup.
  Future<void> start({required VoidCallback onTimeout}) async {
    await initialize();
    _onTimeout = onTimeout;
    _isActive = true;

    final prefs = await SharedPreferences.getInstance();
    if (!prefs.containsKey(_lastActivityKey)) {
      await _persistActivity(force: true);
    }

    if (await hasExpiredSinceLastActivity()) {
      _fireTimeout();
      return;
    }

    await _resetTimer();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
    _isActive = false;
    _onTimeout = null;
  }

  /// Throttled activity bump — safe to call on every pointer event.
  void resetActivity() {
    if (!_isActive) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastPersistMs < 30000) {
      _resetTimerSync();
      return;
    }
    unawaited(_persistActivity(force: true));
  }

  /// Always writes last-activity (tab hide, login, explicit refresh).
  Future<void> recordActivity() async {
    await _persistActivity(force: true);
    if (_isActive) {
      await _resetTimer();
    }
  }

  Future<bool> hasExpiredSinceLastActivity() async {
    await initialize();
    final prefs = await SharedPreferences.getInstance();
    final lastMs = prefs.getInt(_lastActivityKey);
    if (lastMs == null) return false;
    final elapsed = DateTime.now().millisecondsSinceEpoch - lastMs;
    return elapsed > Duration(minutes: _timeoutMinutes).inMilliseconds;
  }

  Future<void> clearLastActivity() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_lastActivityKey);
    _lastPersistMs = 0;
  }

  Future<void> _persistActivity({required bool force}) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && now - _lastPersistMs < 30000) return;
    _lastPersistMs = now;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastActivityKey, now);
  }

  Future<void> _resetTimer() async {
    _timer?.cancel();
    _timer = Timer(Duration(minutes: _timeoutMinutes), () {
      if (_isActive) {
        _fireTimeout();
      }
    });
  }

  void _resetTimerSync() {
    _timer?.cancel();
    _timer = Timer(Duration(minutes: _timeoutMinutes), () {
      if (_isActive) {
        _fireTimeout();
      }
    });
  }

  void _fireTimeout() {
    if (!_isActive || _onTimeout == null) return;
    stop();
    _onTimeout!();
  }

  void dispose() {
    stop();
  }
}
