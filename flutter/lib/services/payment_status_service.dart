import 'dart:async';

import 'api_service.dart';

/// Mirrors web [PaymentCallbackPage] polling (~3 min while bill pay retries).
enum PaymentSyncPhase {
  checking,
  pending,
  processing,
  fulfillmentFailed,
  success,
  failed,
  error,
  stalled,
}

class PaymentStatusSnapshot {
  final PaymentSyncPhase phase;
  final String? status;
  final String? token;
  final String? transactionId;
  final String? customerName;
  final String? fulfillmentError;
  final String? errorDetail;
  final List<dynamic>? bulkTokens;

  const PaymentStatusSnapshot({
    required this.phase,
    this.status,
    this.token,
    this.transactionId,
    this.customerName,
    this.fulfillmentError,
    this.errorDetail,
    this.bulkTokens,
  });

  bool get isTerminal =>
      phase == PaymentSyncPhase.success ||
      phase == PaymentSyncPhase.failed ||
      phase == PaymentSyncPhase.error;

  bool get isPaid =>
      phase == PaymentSyncPhase.success &&
      ((token != null && token!.isNotEmpty) ||
          (bulkTokens != null && bulkTokens!.isNotEmpty));

  static const stalledMessage =
      'Payment confirmed. Token delivery is still in progress — tap Refresh or check History in a minute.';
}

class PaymentStatusService {
  PaymentStatusService._();

  static const Duration pollInterval = Duration(milliseconds: 2500);
  static const int maxPollAttempts = 72;

  /// One sync pass — same decision tree as web PaymentCallbackPage.
  static Future<PaymentStatusSnapshot> sync({
    String? transactionId,
    String? txRef,
    required int attempt,
  }) async {
    if ((transactionId == null || transactionId.isEmpty) &&
        (txRef == null || txRef.isEmpty)) {
      return const PaymentStatusSnapshot(
        phase: PaymentSyncPhase.error,
        errorDetail: 'Missing transaction reference',
      );
    }

    Map<String, dynamic> tx;
    if (txRef != null && txRef.isNotEmpty) {
      tx = await ApiService.syncPaymentByReference(txRef);
    } else {
      tx = await ApiService.syncPaymentByTransactionId(transactionId!);
    }

    if (tx['error'] != null) {
      if (attempt >= 2) {
        return PaymentStatusSnapshot(
          phase: PaymentSyncPhase.error,
          errorDetail: tx['error'].toString(),
        );
      }
      return PaymentStatusSnapshot(
        phase: PaymentSyncPhase.checking,
        errorDetail: tx['error'].toString(),
      );
    }

    final status = tx['status']?.toString();
    final token = tx['token']?.toString();
    final bulkTokens = tx['bulk_tokens'] is List
        ? List<dynamic>.from(tx['bulk_tokens'] as List)
        : null;
    final activeTxId = tx['id']?.toString() ?? transactionId;
    final customerName = tx['customer_name']?.toString();
    final fulfillmentError = tx['fulfillment_error']?.toString();
    final paymentSettling = tx['payment_settling'] == true;

    if (status == 'success' &&
        ((token != null && token.isNotEmpty) ||
            (bulkTokens != null && bulkTokens.isNotEmpty))) {
      return PaymentStatusSnapshot(
        phase: PaymentSyncPhase.success,
        status: status,
        token: token,
        bulkTokens: bulkTokens,
        transactionId: activeTxId,
        customerName: customerName,
      );
    }

    if (status == 'fulfillment_failed') {
      if (attempt >= 2 && activeTxId != null) {
        final fulfilled = await _tryFulfill(activeTxId);
        if (fulfilled != null) return fulfilled;
      }
      if (attempt < 8) {
        return PaymentStatusSnapshot(
          phase: PaymentSyncPhase.fulfillmentFailed,
          status: status,
          transactionId: activeTxId,
          customerName: customerName,
          fulfillmentError: fulfillmentError,
        );
      }
      return PaymentStatusSnapshot(
        phase: PaymentSyncPhase.fulfillmentFailed,
        status: status,
        transactionId: activeTxId,
        customerName: customerName,
        fulfillmentError: fulfillmentError,
      );
    }

    if (status == 'processing' || paymentSettling) {
      if (attempt >= 2 && activeTxId != null) {
        final fulfilled = await _tryFulfill(activeTxId);
        if (fulfilled != null) return fulfilled;
      }
      if (attempt >= maxPollAttempts) {
        return PaymentStatusSnapshot(
          phase: PaymentSyncPhase.stalled,
          status: status,
          transactionId: activeTxId,
          customerName: customerName,
          fulfillmentError: fulfillmentError ?? PaymentStatusSnapshot.stalledMessage,
        );
      }
      return PaymentStatusSnapshot(
        phase: PaymentSyncPhase.processing,
        status: status,
        transactionId: activeTxId,
        customerName: customerName,
        fulfillmentError: fulfillmentError,
      );
    }

    if (status == 'failed' || status == 'expired') {
      return PaymentStatusSnapshot(
        phase: PaymentSyncPhase.failed,
        status: status,
        transactionId: activeTxId,
      );
    }

    if (attempt >= 2 && activeTxId != null) {
      if (status == 'fulfillment_failed' || status == 'processing') {
        final fulfilled = await _tryFulfill(activeTxId);
        if (fulfilled != null) return fulfilled;
      } else if (status == 'pending' ||
          status == 'processing' ||
          status == 'fulfillment_failed') {
        final verified = await _tryVerify(activeTxId);
        if (verified != null) return verified;
      }
    }

    if (attempt >= maxPollAttempts) {
      if (status == 'pending') {
        return PaymentStatusSnapshot(
          phase: PaymentSyncPhase.pending,
          status: status,
          transactionId: activeTxId,
          errorDetail: 'Could not confirm payment status. Check History or retry below.',
        );
      }
      return PaymentStatusSnapshot(
        phase: PaymentSyncPhase.error,
        status: status,
        transactionId: activeTxId,
        errorDetail: 'Could not confirm payment status. Check History or retry below.',
      );
    }

    return PaymentStatusSnapshot(
      phase: status == 'pending'
          ? PaymentSyncPhase.pending
          : PaymentSyncPhase.checking,
      status: status,
      transactionId: activeTxId,
      customerName: customerName,
    );
  }

