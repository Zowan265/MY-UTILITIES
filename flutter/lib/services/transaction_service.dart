import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import './supabase_service.dart';

/// Model for a transaction
class TransactionModel {
  final String id;
  final String userId;
  final String service;
  final String description;
  final String accountRef;
  final double amount;
  final String category;
  final String txStatus;
  final String? txRef;
  final String? token;
  final bool queuedOffline;
  final DateTime createdAt;

  TransactionModel({
    required this.id,
    required this.userId,
    required this.service,
    required this.description,
    required this.accountRef,
    required this.amount,
    required this.category,
    required this.txStatus,
    this.txRef,
    this.token,
    required this.queuedOffline,
    required this.createdAt,
  });

  factory TransactionModel.fromJson(Map<String, dynamic> json) {
    return TransactionModel(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      service: json['service'] as String,
      description: json['description'] as String,
      accountRef: json['account_ref'] as String,
      amount: (json['amount'] as num).toDouble(),
      category: json['category'] as String,
      txStatus: json['tx_status'] as String,
      txRef: json['tx_ref'] as String?,
      token: json['token'] as String?,
      queuedOffline: json['queued_offline'] as bool? ?? false,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() => {
    'user_id': userId,
    'service': service,
    'description': description,
    'account_ref': accountRef,
    'amount': amount,
    'category': category,
    'tx_status': txStatus,
    'tx_ref': txRef,
    'token': token,
    'queued_offline': queuedOffline,
  };

  String get formattedAmount {
    final intPart = amount.toInt();
    final s = intPart.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buffer.write(',');
      buffer.write(s[i]);
    }
    buffer.write('.00');
    return buffer.toString();
  }

  String get timeLabel {
    final now = DateTime.now();
    final diff = now.difference(createdAt);
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays} days ago';
    return '${createdAt.day}/${createdAt.month}/${createdAt.year}';
  }
}

class TransactionService {
  static TransactionService? _instance;
  static TransactionService get instance =>
      _instance ??= TransactionService._();
  TransactionService._();

  SupabaseClient get _client => SupabaseService.instance.client;
  String? get _userId => SupabaseService.instance.currentUser?.id;

  RealtimeChannel? _channel;

  /// Fetch all transactions for the current user
  Future<List<TransactionModel>> fetchTransactions({String? category}) async {
    try {
      final uid = _userId;
      if (uid == null) return [];

      var query = _client.from('transactions').select().eq('user_id', uid);

      if (category != null && category != 'all') {
        query = query.eq('category', category);
      }

      final data = await query.order('created_at', ascending: false).limit(50);

      return (data as List)
          .map((e) => TransactionModel.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('fetchTransactions error: $e');
      return [];
    }
  }

  /// Insert a new transaction (used after successful payment or for offline queue)
  Future<TransactionModel?> insertTransaction({
    required String service,
    required String description,
    required String accountRef,
    required double amount,
    required String category,
    String txStatus = 'success',
    String? token,
    bool queuedOffline = false,
  }) async {
    try {
      final uid = _userId;
      if (uid == null) return null;

      final txRef = 'TXN${DateTime.now().millisecondsSinceEpoch}';

      final data = await _client
          .from('transactions')
          .insert({
            'user_id': uid,
            'service': service,
            'description': description,
            'account_ref': accountRef,
            'amount': amount,
            'category': category,
            'tx_status': txStatus,
            'tx_ref': txRef,
            'token': token,
            'queued_offline': queuedOffline,
          })
          .select()
          .single();

      return TransactionModel.fromJson(data);
    } catch (e) {
      debugPrint('insertTransaction error: $e');
      return null;
    }
  }

  /// Update transaction status (e.g. queued → success after reconnect)
  Future<bool> updateTransactionStatus(String id, String newStatus) async {
    try {
      await _client
          .from('transactions')
          .update({'tx_status': newStatus, 'queued_offline': false})
          .eq('id', id);
      return true;
    } catch (e) {
      debugPrint('updateTransactionStatus error: $e');
      return false;
    }
  }

  /// Subscribe to realtime changes for the current user's transactions
  void subscribeRealtime({
    required void Function(TransactionModel tx) onInsert,
    required void Function(TransactionModel tx) onUpdate,
    required void Function(String id) onDelete,
  }) {
    final uid = _userId;
    if (uid == null) return;

    _channel = _client
        .channel('transactions_$uid')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'transactions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: uid,
          ),
          callback: (payload) {
            try {
              final tx = TransactionModel.fromJson(
                payload.newRecord,
              );
              onInsert(tx);
            } catch (e) {
              debugPrint('realtime insert parse error: $e');
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'transactions',
          filter: PostgresChangeFilter(
            type: PostgresChangeFilterType.eq,
            column: 'user_id',
            value: uid,
          ),
          callback: (payload) {
            try {
              final tx = TransactionModel.fromJson(
                payload.newRecord,
              );
              onUpdate(tx);
            } catch (e) {
              debugPrint('realtime update parse error: $e');
            }
          },
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.delete,
          schema: 'public',
          table: 'transactions',
          callback: (payload) {
            try {
              final id = payload.oldRecord['id'] as String?;
              if (id != null) onDelete(id);
            } catch (e) {
              debugPrint('realtime delete parse error: $e');
            }
          },
        )
        .subscribe();
  }

  void unsubscribeRealtime() {
    _channel?.unsubscribe();
    _channel = null;
  }
}
