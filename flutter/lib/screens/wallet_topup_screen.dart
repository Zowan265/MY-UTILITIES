import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants/accent_palettes.dart';
import '../services/api_service.dart';
import '../utils/app_error.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import '../widgets/error_states.dart';
import '../widgets/fintech_components.dart';
import 'main_screen.dart';

/// PayChangu checkout flow for wallet top-ups (WAL… references).
class WalletTopUpScreen extends StatefulWidget {
  const WalletTopUpScreen({
    super.key,
    required this.transactionId,
    required this.reference,
    required this.amount,
    required this.fee,
    required this.total,
    this.feePercent,
  });

  final String transactionId;
  final String reference;
  final double amount;
  final double fee;
  final double total;
  final double? feePercent;

  /// Create pending top-up then open checkout.
  static Future<void> start(BuildContext context, {required double amount}) async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);

    final created = await ApiService.addWalletFunds(amount);
    if (!nav.mounted) return;

    if (created['success'] != true) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            AppError.fromApiResult(created['error']?.toString(), fallback: 'Could not start top-up')
                .message,
          ),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    await nav.push<void>(
      MaterialPageRoute<void>(
        builder: (_) => WalletTopUpScreen(
          transactionId: created['transaction_id']?.toString() ?? '',
          reference: created['reference']?.toString() ?? '',
          amount: (created['amount'] as num?)?.toDouble() ?? amount,
          fee: (created['fee'] as num?)?.toDouble() ?? 0,
          total: (created['total'] as num?)?.toDouble() ?? amount,
          feePercent: (created['fee_percent'] as num?)?.toDouble(),
        ),
      ),
    );
  }

  @override
  State<WalletTopUpScreen> createState() => _WalletTopUpScreenState();
}

