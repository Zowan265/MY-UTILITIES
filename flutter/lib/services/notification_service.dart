import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notifications = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  /// Set by the app shell so a tapped notification can open the scan flow.
  static void Function(String? payload)? onPayload;

  Future<void> initialize() async {
    if (_initialized) return;
    if (defaultTargetPlatform == TargetPlatform.macOS) {
      _initialized = true;
      return;
    }

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    // Request permissions later from settings — avoids blocking or interrupting cold start.
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
    );

    await _notifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: _onNotificationTapped,
    );

    _initialized = true;
  }

  void _onNotificationTapped(NotificationResponse response) {
    debugPrint('Notification tapped: ${response.payload}');
    onPayload?.call(response.payload);
  }

  Future<bool> requestPermissions() async {
    final android = _notifications.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    final iOS = _notifications.resolvePlatformSpecificImplementation<
        IOSFlutterLocalNotificationsPlugin>();

    if (android != null) {
      final granted = await android.requestNotificationsPermission();
      return granted ?? false;
    }

    if (iOS != null) {
      final granted = await iOS.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }

    return false;
  }

  Future<void> showPaymentSuccessNotification({
    required String reference,
    required double amount,
    required String provider,
    String? token,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool('push_notifications') ?? true;
    if (!enabled) return;

    const androidDetails = AndroidNotificationDetails(
      'payment_channel',
      'Payment Notifications',
      channelDescription: 'Notifications for payment updates',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    String body = 'MWK ${amount.toStringAsFixed(0)} payment to $provider successful!';
    if (token != null) {
      body += '\nToken: $token';
    }

    await _notifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'Payment Successful ✓',
      body,
      details,
      payload: 'payment:$reference',
    );
  }

  Future<void> showMeterAlertNotification({
    required String title,
    required String message,
    required String meterNumber,
    required String alertType,
    String? deepLink,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool('push_notifications') ?? true;
    if (!enabled) return;

    const androidDetails = AndroidNotificationDetails(
      'alert_channel',
      'Alert Notifications',
      channelDescription: 'Low balance and high usage meter alerts',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _notifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      title,
      message,
      details,
      payload: (deepLink != null && deepLink.isNotEmpty)
          ? deepLink
          : 'meter_alert:$meterNumber:$alertType',
    );
  }

  Future<void> showLowBalanceNotification({
    required String meterNumber,
    required String provider,
    required double balance,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool('push_notifications') ?? true;
    if (!enabled) return;

    const androidDetails = AndroidNotificationDetails(
      'alert_channel',
      'Alert Notifications',
      channelDescription: 'Low balance and expiry alerts',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _notifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'Low Balance Alert ⚠️',
      '$provider meter $meterNumber has low balance: ${balance.toStringAsFixed(1)} units',
      details,
      payload: 'meter:$meterNumber',
    );
  }

  Future<void> showSubscriptionExpiryNotification({
    required String accountNumber,
    required String provider,
    required int daysLeft,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool('push_notifications') ?? true;
    if (!enabled) return;

    const androidDetails = AndroidNotificationDetails(
      'alert_channel',
      'Alert Notifications',
      channelDescription: 'Low balance and expiry alerts',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final urgency = daysLeft <= 1 ? '🔴' : daysLeft <= 3 ? '🟠' : '🟡';

    await _notifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'Subscription Expiring $urgency',
      '$provider subscription expires in $daysLeft day${daysLeft == 1 ? '' : 's'}',
      details,
      payload: 'subscription:$accountNumber',
    );
  }

  Future<void> showRewardNotification({
    required int points,
    required String reason,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final enabled = prefs.getBool('push_notifications') ?? true;
    if (!enabled) return;

    const androidDetails = AndroidNotificationDetails(
      'rewards_channel',
      'Rewards Notifications',
      channelDescription: 'Points and rewards updates',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
      icon: '@mipmap/ic_launcher',
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    const details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _notifications.show(
      DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'Points Earned! 🎉',
      'You earned $points points for $reason',
      details,
      payload: 'rewards',
    );
  }

  Future<void> cancelAll() async {
    await _notifications.cancelAll();
  }
}