  static Future<PaymentStatusSnapshot?> _tryVerify(String transactionId) async {
    final verified = await ApiService.verifyPayment(transactionId);
    final tx = verified['transaction'] as Map<String, dynamic>?;
    if (tx == null) return null;

    final status = tx['status']?.toString();
    final token = tx['token']?.toString();
    final bulkTokens = tx['bulk_tokens'] is List
        ? List<dynamic>.from(tx['bulk_tokens'] as List)
        : null;

    if (status == 'success' &&
        ((token != null && token.isNotEmpty) ||
            (bulkTokens != null && bulkTokens.isNotEmpty))) {
      return PaymentStatusSnapshot(
        phase: PaymentSyncPhase.success,
        status: status,
        token: token,
        bulkTokens: bulkTokens,
        transactionId: transactionId,
        customerName: tx['customer_name']?.toString(),
      );
    }
    if (status == 'fulfillment_failed') {
      return PaymentStatusSnapshot(
        phase: PaymentSyncPhase.fulfillmentFailed,
        status: status,
        transactionId: transactionId,
        fulfillmentError: tx['fulfillment_error']?.toString(),
      );
    }
    if (status == 'failed') {
      return PaymentStatusSnapshot(
        phase: PaymentSyncPhase.failed,
        status: status,
        transactionId: transactionId,
      );
    }
    return null;
  }

  static Future<PaymentStatusSnapshot?> _tryFulfill(String transactionId) async {
    final res = await ApiService.retryPaymentFulfillment(transactionId);
    final tx = res['transaction'] as Map<String, dynamic>?;
    if (tx == null) return null;

    final status = tx['status']?.toString();
    final token = tx['token']?.toString();
    final bulkTokens = tx['bulk_tokens'] is List
        ? List<dynamic>.from(tx['bulk_tokens'] as List)
        : null;

    if (status == 'success' &&
        ((token != null && token.isNotEmpty) ||
            (bulkTokens != null && bulkTokens.isNotEmpty))) {
      return PaymentStatusSnapshot(
        phase: PaymentSyncPhase.success,
        status: status,
        token: token,
        bulkTokens: bulkTokens,
        transactionId: transactionId,
        customerName: tx['customer_name']?.toString(),
      );
    }
    return null;
  }
}

/// Polls payment status until terminal, stalled, or stopped.
class PaymentStatusPoller {
  PaymentStatusPoller({
    this.transactionId,
    this.txRef,
    required this.onUpdate,
    this.onTerminal,
  }) : assert(
          (transactionId != null && transactionId.isNotEmpty) ||
              (txRef != null && txRef.isNotEmpty),
          'transactionId or txRef required',
        );

  final String? transactionId;
  final String? txRef;
  final void Function(PaymentStatusSnapshot snapshot) onUpdate;
  final void Function(PaymentStatusSnapshot snapshot)? onTerminal;

  Timer? _timer;
  int _attempts = 0;
  bool _running = false;

  void start() {
    stop();
    _running = true;
    _attempts = 0;
    unawaited(_tick());
    _timer = Timer.periodic(PaymentStatusService.pollInterval, (_) {
      if (!_running) return;
      unawaited(_tick());
    });
  }

  Future<void> syncNow() async {
    _attempts = 0;
    _running = true;
    await _tick();
    if (!_running) return;
    _timer ??= Timer.periodic(PaymentStatusService.pollInterval, (_) {
      if (!_running) return;
      unawaited(_tick());
    });
  }

  Future<void> _tick() async {
    if (!_running) return;
    _attempts++;
    final snapshot = await PaymentStatusService.sync(
      transactionId: transactionId,
      txRef: txRef,
      attempt: _attempts,
    );

    if (!_running) return;
    onUpdate(snapshot);

    if (snapshot.isTerminal ||
        snapshot.phase == PaymentSyncPhase.stalled ||
        _attempts >= PaymentStatusService.maxPollAttempts) {
      stop();
      onTerminal?.call(snapshot);
    }
  }

  void stop() {
    _running = false;
    _timer?.cancel();
    _timer = null;
  }

  void dispose() => stop();
}
