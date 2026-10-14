import 'dart:async';

import 'package:flutter/foundation.dart';

import 'api_service.dart';
import 'notification_service.dart';

/// Polls the API for unread meter alerts and surfaces them as local push
/// notifications on mobile.
class MeterAlertPoller {
  MeterAlertPoller._();
  static final MeterAlertPoller instance = MeterAlertPoller._();

  Timer? _timer;
  final Set<String> _seenIds = {};

  void start() {
    if (_timer != null) return;
    _poll();
    _timer = Timer.periodic(const Duration(seconds: 30), (_) => _poll());
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _poll() async {
    try {
      final items = await ApiService.getUnreadNotifications();
      for (final item in items) {
        if (item['type'] != 'meter_alert') continue;
        final id = item['id']?.toString();
        if (id == null || _seenIds.contains(id)) continue;
        _seenIds.add(id);

        final data = Map<String, dynamic>.from(item['data'] ?? {});
        await NotificationService().showMeterAlertNotification(
          title: item['title']?.toString() ?? 'Meter Alert',
          message: item['message']?.toString() ?? 'Meter threshold reached',
          meterNumber: data['meter_number']?.toString() ?? '',
          alertType: data['alert_type']?.toString() ?? 'low_balance',
          deepLink: data['deep_link']?.toString(),
        );
      }
    } catch (e, st) {
      debugPrint('Meter alert poll failed: $e\n$st');
    }
  }
}
