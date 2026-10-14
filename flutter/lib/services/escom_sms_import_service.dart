import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Gate for reading ESCOM token SMS on Android.
///
/// Inbox access stays off until the user opts in and READ_SMS is granted.
/// Callers must use [allowEscomSmsRead] before touching the inbox.
bool allowEscomSmsRead({
  required bool isAndroid,
  required bool optedIn,
  required bool permissionGranted,
}) {
  return isAndroid && optedIn && permissionGranted;
}

class EscomSmsInbox {
  static const MethodChannel _channel = MethodChannel('mw.utilities/escom_sms');

  static Future<bool> hasReadPermission() async {
    try {
      final granted = await _channel.invokeMethod<bool>('hasReadPermission');
      return granted == true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> requestReadPermission() async {
    try {
      final granted = await _channel.invokeMethod<bool>('requestReadPermission');
      return granted == true;
    } catch (_) {
      return false;
    }
  }

  /// Reads message bodies. The native side also refuses when [optedIn] is false.
  static Future<List<String>> readMessages({required bool optedIn}) async {
    if (!optedIn) return const [];
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>(
        'readEscomMessages',
        {'optedIn': true},
      );
      if (raw == null) return const [];
      return raw.map((item) => item.toString()).where((body) => body.trim().isNotEmpty).toList();
    } catch (_) {
      return const [];
    }
  }
}

class EscomSmsImportService {
  static const prefKey = 'escom_sms_import_opt_in';

  static bool get isAndroidDevice =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> isOptedIn() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(prefKey) ?? false;
  }

  static Future<bool> setOptIn(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    if (!value || !isAndroidDevice) {
      await prefs.setBool(prefKey, false);
      return false;
    }
    final granted = await EscomSmsInbox.requestReadPermission();
    await prefs.setBool(prefKey, granted);
    return granted;
  }

  /// Returns ESCOM sender texts only after an explicit opt-in and permission.
  static Future<List<String>> readEscomMessages() async {
    final android = isAndroidDevice;
    final optedIn = android && await isOptedIn();
    var granted = false;
    if (optedIn) {
      granted = await EscomSmsInbox.hasReadPermission();
    }
    if (!allowEscomSmsRead(
      isAndroid: android,
      optedIn: optedIn,
      permissionGranted: granted,
    )) {
      return const [];
    }
    return EscomSmsInbox.readMessages(optedIn: true);
  }
}
