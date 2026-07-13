import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/api_service.dart';
import '../services/payment_deep_link_service.dart';
import '../utils/app_error.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import '../widgets/error_states.dart';
import '../widgets/fintech_components.dart';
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
  double? _walletBalance;
  Timer? _pollTimer;
  int _attempts = 0;

  bool get _isWalletTopUp => widget.params.txRef?.startsWith('WAL') == true;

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
      if (_phase == 'success' || _phase == 'failed' || _attempts >= 300) {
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
    if (_isWalletTopUp && txRef != null && txRef.isNotEmpty) {
      data = await ApiService.syncWalletTopUpByReference(txRef);
    } else if (txRef != null && txRef.isNotEmpty) {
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

    if (_isWalletTopUp) {
      final status = data['status']?.toString();
      if (status == 'completed' || data['success'] == true) {
        _pollTimer?.cancel();
        setState(() {
          _phase = 'wallet_success';
          _walletBalance = (data['new_balance'] as num?)?.toDouble();
        });
      } else if (status == 'failed' || status == 'expired') {
        _pollTimer?.cancel();
        setState(() => _phase = 'failed');
      } else if (!silent) {
        setState(() => _phase = status == 'pending' ? 'pending' : 'checking');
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
    return FintechFlowScaffold(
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
        return FintechBanner(
          type: FintechBannerType.warning,
          icon: Icons.hourglass_top,
          title: 'Issuing your token…',
          message: 'Payment confirmed. Utility token delivery in progress.',
          child: OutlinedButton(
            onPressed: () => _sync(),
            child: const Text('Refresh'),
          ),
        );
      case 'success':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle, color: AppColors.success, size: 72),
            const SizedBox(height: 16),
            Text(
              'Payment Successful!',
              style: AppTypography.jakarta(
                fontSize: 22,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (_customerName != null) ...[
              const SizedBox(height: 8),
              Text('Account: $_customerName'),
            ],
            if (_token != null) ...[
              const SizedBox(height: 24),
              FintechTokenDisplay(
                token: _token!,
                onCopy: () {
                  Clipboard.setData(ClipboardData(text: _token!));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Token copied!')),
                  );
                },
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
      case 'wallet_success':
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.account_balance_wallet, color: AppColors.success, size: 72),
            const SizedBox(height: 16),
            Text(
              'Wallet Topped Up',
              style: AppTypography.jakarta(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            if (_walletBalance != null) ...[
              const SizedBox(height: 12),
              Text('New balance', style: Theme.of(context).textTheme.bodySmall),
              FintechMoneyText(amount: _walletBalance!.toStringAsFixed(0), fontSize: 24),
            ],
            const SizedBox(height: 24),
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
        return FintechBanner(
          type: FintechBannerType.warning,
          icon: Icons.warning_amber,
          title: 'Token not issued yet',
          message: _errorDetail ?? 'Token delivery is still in progress.',
          child: ElevatedButton(
            onPressed: _retryFulfillment,
            child: const Text('Retry token delivery'),
          ),
        );
      case 'pending':
        return FintechBanner(
          type: FintechBannerType.warning,
          icon: Icons.hourglass_top,
          title: 'Payment still pending',
          message: 'We are waiting for payment confirmation.',
          child: ElevatedButton(
            onPressed: () => _sync(),
            child: const Text('Check again'),
          ),
        );
      case 'failed':
        return FintechBanner(
          type: FintechBannerType.error,
          icon: Icons.cancel,
          title: 'Payment failed or cancelled',
          message: 'The payment could not be completed.',
          child: ElevatedButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        );
      default:
        final err = AppError.fromApiResult(_errorDetail, fallback: 'Could not confirm your payment.');
        return AppErrorView(
          error: err,
          onRetry: err.isRetryable ? () => _sync() : null,
          secondaryActionLabel: 'Close',
          onSecondaryAction: () => Navigator.pop(context),
        );
    }
  }
}
