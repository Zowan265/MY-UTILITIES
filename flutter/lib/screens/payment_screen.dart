import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../models/models.dart' as models;
import '../utils/app_error.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import '../widgets/countdown_timer.dart';
import '../widgets/error_states.dart';
import '../widgets/fintech_components.dart';
import '../widgets/contact_support_buttons.dart';
import 'main_screen.dart';

class PaymentScreen extends StatefulWidget {
  final models.Transaction transaction;
  final models.Provider provider;
  final String? customerName;
  final int timeoutSeconds;
  final Position? location;

  const PaymentScreen({
    super.key,
    required this.transaction,
    required this.provider,
    this.customerName,
    this.timeoutSeconds = 600,
    this.location,
  });

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

enum _PaymentMethod { wallet, mobileMoney, bankTransfer, checkout }

class _PaymentScreenState extends State<PaymentScreen> with WidgetsBindingObserver {
  bool _loading = false;
  bool _paymentInitiated = false;
  bool _paymentExpired = false;
  String? _checkoutUrl;
  String? _token;
  String? _status;
  AppError? _error;
  String? _fulfillmentError;
  Timer? _pollTimer;
  bool _checkoutOpened = false;
  int _pollAttempts = 0;

  _PaymentMethod _paymentMethod = _PaymentMethod.mobileMoney;
  final _momoController = TextEditingController();
  final _walletPinController = TextEditingController();
  double? _walletBalance;
  bool _awaitingApproval = false;
  bool _awaitingBankTransfer = false;
  Map<String, dynamic>? _bankDetails;
  String? _momoOperator;

  bool get _isTaxProvider =>
      widget.provider.type == 'tax' || widget.provider.code == 'MRA';

  bool get _isPaid =>
      _status == 'success' || _status == 'completed';

  bool get _isRefunded => _status == 'refunded';

  int get _maxPollAttempts {
    final interval = switch (_paymentMethod) {
      _PaymentMethod.wallet => 2,
      _PaymentMethod.mobileMoney => 3,
      _PaymentMethod.bankTransfer => 5,
      _PaymentMethod.checkout => 2,
    };
    return (widget.timeoutSeconds / interval).ceil();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _momoController.text =
        ApiService.normalizeMomoPhone(ApiService.currentUser?.phone);
    if (_isTaxProvider) {
      _paymentMethod = _PaymentMethod.bankTransfer;
    }
    _loadWalletBalance();
  }

