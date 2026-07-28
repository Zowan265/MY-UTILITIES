import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import './transaction_service.dart';

/// Represents a payment queued while offline
class QueuedPayment {
  final String id;
  final String service;
  final String description;
  final String accountRef;
  final double amount;
  final String category;
  final String? token;
  final DateTime queuedAt;

  QueuedPayment({
    required this.id,
    required this.service,
    required this.description,
    required this.accountRef,
    required this.amount,
    required this.category,
    this.token,
    required this.queuedAt,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'service': service,
    'description': description,
    'accountRef': accountRef,
    'amount': amount,
    'category': category,
    'token': token,
    'queuedAt': queuedAt.toIso8601String(),
  };

  factory QueuedPayment.fromJson(Map<String, dynamic> json) => QueuedPayment(
    id: json['id'] as String,
    service: json['service'] as String,
    description: json['description'] as String,
    accountRef: json['accountRef'] as String,
    amount: (json['amount'] as num).toDouble(),
    category: json['category'] as String,
    token: json['token'] as String?,
    queuedAt: DateTime.parse(json['queuedAt'] as String),
  );
}

class OfflineQueueService {
  static OfflineQueueService? _instance;
  static OfflineQueueService get instance =>
      _instance ??= OfflineQueueService._();
  OfflineQueueService._();

  static const _queueKey = 'offline_payment_queue';

  /// Check if device is currently online
  Future<bool> isOnline() async {
    try {
      final result = await Connectivity().checkConnectivity();
      return result.any(
        (r) =>
            r == ConnectivityResult.mobile ||
            r == ConnectivityResult.wifi ||
            r == ConnectivityResult.ethernet,
      );
    } catch (_) {
      return true; // assume online if check fails
    }
  }

  /// Load all queued payments from local storage
  Future<List<QueuedPayment>> loadQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_queueKey);
      if (raw == null || raw.isEmpty) return [];
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => QueuedPayment.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('loadQueue error: $e');
      return [];
    }
  }

  /// Save queue to local storage
  Future<void> _saveQueue(List<QueuedPayment> queue) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _queueKey,
      jsonEncode(queue.map((e) => e.toJson()).toList()),
    );
  }

  /// Add a payment to the offline queue
  Future<void> enqueue(QueuedPayment payment) async {
    final queue = await loadQueue();
    queue.add(payment);
    await _saveQueue(queue);
    debugPrint(
      'Queued offline payment: ${payment.service} - ${payment.amount}',
    );
  }

  /// Remove a payment from the queue by id
  Future<void> dequeue(String id) async {
    final queue = await loadQueue();
    queue.removeWhere((p) => p.id == id);
    await _saveQueue(queue);
  }

  /// Process all queued payments when back online
  /// Returns number of successfully processed payments
  Future<int> processQueue({
    void Function(QueuedPayment payment)? onProcessed,
    void Function(QueuedPayment payment, String error)? onFailed,
  }) async {
    final online = await isOnline();
    if (!online) return 0;

    final queue = await loadQueue();
    if (queue.isEmpty) return 0;

    int processed = 0;
    final toRemove = <String>[];

    for (final payment in queue) {
      try {
        final tx = await TransactionService.instance.insertTransaction(
          service: payment.service,
          description: payment.description,
          accountRef: payment.accountRef,
          amount: payment.amount,
          category: payment.category,
          txStatus: 'success',
          token: payment.token,
          queuedOffline: false,
        );

        if (tx != null) {
          toRemove.add(payment.id);
          processed++;
          onProcessed?.call(payment);
          debugPrint('Processed queued payment: ${payment.service}');
        }
      } catch (e) {
        debugPrint('Failed to process queued payment ${payment.id}: $e');
        onFailed?.call(payment, e.toString());
      }
    }

    // Remove successfully processed payments
    for (final id in toRemove) {
      await dequeue(id);
    }

    return processed;
  }

  /// Submit a payment — queues it if offline, submits directly if online
  Future<({bool queued, TransactionModel? transaction})> submitPayment({
    required String service,
    required String description,
    required String accountRef,
    required double amount,
    required String category,
    String? token,
  }) async {
    final online = await isOnline();

    if (!online) {
      // Queue the payment for later
      final payment = QueuedPayment(
        id: 'Q${DateTime.now().millisecondsSinceEpoch}',
        service: service,
        description: description,
        accountRef: accountRef,
        amount: amount,
        category: category,
        token: token,
        queuedAt: DateTime.now(),
      );
      await enqueue(payment);
      return (queued: true, transaction: null);
    }

    // Submit directly
    final tx = await TransactionService.instance.insertTransaction(
      service: service,
      description: description,
      accountRef: accountRef,
      amount: amount,
      category: category,
      txStatus: 'success',
      token: token,
      queuedOffline: false,
    );

    return (queued: false, transaction: tx);
  }

  /// Listen for connectivity changes and auto-process queue when back online
  Stream<List<ConnectivityResult>> get connectivityStream =>
      Connectivity().onConnectivityChanged;
}