class _WalletTopUpScreenState extends State<WalletTopUpScreen> with WidgetsBindingObserver {
  bool _loading = false;
  bool _paymentInitiated = false;
  bool _paymentComplete = false;
  String? _checkoutUrl;
  double? _newBalance;
  AppError? _error;
  Timer? _pollTimer;
  int _pollAttempts = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _paymentInitiated && !_paymentComplete) {
      _syncPayment(silent: true);
    }
  }

  Future<void> _startCheckout() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final result = await ApiService.initiateWalletTopUp(widget.transactionId);

    if (!mounted) return;

    if (result['success'] != true) {
      setState(() {
        _loading = false;
        _error = AppError.fromApiResult(result['error']?.toString(), fallback: 'Payment failed');
      });
      return;
    }

    final checkout = result['checkout_url']?.toString();

    if (ApiService.offlineMode || checkout == null || checkout.isEmpty) {
      final completed = await ApiService.syncWalletTopUp(widget.transactionId);
      if (!mounted) return;
      if (completed['status'] == 'completed' || completed['success'] == true) {
        setState(() {
          _loading = false;
          _paymentInitiated = true;
          _paymentComplete = true;
          _newBalance = (completed['new_balance'] as num?)?.toDouble();
        });
      } else {
        setState(() {
          _loading = false;
          _error = AppError.fromApiResult(
            completed['error']?.toString() ?? completed['message']?.toString(),
            fallback: 'Top-up could not be completed',
          );
        });
      }
      return;
    }

    setState(() {
      _loading = false;
      _paymentInitiated = true;
      _checkoutUrl = checkout;
    });

    _startPolling();
    await _openPaymentLink(auto: true);
  }

  Future<void> _openPaymentLink({bool auto = false}) async {
    if (_checkoutUrl == null || _checkoutUrl!.isEmpty) return;

    final uri = Uri.parse(_checkoutUrl!);
    try {
      final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!launched) {
        await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = AppError.fromException(e);
        });
      }
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollAttempts = 0;
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (_paymentComplete || _pollAttempts >= 200) {
        _pollTimer?.cancel();
        return;
      }
      _syncPayment(silent: true);
    });
  }

  Future<void> _syncPayment({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    _pollAttempts++;

    final result = await ApiService.syncWalletTopUp(widget.transactionId);

    if (!mounted) return;

    if (result['error'] != null && _pollAttempts >= 3 && !silent) {
      setState(() {
        _loading = false;
        _error = AppError.fromApiResult(result['error']?.toString(), fallback: 'Status check failed');
      });
      return;
    }

    final status = result['status']?.toString();
    if (status == 'completed' || (result['success'] == true && result['new_balance'] != null)) {
      _pollTimer?.cancel();
      setState(() {
        _loading = false;
        _paymentComplete = true;
        _newBalance = (result['new_balance'] as num?)?.toDouble();
      });
      return;
    }

    if (status == 'failed' || status == 'expired') {
      _pollTimer?.cancel();
      setState(() {
        _loading = false;
        _error = AppError.fromMessage('Payment $status. Please try again.');
      });
      return;
    }

    if (!silent) setState(() => _loading = false);
  }

  @override
  Widget build(BuildContext context) {
    final brand = context.brandAccent;

    return FintechFlowScaffold(
      appBar: AppBar(
        title: const Text('Top Up Wallet'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context, _paymentComplete),
        ),
      ),
      body: _error != null && !_paymentInitiated
          ? AppErrorView(
              error: _error!,
              onRetry: _error!.isRetryable ? _startCheckout : null,
              secondaryActionLabel: 'Go Back',
              onSecondaryAction: () => Navigator.pop(context),
            )
          : _paymentComplete
              ? _buildSuccessBody(brand)
              : _buildCheckoutBody(brand),
    );
  }

  Widget _buildSuccessBody(AccentPalette brand) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check_circle, color: AppColors.success, size: 72),
            const SizedBox(height: 16),
            Text(
              'Wallet Topped Up',
              style: Theme.of(context).textTheme.headlineMedium,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            FintechMoneyText(
              amount: widget.amount.toStringAsFixed(0),
              fontSize: 28,
              color: AppColors.success,
            ),
            if (_newBalance != null) ...[
              const SizedBox(height: 12),
              Text(
                'New balance',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              FintechMoneyText(
                amount: _newBalance!.toStringAsFixed(0),
                fontSize: 22,
              ),
            ],
            const SizedBox(height: 24),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: () {
                  Navigator.pop(context, true);
                  AppNavigation.popToRootAndPush(context, const MainScreen());
                },
                child: const Text('Back to Home'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCheckoutBody(AccentPalette brand) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_error != null && _paymentInitiated)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: AppErrorBanner(
                error: _error!,
                onRetry: _error!.isRetryable ? () => _syncPayment() : null,
              ),
            ),
          FintechCard(
            accentColor: brand.main,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.account_balance_wallet, color: brand.main),
                    const SizedBox(width: 10),
                    Text(
                      'SMARTPAY WALLET',
                      style: AppTypography.jakarta(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.6,
                        color: brand.main,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _summaryRow('Top-up amount', widget.amount),
                _summaryRow('Platform fee (${widget.feePercent?.toStringAsFixed(0) ?? '4'}%)', widget.fee),
                const Divider(height: 24),
                _summaryRow('Total to pay', widget.total, bold: true),
                const SizedBox(height: 8),
                Text(
                  'Reference: ${widget.reference}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          FintechBanner(
            type: FintechBannerType.info,
            icon: Icons.lock_outline,
            title: 'Secured by PayChangu',
            message: 'Pay with Airtel Money, TNM Mpamba, or bank card on the next screen.',
          ),
          const SizedBox(height: 24),
          if (_paymentInitiated && !_paymentComplete) ...[
            FintechBanner(
              type: FintechBannerType.warning,
              icon: Icons.hourglass_top,
              title: 'Waiting for payment',
              message: 'Complete payment in PayChangu, then return here. We will confirm automatically.',
              child: OutlinedButton.icon(
                onPressed: _loading ? null : () => _syncPayment(),
                icon: _loading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh, size: 18),
                label: const Text('Refresh status'),
              ),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: _checkoutUrl != null ? () => _openPaymentLink() : null,
              icon: const Icon(Icons.open_in_new, size: 18),
              label: const Text('Open PayChangu again'),
            ),
          ] else
            ElevatedButton.icon(
              onPressed: _loading ? null : _startCheckout,
              icon: _loading
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.payment),
              label: Text(_loading ? 'Starting…' : 'Pay with PayChangu'),
            ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, double value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: bold ? FontWeight.w700 : FontWeight.w400,
                ),
          ),
          FintechMoneyText(
            amount: value.toStringAsFixed(0),
            fontSize: bold ? 18 : 14,
            color: bold ? Theme.of(context).colorScheme.primary : null,
          ),
        ],
      ),
    );
  }
}