  Future<void> _loadWalletBalance() async {
    try {
      final bal = await ApiService.getWalletBalance();
      if (mounted) setState(() => _walletBalance = (bal['balance'] as num?)?.toDouble());
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _pollTimer?.cancel();
    _momoController.dispose();
    _walletPinController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _paymentInitiated && !_isPaid) {
      _syncPayment(silent: true);
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollAttempts = 0;
    final interval = switch (_paymentMethod) {
      _PaymentMethod.wallet => const Duration(seconds: 2),
      _PaymentMethod.mobileMoney => const Duration(seconds: 3),
      _PaymentMethod.bankTransfer => const Duration(seconds: 5),
      _PaymentMethod.checkout => const Duration(seconds: 2),
    };
    _pollTimer = Timer.periodic(interval, (_) {
      if (_isPaid || _paymentExpired || _pollAttempts >= _maxPollAttempts) {
        _pollTimer?.cancel();
        if (mounted &&
            (_awaitingApproval || _awaitingBankTransfer) &&
            !_isPaid &&
            _pollAttempts >= _maxPollAttempts) {
          setState(() {
            _awaitingApproval = false;
            _awaitingBankTransfer = false;
          });
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'No approval received yet. If you approved, tap Refresh status or check History.',
              ),
            ),
          );
        }
        return;
      }
      _syncPayment(silent: true);
    });
  }

  Future<void> _startPayment() async {
    switch (_paymentMethod) {
      case _PaymentMethod.wallet:
        await _startWalletPayment();
      case _PaymentMethod.mobileMoney:
        await _startDirectCharge();
      case _PaymentMethod.bankTransfer:
        await _startBankTransfer();
      case _PaymentMethod.checkout:
        await _startCheckout();
    }
  }

  Future<void> _startWalletPayment() async {
    final pin = _walletPinController.text.trim();
    if (pin.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter your wallet payment PIN (4–6 digits)'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    final amount = widget.transaction.amount;
    final total = amount * 1.04;
    if (_walletBalance != null && _walletBalance! < total) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Insufficient wallet balance. Need MWK ${total.toStringAsFixed(0)}, '
            'have MWK ${_walletBalance!.toStringAsFixed(0)}',
          ),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final result = await ApiService.payFromWallet(
        providerCode: widget.provider.code,
        accountNumber: widget.transaction.accountNumber,
        amount: amount,
        paymentPin: pin,
        customerName: widget.transaction.customerName,
      );

      if (!mounted) return;

      if (result['success'] == true && result['token'] != null) {
        setState(() {
          _loading = false;
          _token = result['token']?.toString();
          _status = 'success';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Payment successful — token ready!'),
            backgroundColor: AppColors.success,
          ),
        );
      } else {
        setState(() {
          _loading = false;
          _error = AppError.fromApiResult(
            result['error']?.toString() ?? result['detail']?.toString(),
            fallback: 'Wallet payment failed',
          );
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e is ApiException ? e.error : AppError.fromException(e);
      });
    }
  }

  Future<void> _startBankTransfer() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final result = await ApiService.initiateBankTransferCharge(
      transactionId: widget.transaction.id,
    );

    if (!mounted) return;

    if (result['success'] == true) {
      final bank = result['bankAccount'] as Map<String, dynamic>?;
      setState(() {
        _loading = false;
        _paymentInitiated = true;
        _awaitingBankTransfer = true;
        _bankDetails = bank;
        _status = result['chargeStatus']?.toString() ?? 'pending';
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result['message']?.toString() ??
                'Transfer the exact amount to the bank account shown',
          ),
          backgroundColor: AppColors.success,
        ),
      );
      _startPolling();
    } else {
      setState(() {
        _loading = false;
        _error = AppError.fromApiResult(result['error']?.toString(), fallback: 'Bank transfer setup failed');
      });
    }
  }

  Future<void> _startDirectCharge() async {
    final mobile = _momoController.text.trim();
    if (!ApiService.isValidMomoPhone(mobile)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid mobile money number, e.g. 0991234567'),
          backgroundColor: AppColors.error,
        ),
      );
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    final result = await ApiService.initiateDirectCharge(
      transactionId: widget.transaction.id,
      mobile: mobile,
    );

    if (!mounted) return;

    if (result['success'] == true) {
      setState(() {
        _loading = false;
        _paymentInitiated = true;
        _awaitingApproval = true;
        _status = result['chargeStatus']?.toString() ?? 'pending';
        _momoOperator = result['operator']?.toString();
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result['message']?.toString() ??
                'Approve the ${_momoOperator ?? 'mobile money'} prompt on your phone',
          ),
          backgroundColor: AppColors.success,
        ),
      );
      _startPolling();
    } else {
      setState(() {
        _loading = false;
        _error = AppError.fromApiResult(result['error']?.toString(), fallback: 'Payment failed');
      });
    }
  }

  Future<void> _startCheckout() async {
    setState(() => _loading = true);

    final result = await ApiService.initiatePayment(widget.transaction.id);

    if (!mounted) return;

    setState(() {
      _loading = false;
      if (result['success'] == true) {
        _paymentInitiated = true;
        _checkoutUrl = result['checkoutUrl'] as String?;
        _status = result['status'] as String? ?? 'pending';
        _token = result['token'] as String?;
        if (_token != null && _token!.isNotEmpty) {
          _status = 'success';
        }
      } else {
        _error = AppError.fromApiResult(result['error']?.toString(), fallback: 'Payment failed');
      }
    });

    if (_isPaid) return;

    if (_checkoutUrl != null && _checkoutUrl!.isNotEmpty) {
      _startPolling();
      WidgetsBinding.instance.addPostFrameCallback((_) => _openPaymentLink(auto: true));
    }
  }

  Future<void> _openPaymentLink({bool auto = false}) async {
    if (_checkoutUrl == null || _checkoutUrl!.isEmpty) return;
    if (auto && _checkoutOpened) return;
    _checkoutOpened = true;

    final uri = Uri.parse(_checkoutUrl!);

    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );

      if (!launched) {
        await launchUrl(uri, mode: LaunchMode.inAppBrowserView);
      }
    } catch (e) {
      if (mounted) {
        final err = AppError.fromException(e);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open the payment page: ${err.message}'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _syncPayment({bool silent = false}) async {
    if (!silent) setState(() => _loading = true);
    _pollAttempts++;

    Map<String, dynamic> result;
    if (_paymentMethod != _PaymentMethod.checkout && _checkoutUrl == null) {
      result = await ApiService.getPaymentStatus(widget.transaction.id);
    } else {
      result = await ApiService.syncPaymentByTransactionId(widget.transaction.id);
    }

    if (result['error'] == null &&
        (result['status'] == 'pending' ||
            result['status'] == 'processing' ||
            result['status'] == 'fulfillment_failed') &&
        _pollAttempts >= 2) {
      final verified = await ApiService.verifyPayment(widget.transaction.id);
      final tx = verified['transaction'] as Map<String, dynamic>?;
      if (tx != null) result = Map<String, dynamic>.from(tx);
    }

    if (result['status'] == 'fulfillment_failed' && _pollAttempts >= 2) {
      final retry = await ApiService.retryPaymentFulfillment(
        widget.transaction.id,
      );
      final tx = retry['transaction'] as Map<String, dynamic>?;
      if (tx != null) {
        result = Map<String, dynamic>.from(tx);
      } else if (retry['refunded'] == true) {
        result = Map<String, dynamic>.from(retry);
      }
    }

    if (!mounted) return;

    final status = result['status']?.toString();
    final token = result['token']?.toString();

    setState(() {
      if (!silent) _loading = false;
      if (status != null) _status = status;
      if (token != null && token.isNotEmpty) _token = token;
      _fulfillmentError = result['fulfillment_error']?.toString();
      final bankAccount = result['bank_account'];
      if (bankAccount is Map<String, dynamic>) {
        _bankDetails = bankAccount;
      }
    });

    if (_isPaid && _token != null && _token!.isNotEmpty) {
      _pollTimer?.cancel();
      if (_awaitingApproval || _awaitingBankTransfer) {
        setState(() {
          _awaitingApproval = false;
          _awaitingBankTransfer = false;
        });
      }
      _showSuccessDialog();
      return;
    }

    if (status == 'failed' || status == 'expired') {
      _pollTimer?.cancel();
      if (!silent) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Payment failed or expired. Please try again.'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }

    if (status == 'refunded' && !silent) {
      _pollTimer?.cancel();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result['message']?.toString() ??
                'Refund initiated to your original payment method',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    }
  }

  Future<void> _requestRefund() async {
    setState(() => _loading = true);
    final result = await ApiService.requestPaymentRefund(widget.transaction.id);
    if (!mounted) return;
    setState(() => _loading = false);

    if (result['success'] == true) {
      final tx = result['transaction'] as Map<String, dynamic>?;
      setState(() {
        _status = tx?['status']?.toString() ?? 'refunded';
        _fulfillmentError = null;
      });
      _pollTimer?.cancel();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result['message']?.toString() ??
                'Refund initiated to your original payment method',
          ),
          backgroundColor: AppColors.success,
        ),
      );
    } else {
      final err = AppError.fromApiResult(result['error']?.toString(), fallback: 'Refund failed');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(err.message),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<void> _checkPaymentStatus() => _syncPayment();

  void _onPaymentExpire() {
    setState(() => _paymentExpired = true);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Payment session expired'),
        backgroundColor: AppColors.error,
      ),
    );
  }

  void _showSuccessDialog() {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.success.withAlpha(26),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle,
                color: AppColors.success,
                size: 64,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Payment Successful!',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            if (_isTaxProvider)
              Text(
                'Your MRA payment has been processed',
                style: TextStyle(
                  fontSize: 14,
                  color: Theme.of(context).brightness == Brightness.dark
                      ? AppColors.textSecondaryDark
                      : AppColors.textSecondaryLight,
                ),
                textAlign: TextAlign.center,
              ),
            const SizedBox(height: 8),
            Text(
              'MWK ${NumberFormat('#,###').format(widget.transaction.amount)}',
              style: AppTypography.mono(
                fontSize: 20,
                fontWeight: FontWeight.w600,
                color: AppColors.primary,
              ),
            ),
            if (_token != null) ...[
              const SizedBox(height: 24),
              FintechTokenDisplay(
                token: _token!,
                label: _isTaxProvider ? 'Receipt Reference' : 'Your Token',
                onCopy: () {
                  Clipboard.setData(ClipboardData(text: _token!));
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        _isTaxProvider ? 'Reference copied!' : 'Token copied!',
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      final url = ApiService.getReceiptUrl(widget.transaction.id);
                      final uri = Uri.parse(url);
                      if (await canLaunchUrl(uri)) {
                        await launchUrl(uri, mode: LaunchMode.externalApplication);
                      } else {
                        if (!context.mounted) return;
                        messenger.showSnackBar(
                          const SnackBar(content: Text('Could not open PDF')),
                        );
                      }
                    },
                    icon: const Icon(Icons.download, size: 18),
                    label: const Text('PDF'),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: () async {
                      final shareText = _isTaxProvider
                          ? 'My ${widget.provider.name} payment reference: $_token\nAmount: MWK ${NumberFormat('#,###').format(widget.transaction.amount)}\nReference: ${widget.transaction.accountNumber}'
                          : 'My ${widget.provider.name} token: $_token\nAmount: MWK ${NumberFormat('#,###').format(widget.transaction.amount)}\nAccount: ${widget.transaction.accountNumber}';
                      Clipboard.setData(ClipboardData(text: shareText));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Details copied for sharing!')),
                      );
                    },
                    icon: const Icon(Icons.share, size: 18),
                    label: const Text('Share'),
                  ),
                ],
              ),
            ],
          ],
        ),
        actions: [
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: () {
                AppNavigation.popToRootAndPush(context, const MainScreen());
              },
              child: const Text('Back to Home'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return FintechFlowScaffold(
      appBar: AppBar(
        title: const Text('Payment'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _error != null && !_paymentInitiated
          ? AppErrorView(
              error: _error!,
              onRetry: _error!.isRetryable ? _startPayment : null,
              secondaryActionLabel: 'Go Back',
              onSecondaryAction: () => Navigator.pop(context),
            )
          : _buildPaymentContent(isDark),
    );
  }

  Widget _buildPaymentContent(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!_paymentExpired && !_isPaid)
            FintechCard(
              padding: const EdgeInsets.all(16),
              child: CountdownTimer(
                key: ValueKey(widget.timeoutSeconds),
                seconds: widget.timeoutSeconds,
                onExpire: _onPaymentExpire,
                label: 'Complete payment in',
              ),
            ),
          if (!_paymentExpired && !_isPaid) const SizedBox(height: 16),

          FintechCard(
            child: Column(
              children: [
                Text(
                  'Payment Summary',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 20),

                _summaryRow('Provider', widget.provider.name, isDark),
                _summaryRow('Account', widget.transaction.accountNumber, isDark),
                if (widget.customerName != null)
                  _summaryRow('Customer', widget.customerName!, isDark),
                if (widget.transaction.packageName != null)
                  _summaryRow('Package', widget.transaction.packageName!, isDark),
                if (widget.location != null)
                  _summaryRow(
                    'Location',
                    '${widget.location!.latitude.toStringAsFixed(4)}, ${widget.location!.longitude.toStringAsFixed(4)}',
                    isDark,
                  ),
                _summaryRow('Reference', widget.transaction.reference ?? widget.transaction.id, isDark),

                const Divider(height: 32),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Total Amount',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    FintechMoneyText(
                      amount: NumberFormat('#,###').format(widget.transaction.amount),
                      fontSize: 24,
                      color: AppColors.primary,
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Payment Expired State
          if (_paymentExpired) ...[
            const FintechBanner(
              type: FintechBannerType.error,
              icon: Icons.error_outline,
              title: 'Session Expired',
              message: 'Payment session expired.\nPlease go back and try again.',
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Go Back'),
            ),
          ]
          // Success State
          else if (_isPaid) ...[
            FintechBanner(
              type: FintechBannerType.success,
              icon: Icons.check_circle,
              title: 'Payment Successful!',
              message: _token != null ? 'Your token is ready below.' : 'Payment completed successfully.',
              child: _token != null
                  ? FintechTokenDisplay(
                      token: _token!,
                      label: _isTaxProvider ? 'Receipt Reference' : 'Your Token',
                      onCopy: () {
                        Clipboard.setData(ClipboardData(text: _token!));
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              _isTaxProvider ? 'Reference copied!' : 'Token copied!',
                            ),
                          ),
                        );
                      },
                    )
                  : null,
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                AppNavigation.popToRootAndPush(context, const MainScreen());
              },
              child: const Text('Back to Home'),
            ),
          ]
          else if (_isRefunded) ...[
            const FintechBanner(
              type: FintechBannerType.success,
              icon: Icons.account_balance_wallet,
              title: 'Payment refunded to your wallet',
              message:
                  'No utility token was issued. Use Wallet to pay again or transfer funds.',
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                AppNavigation.popToRootAndPush(context, const MainScreen());
              },
              child: const Text('Back to Home'),
            ),
          ]
          else if (_status == 'processing' || _status == 'fulfillment_failed') ...[
            FintechBanner(
              type: FintechBannerType.warning,
              icon: Icons.hourglass_top,
              title: _status == 'processing'
                  ? 'Payment confirmed — issuing your token…'
                  : 'Payment received — token delivery failed',
              message: _fulfillmentError ?? 'Tap refresh to check status.',
              child: Column(
                children: [
                  OutlinedButton.icon(
                    onPressed: _loading ? null : _checkPaymentStatus,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Refresh status'),
                  ),
                  if (_status == 'fulfillment_failed') ...[
                    const SizedBox(height: 8),
                    ElevatedButton.icon(
                      onPressed: _loading ? null : _requestRefund,
                      icon: const Icon(Icons.payment),
                      label: const Text('Refund to original payment method'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const ContactSupportButtons(compact: true),
                  ],
                ],
              ),
            ),
          ]
          // Choose payment method (before starting)
          else if (!_paymentInitiated) ...[
            _buildPaymentMethodSelector(isDark),
            const SizedBox(height: 16),
            ElevatedButton.icon(
              onPressed: (_paymentExpired || _loading) ? null : _startPayment,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: AppColors.primary,
              ),
              icon: _loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.payment),
              label: Text(
                _loading ? 'Processing...' : 'Pay Now',
                style: const TextStyle(fontSize: 16),
              ),
            ),
          ]
          else if (_awaitingBankTransfer && _bankDetails != null) ...[
            _buildBankTransferWaitingCard(isDark),
          ]
          // Waiting for mobile money approval on phone
          else if (_awaitingApproval) ...[
            FintechBanner(
              type: FintechBannerType.success,
              icon: Icons.smartphone,
              title: 'Approve the payment on your phone',
              message:
                  'We sent a ${_momoOperator ?? 'mobile money'} request to ${_momoController.text.trim()}.\n'
                  'Enter your mobile money PIN on the prompt — ${_isTaxProvider ? 'your receipt reference appears here once payment clears' : 'your token appears here instantly'}.',
              child: OutlinedButton.icon(
                onPressed: _loading ? null : _checkPaymentStatus,
                icon: const Icon(Icons.refresh),
                label: const Text('Refresh status'),
              ),
            ),
          ]
          // Checkout redirect flow
          else ...[
            ElevatedButton.icon(
              onPressed: _paymentExpired ? null : _openPaymentLink,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
                backgroundColor: AppColors.success,
              ),
              icon: const Icon(Icons.payment),
              label: const Text(
                'Pay with PayChangu',
                style: TextStyle(fontSize: 16),
              ),
            ),
            const SizedBox(height: 12),

            OutlinedButton.icon(
              onPressed: _loading ? null : _checkPaymentStatus,
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 16),
              ),
              icon: _loading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
              label: Text(_loading ? 'Checking...' : 'Check Payment Status'),
            ),
            const SizedBox(height: 24),

            FintechBanner(
              type: FintechBannerType.info,
              icon: Icons.info_outline,
              title: 'Payment Instructions',
              message: 'Follow these steps to complete your payment.',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _instructionStep('1', 'Tap "Pay with PayChangu" to open the payment page'),
                  _instructionStep('2', 'Complete your payment using Mobile Money or Card'),
                  _instructionStep('3', 'Return to this app — your token loads automatically'),
                  _instructionStep('4', 'Or tap "Check Payment Status" if the token is not shown yet'),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPaymentMethodSelector(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Payment Method',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: isDark
                    ? AppColors.textSecondaryDark
                    : AppColors.textSecondaryLight,
              ),
        ),
        const SizedBox(height: 12),
        FintechSelectTile(
          selected: _paymentMethod == _PaymentMethod.wallet,
          icon: Icons.account_balance_wallet,
          title: 'Pay from Wallet',
          subtitle: _walletBalance != null
              ? 'Balance: MWK ${_walletBalance!.toStringAsFixed(0)} — instant token'
              : 'Pay from your SmartPay wallet balance',
          color: AppColors.warning,
          onTap: () => setState(() => _paymentMethod = _PaymentMethod.wallet),
        ),
        const SizedBox(height: 8),
        FintechSelectTile(
          selected: _paymentMethod == _PaymentMethod.mobileMoney,
          icon: Icons.smartphone,
          title: 'Mobile Money',
          subtitle: 'Airtel / TNM — approve on your phone, instant token',
          color: AppColors.success,
          onTap: () => setState(() => _paymentMethod = _PaymentMethod.mobileMoney),
        ),
        const SizedBox(height: 8),
        FintechSelectTile(
          selected: _paymentMethod == _PaymentMethod.bankTransfer,
          icon: Icons.account_balance,
          title: 'Bank Transfer',
          subtitle: 'Instant transfer to generated account — best for MRA tax',
          color: Colors.deepPurple,
          onTap: () => setState(() => _paymentMethod = _PaymentMethod.bankTransfer),
        ),
        const SizedBox(height: 8),
        FintechSelectTile(
          selected: _paymentMethod == _PaymentMethod.checkout,
          icon: Icons.credit_card,
          title: 'Card / Other',
          subtitle: 'PayChangu checkout (card, bank, mobile money)',
          color: AppColors.primary,
          onTap: () => setState(() => _paymentMethod = _PaymentMethod.checkout),
        ),
        if (_isTaxProvider && _paymentMethod != _PaymentMethod.bankTransfer)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'MRA tax payments work best via Bank Transfer.',
              style: TextStyle(fontSize: 12, color: Colors.deepPurple.shade300),
            ),
          ),
        if (_paymentMethod == _PaymentMethod.wallet) ...[
          const SizedBox(height: 16),
          TextField(
            controller: _walletPinController,
            keyboardType: TextInputType.number,
            obscureText: true,
            maxLength: 6,
            decoration: const InputDecoration(
              labelText: 'Wallet Payment PIN',
              hintText: '4–6 digit PIN',
              prefixIcon: Icon(Icons.lock_outline),
            ),
          ),
        ],
        if (_paymentMethod == _PaymentMethod.mobileMoney) ...[
          const SizedBox(height: 16),
          TextField(
            controller: _momoController,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'Mobile Money Number',
              hintText: 'e.g. 0991234567 (Airtel) or 0881234567 (TNM)',
              prefixIcon: Icon(Icons.phone_android),
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildBankTransferWaitingCard(bool isDark) {
    final bank = _bankDetails!;
    final amount = bank['amount'];
    return FintechBanner(
      type: FintechBannerType.info,
      icon: Icons.account_balance,
      title: 'Complete the bank transfer',
      message:
          'Use Instant Transfer in your bank app and send the exact amount below.',
      child: Column(
        children: [
          FintechCard(
            child: Column(
              children: [
                _bankDetailRow('Bank', bank['bank_name']?.toString() ?? '—'),
                _bankDetailRow('Account name', bank['account_name']?.toString() ?? '—'),
                _bankDetailRow(
                  'Account number',
                  bank['account_number']?.toString() ?? '—',
                  copyable: true,
                ),
                const Divider(height: 24),
                _bankDetailRow(
                  'Amount',
                  amount != null
                      ? NumberFormat('#,###').format(
                          int.tryParse(amount.toString()) ?? amount,
                        )
                      : '—',
                  copyable: true,
                  bold: true,
                  isMoney: true,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _loading ? null : _checkPaymentStatus,
            icon: const Icon(Icons.refresh),
            label: const Text('Refresh status'),
          ),
        ],
      ),
    );
  }

  Widget _bankDetailRow(
    String label,
    String value, {
    bool copyable = false,
    bool bold = false,
    bool isMoney = false,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(label, style: const TextStyle(fontSize: 13)),
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Flexible(
                  child: isMoney
                      ? FintechMoneyText(
                          amount: value,
                          fontSize: bold ? 16 : 14,
                        )
                      : Text(
                          value,
                          textAlign: TextAlign.right,
                          style: copyable
                              ? AppTypography.mono(
                                  fontWeight: bold ? FontWeight.bold : FontWeight.w500,
                                )
                              : TextStyle(
                                  fontWeight: bold ? FontWeight.bold : FontWeight.w500,
                                ),
                        ),
                ),
                if (copyable) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    icon: const Icon(Icons.copy, size: 18),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: value.replaceAll(',', '')));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text('$label copied')),
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value, bool isDark) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontWeight: FontWeight.w500),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  Widget _instructionStep(String number, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 24,
            height: 24,
            margin: const EdgeInsets.only(right: 12),
            decoration: BoxDecoration(
              color: AppColors.info.withAlpha(51),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                number,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.info,
                  fontSize: 12,
                ),
              ),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }
}
