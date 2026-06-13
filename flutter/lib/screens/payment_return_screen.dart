import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/payment_deep_link_service.dart';
import '../services/payment_status_service.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import 'main_screen.dart';

/// Shown when PayChangu redirects back via myutilities:// deep link.
class PaymentReturnScreen extends StatefulWidget {
  static const routeName = '/payment-return';

  final PaymentReturnParams params;

  const PaymentReturnScreen({super.key, required this.params});

  @override
  State<PaymentReturnScreen> createState() => _PaymentReturnScreenState();
}

class _PaymentReturnScreenState extends State<PaymentReturnScreen> {
  PaymentSyncPhase _phase = PaymentSyncPhase.checking;
  String? _token;
  String? _customerName;
  String? _errorDetail;
  String? _fulfillmentError;
  String? _txId;
  PaymentStatusPoller? _poller;
  bool _syncing = false;

  @override
  void initState() {
    super.initState();
    _txId = widget.params.txId;
    if (widget.params.status == 'cancelled' ||
        widget.params.status == 'canceled') {
      _phase = PaymentSyncPhase.failed;
      return;
    }
    _startPolling();
  }

  void _startPolling() {
    _poller?.dispose();
    _poller = PaymentStatusPoller(
      transactionId: _txId,
      txRef: widget.params.txRef,
      onUpdate: _applySnapshot,
      onTerminal: _applySnapshot,
    )..start();
  }

  void _applySnapshot(PaymentStatusSnapshot snapshot) {
    if (!mounted) return;
    setState(() {
      _syncing = !snapshot.isTerminal &&
          snapshot.phase != PaymentSyncPhase.stalled;
      if (snapshot.transactionId != null) {
        _txId = snapshot.transactionId;
      }
      _phase = snapshot.phase;
      _token = snapshot.token;
      _customerName = snapshot.customerName;
      _errorDetail = snapshot.errorDetail;
      _fulfillmentError = snapshot.fulfillmentError;
    });
  }

  Future<void> _sync() async {
    setState(() => _syncing = true);
    await _poller?.syncNow();
    if (mounted) setState(() => _syncing = false);
  }

  Future<void> _retryFulfillment() async {
    if (_txId == null) return;
    setState(() => _syncing = true);
    final res = await PaymentStatusService.sync(
      transactionId: _txId,
      attempt: 2,
    );
    if (!mounted) return;
    _applySnapshot(res);
    setState(() => _syncing = false);
  }

  @override
  void dispose() {
    _poller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Payment'),
        automaticallyImplyLeading: _phase != PaymentSyncPhase.checking,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: _buildBody(),
        ),
      ),
    );
  }

  Widget _buildBody() {
    switch (_phase) {
      case PaymentSyncPhase.checking:
        return _syncColumn(
          const Text('Verifying payment…', style: TextStyle(fontSize: 18)),
        );
      case PaymentSyncPhase.processing:
        return _syncColumn(
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'Issuing your token…',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Payment confirmed. Utility token delivery in progress.',
                textAlign: TextAlign.center,
              ),
              if (_fulfillmentError != null) ...[
                const SizedBox(height: 8),
                Text(_fulfillmentError!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 12)),
              ],
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: _syncing ? null : _sync,
                child: const Text('Refresh'),
              ),
            ],
          ),
        );
      case PaymentSyncPhase.stalled:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.hourglass_top, color: AppColors.warning, size: 56),
            const SizedBox(height: 16),
            const Text(
              'Token delivery in progress',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              _fulfillmentError ?? PaymentStatusSnapshot.stalledMessage,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _syncing ? null : _sync,
              child: const Text('Refresh'),
            ),
          ],
        );
      case PaymentSyncPhase.success:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle, color: AppColors.success, size: 72),
            const SizedBox(height: 16),
            const Text(
              'Payment Successful!',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
            if (_customerName != null) ...[
              const SizedBox(height: 8),
              Text('Account: $_customerName'),
            ],
            if (_token != null) ...[
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.success.withAlpha(26),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.success.withAlpha(80)),
                ),
                child: SelectableText(
                  _token!,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    fontFamily: 'monospace',
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: _token!));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Token copied!')),
                  );
                },
                icon: const Icon(Icons.copy),
                label: const Text('Copy token'),
              ),
            ],
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  AppNavigation.popToRootAndPush(context, const MainScreen());
                },
                child: const Text('Go to Home'),
              ),
            ),
          ],
        );
      case PaymentSyncPhase.fulfillmentFailed:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.warning_amber, color: AppColors.warning, size: 64),
            const SizedBox(height: 16),
            const Text(
              'Token not issued yet',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            if (_fulfillmentError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_fulfillmentError!, textAlign: TextAlign.center),
              ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _syncing ? null : _retryFulfillment,
              child: const Text('Retry token delivery'),
            ),
          ],
        );
      case PaymentSyncPhase.pending:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.hourglass_top, color: AppColors.warning, size: 56),
            const SizedBox(height: 16),
            const Text('Payment still pending'),
            if (_errorDetail != null) ...[
              const SizedBox(height: 8),
              Text(_errorDetail!, textAlign: TextAlign.center),
            ],
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _syncing ? null : _sync,
              child: const Text('Check again'),
            ),
          ],
        );
      case PaymentSyncPhase.failed:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.cancel, color: AppColors.error, size: 64),
            const SizedBox(height: 16),
            const Text('Payment failed or cancelled'),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        );
      case PaymentSyncPhase.error:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: AppColors.error, size: 56),
            const SizedBox(height: 12),
            Text(_errorDetail ?? 'Could not confirm payment'),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _syncing ? null : _sync,
              child: const Text('Retry'),
            ),
          ],
        );
    }
  }

  Widget _syncColumn(Widget message) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(),
        const SizedBox(height: 16),
        message,
      ],
    );
  }
}
