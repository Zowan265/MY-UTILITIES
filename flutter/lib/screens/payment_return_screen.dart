import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/api_service.dart';
import '../services/payment_deep_link_service.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import 'main_screen.dart';

/// Shown when PayChangu redirects back via myutilities:// deep link.
class PaymentReturnScreen extends StatefulWidget {
  final PaymentReturnParams params;

  const PaymentReturnScreen({super.key, required this.params});

  @override
  State<PaymentReturnScreen> createState() => _PaymentReturnScreenState();
}

class _PaymentReturnScreenState extends State<PaymentReturnScreen> {
  String _phase = 'checking';
  String? _token;
  String? _customerName;
  String? _errorDetail;
  String? _txId;
  Timer? _pollTimer;
  int _attempts = 0;

  @override
  void initState() {
    super.initState();
    _txId = widget.params.txId;
    if (widget.params.status == 'cancelled' ||
        widget.params.status == 'canceled') {
      setState(() => _phase = 'failed');
      return;
    }
    _sync();
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (_phase == 'success' || _phase == 'failed' || _attempts >= 15) {
        _pollTimer?.cancel();
        return;
      }
      _sync(silent: true);
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _sync({bool silent = false}) async {
    if (!silent) setState(() => _phase = 'checking');
    _attempts++;

    Map<String, dynamic> data;
    final txRef = widget.params.txRef;
    if (txRef != null && txRef.isNotEmpty) {
      data = await ApiService.syncPaymentByReference(txRef);
    } else if (_txId != null) {
      data = await ApiService.syncPaymentByTransactionId(_txId!);
    } else {
      setState(() => _phase = 'error');
      return;
    }

    if (!mounted) return;
    if (data['error'] != null) {
      if (_attempts >= 3) {
        setState(() {
          _phase = 'error';
          _errorDetail = data['error'].toString();
        });
      }
      return;
    }

    final status = data['status']?.toString();
    final token = data['token']?.toString();
    if (data['id'] != null) _txId = data['id'].toString();
    _customerName = data['customer_name']?.toString();

    if (status == 'success' && token != null && token.isNotEmpty) {
      _pollTimer?.cancel();
      setState(() {
        _phase = 'success';
        _token = token;
      });
      return;
    }

    if (status == 'fulfillment_failed') {
      setState(() {
        _phase = 'fulfillment_failed';
        _errorDetail = data['fulfillment_error']?.toString();
      });
      await _retryFulfillment();
      return;
    }

    if (status == 'processing') {
      setState(() => _phase = 'processing');
      return;
    }

    if (status == 'failed' || status == 'expired') {
      _pollTimer?.cancel();
      setState(() => _phase = 'failed');
      return;
    }

    if (_txId != null &&
        (status == 'pending' || status == 'processing') &&
        _attempts >= 2) {
      final verified = await ApiService.verifyPayment(_txId!);
      final tx = verified['transaction'] as Map<String, dynamic>?;
      if (tx != null &&
          tx['status'] == 'success' &&
          tx['token'] != null &&
          '${tx['token']}'.isNotEmpty) {
        _pollTimer?.cancel();
        setState(() {
          _phase = 'success';
          _token = tx['token'].toString();
        });
        return;
      }
    }

    if (!silent) {
      setState(() => _phase = status == 'pending' ? 'pending' : 'checking');
    }
  }

  Future<void> _retryFulfillment() async {
    if (_txId == null) return;
    final res = await ApiService.retryPaymentFulfillment(_txId!);
    final tx = res['transaction'] as Map<String, dynamic>?;
    if (tx != null &&
        tx['status'] == 'success' &&
        tx['token'] != null &&
        '${tx['token']}'.isNotEmpty) {
      _pollTimer?.cancel();
      if (mounted) {
        setState(() {
          _phase = 'success';
          _token = tx['token'].toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Payment'),
        automaticallyImplyLeading: _phase != 'checking',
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
      case 'checking':
        return const Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 16),
            Text('Verifying payment…', style: TextStyle(fontSize: 18)),
          ],
        );
      case 'processing':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 16),
            const Text(
              'Issuing your token…',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            const Text(
              'Payment confirmed. Utility token delivery in progress.',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () => _sync(),
              child: const Text('Refresh'),
            ),
          ],
        );
      case 'success':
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
      case 'fulfillment_failed':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.warning_amber, color: AppColors.warning, size: 64),
            const SizedBox(height: 16),
            const Text(
              'Token not issued yet',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
            ),
            if (_errorDetail != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_errorDetail!, textAlign: TextAlign.center),
              ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _retryFulfillment,
              child: const Text('Retry token delivery'),
            ),
          ],
        );
      case 'pending':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.hourglass_top, color: AppColors.warning, size: 56),
            const SizedBox(height: 16),
            const Text('Payment still pending'),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: () => _sync(), child: const Text('Check again')),
          ],
        );
      case 'failed':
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
      default:
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, color: AppColors.error, size: 56),
            const SizedBox(height: 12),
            Text(_errorDetail ?? 'Could not confirm payment'),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: () => _sync(), child: const Text('Retry')),
          ],
        );
    }
  }
}
