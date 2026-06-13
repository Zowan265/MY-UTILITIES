import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../services/api_service.dart';
import '../services/payment_status_service.dart';
import '../models/models.dart' as models;
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import '../widgets/countdown_timer.dart';
import 'main_screen.dart';

class PaymentScreen extends StatefulWidget {
  static const routeName = '/payment';

  final models.Transaction transaction;
  final models.Provider provider;
  final String? customerName;
  final int timeoutSeconds;
  final Position? location;
  final Map<String, dynamic>? checkoutPreview;
  final bool isOrgBulkPayment;
  final int? orgBulkMeterCount;

  const PaymentScreen({
    super.key,
    required this.transaction,
    required this.provider,
    this.customerName,
    this.timeoutSeconds = 120,
    this.location,
    this.checkoutPreview,
    this.isOrgBulkPayment = false,
    this.orgBulkMeterCount,
  });

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> with WidgetsBindingObserver {
  bool _loading = false;
  bool _paymentInitiated = false;
  bool _paymentExpired = false;
  String? _checkoutUrl;
  String? _token;
  List<Map<String, dynamic>> _bulkTokens = [];
  String? _status;
  String? _error;
  String? _fulfillmentError;
  PaymentStatusPoller? _poller;
  bool _checkoutOpened = false;
  bool _syncing = false;
  bool _pollExhausted = false;

  bool get _isPaid =>
      _status == 'success' || _status == 'completed';

  bool get _hasDelivery =>
      (_token != null && _token!.isNotEmpty) || _bulkTokens.isNotEmpty;

  double get _creditRepayment =>
      (widget.checkoutPreview?['credit_repayment'] as num?)?.toDouble() ??
      widget.transaction.creditRepayment ??
      0;

  double get _platformFee =>
      (widget.checkoutPreview?['fee'] as num?)?.toDouble() ??
      widget.transaction.fee ??
      widget.transaction.amount * 0.04;

  double get _checkoutTotal =>
      (widget.checkoutPreview?['total'] as num?)?.toDouble() ??
      widget.transaction.checkoutTotal;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _initiatePayment();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _poller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        _paymentInitiated &&
        !_isPaid &&
        !_paymentExpired) {
      _poller?.syncNow();
    }
  }

  void _startPolling() {
    _poller?.dispose();
    _pollExhausted = false;
    _poller = PaymentStatusPoller(
      transactionId: widget.transaction.id,
      onUpdate: _applySnapshot,
      onTerminal: _onPollTerminal,
    )..start();
  }

  void _applySnapshot(PaymentStatusSnapshot snapshot) {
    if (!mounted) return;
    setState(() {
      _syncing = !snapshot.isTerminal &&
          snapshot.phase != PaymentSyncPhase.stalled;
      if (snapshot.status != null) _status = snapshot.status;
      if (snapshot.token != null && snapshot.token!.isNotEmpty) {
        _token = snapshot.token;
        _status = 'success';
      }
      if (snapshot.bulkTokens != null && snapshot.bulkTokens!.isNotEmpty) {
        _bulkTokens = snapshot.bulkTokens!
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _status = 'success';
      }
      _fulfillmentError = snapshot.fulfillmentError;
      _pollExhausted = snapshot.phase == PaymentSyncPhase.stalled;
    });
  }

  void _onPollTerminal(PaymentStatusSnapshot snapshot) {
    _applySnapshot(snapshot);
    if (snapshot.isPaid) {
      _showSuccessDialog();
      return;
    }
    if (snapshot.phase == PaymentSyncPhase.failed && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Payment failed or expired. Please try again.'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<void> _initiatePayment() async {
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
        _error = result['error'] as String? ?? 'Payment failed';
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
      var launched = await launchUrl(
        uri,
        mode: LaunchMode.inAppBrowserView,
      );

      if (!launched) {
        launched = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open payment link: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Future<void> _checkPaymentStatus() async {
    setState(() => _loading = true);
    await _poller?.syncNow();
    if (!mounted) return;
    setState(() => _loading = false);
    if (_isPaid && _hasDelivery) {
      _showSuccessDialog();
    }
  }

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
            Text(
              'MWK ${NumberFormat('#,###').format(widget.transaction.amount)}',
              style: const TextStyle(
                fontSize: 20,
                color: AppColors.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (_token != null && _token!.isNotEmpty) ...[
              const SizedBox(height: 24),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.success.withAlpha(26),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.success.withAlpha(51)),
                ),
                child: Column(
                  children: [
                    const Text(
                      'Your Token',
                      style: TextStyle(
                        fontSize: 14,
                        color: AppColors.success,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _token!,
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'monospace',
                        letterSpacing: 2,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        TextButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: _token!));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Token copied!')),
                            );
                          },
                          icon: const Icon(Icons.copy, size: 18),
                          label: const Text('Copy'),
                        ),
                        const SizedBox(width: 8),
                        TextButton.icon(
                          onPressed: () async {
                            final messenger = ScaffoldMessenger.of(context);
                            final url = ApiService.getReceiptUrl(widget.transaction.id);
                            final uri = Uri.parse(url);
                            if (await canLaunchUrl(uri)) {
                              await launchUrl(uri, mode: LaunchMode.externalApplication);
                            } else {
                              if (!mounted) return;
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
                            final shareText = 'My ${widget.provider.name} token: $_token\nAmount: MWK ${NumberFormat('#,###').format(widget.transaction.amount)}\nAccount: ${widget.transaction.accountNumber}';
                            Clipboard.setData(ClipboardData(text: shareText));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Token details copied for sharing!')),
                            );
                          },
                          icon: const Icon(Icons.share, size: 18),
                          label: const Text('Share'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
            if (_bulkTokens.isNotEmpty) ...[
              const SizedBox(height: 24),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Tokens issued (${_bulkTokens.length})',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              const SizedBox(height: 8),
              ..._bulkTokens.map((entry) {
                final meter = entry['meter_number']?.toString() ?? '';
                final token = entry['token']?.toString() ?? '';
                return Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.success.withAlpha(26),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.success.withAlpha(51)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(meter, style: const TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(height: 4),
                      SelectableText(
                        token,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                );
              }),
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Payment'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: _loading && !_paymentInitiated
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _buildErrorState(isDark)
              : _buildPaymentContent(isDark),
    );
  }

  Widget _buildErrorState(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.error.withAlpha(26),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.error_outline,
                color: AppColors.error,
                size: 64,
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'Payment Error',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _error!,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Go Back'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentContent(bool isDark) {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Countdown Timer
          if (!_paymentExpired && !_isPaid)
            Container(
              padding: const EdgeInsets.all(16),
              margin: const EdgeInsets.only(bottom: 16),
              decoration: BoxDecoration(
                color: isDark ? AppColors.cardDark : AppColors.cardLight,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isDark ? AppColors.borderDark : AppColors.borderLight,
                ),
              ),
              child: CountdownTimer(
                key: ValueKey(widget.timeoutSeconds),
                seconds: widget.timeoutSeconds,
                onExpire: _onPaymentExpire,
                label: 'Complete payment in',
              ),
            ),

          // Payment Summary
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: isDark ? AppColors.cardDark : AppColors.cardLight,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isDark ? AppColors.borderDark : AppColors.borderLight,
              ),
            ),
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

                _summaryRow(
                  'Utility amount',
                  'MWK ${NumberFormat('#,###').format(widget.transaction.amount)}',
                  isDark,
                ),
                if (_creditRepayment > 0)
                  _summaryRow(
                    'Credit repayment',
                    'MWK ${NumberFormat('#,###').format(_creditRepayment)}',
                    isDark,
                    valueColor: Colors.orange,
                  ),
                if (_platformFee > 0)
                  _summaryRow(
                    'Platform fee (4%)',
                    'MWK ${NumberFormat('#,###').format(_platformFee)}',
                    isDark,
                    valueColor: AppColors.warning,
                  ),

                const Divider(height: 24),

                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Total to pay',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      'MWK ${NumberFormat('#,###').format(_checkoutTotal)}',
                      style: const TextStyle(
                        fontSize: 24,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                if (_creditRepayment > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Credit is repaid first; MWK ${NumberFormat('#,###').format(widget.transaction.amount)} goes to ${widget.provider.code}.',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Payment Expired State
          if (_paymentExpired) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.error.withAlpha(26),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.error.withAlpha(51)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.error_outline, color: AppColors.error),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Payment session expired.\nPlease go back and try again.',
                      style: TextStyle(color: AppColors.error),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Go Back'),
            ),
          ]
          // Success State
          else if (_isPaid) ...[
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.success.withAlpha(26),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.success.withAlpha(51)),
              ),
              child: Column(
                children: [
                  const Icon(Icons.check_circle, color: AppColors.success, size: 48),
                  const SizedBox(height: 12),
                  const Text(
                    'Payment Successful!',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.success,
                    ),
                  ),
                  if (_token != null) ...[
                    const SizedBox(height: 16),
                    const Text('Your Token:'),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            _token!,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                              fontFamily: 'monospace',
                              letterSpacing: 2,
                            ),
                          ),
                          const SizedBox(width: 12),
                          IconButton(
                            icon: const Icon(Icons.copy),
                            onPressed: () {
                              Clipboard.setData(ClipboardData(text: _token!));
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Token copied!')),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: () {
                AppNavigation.popToRootAndPush(context, const MainScreen());
              },
              child: const Text('Back to Home'),
            ),
          ]
          else if (_status == 'processing' ||
              _status == 'fulfillment_failed' ||
              _pollExhausted) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.warning.withAlpha(26),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  if (_syncing)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: CircularProgressIndicator(),
                    )
                  else
                    const Icon(Icons.hourglass_top, color: AppColors.warning),
                  const SizedBox(height: 8),
                  Text(
                    _pollExhausted
                        ? 'Token delivery in progress'
                        : _status == 'processing'
                            ? 'Payment confirmed — issuing your token…'
                            : 'Payment received — retrying token delivery…',
                    textAlign: TextAlign.center,
                  ),
                  if (_fulfillmentError != null || _pollExhausted) ...[
                    const SizedBox(height: 8),
                    Text(
                      _fulfillmentError ?? PaymentStatusSnapshot.stalledMessage,
                      style: const TextStyle(fontSize: 12),
                      textAlign: TextAlign.center,
                    ),
                  ],
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: (_loading || _syncing) ? null : _checkPaymentStatus,
                    icon: const Icon(Icons.refresh),
                    label: const Text('Refresh status'),
                  ),
                ],
              ),
            ),
          ]
          // Payment Actions
          else ...[
            // Pay with PayChangu Button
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

            if (_syncing) ...[
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  SizedBox(width: 10),
                  Text('Checking payment status…'),
                ],
              ),
              const SizedBox(height: 12),
            ],

            // Check Status Button
            OutlinedButton.icon(
              onPressed: (_loading || _syncing) ? null : _checkPaymentStatus,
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

            // Payment Instructions
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.info.withAlpha(26),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.info.withAlpha(51)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.info_outline, color: AppColors.info),
                      SizedBox(width: 8),
                      Text(
                        'Payment Instructions',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.info,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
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

  Widget _summaryRow(String label, String value, bool isDark, {Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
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
              style: TextStyle(
                fontWeight: FontWeight.w500,
                color: valueColor,
              ),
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
