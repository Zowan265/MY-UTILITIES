import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/app_theme.dart';
import '../../services/notification_service.dart';
import '../../services/payment_rate_limiter.dart';

/// A unified payment confirmation screen.
/// Pass [paymentData] map with keys: service, category, amount, accountRef, accountLabel, serviceIcon, serviceColor
class PaymentScreen extends StatefulWidget {
  final Map<String, dynamic> paymentData;
  final Future<Map<String, dynamic>> Function() onConfirm;

  const PaymentScreen({
    super.key,
    required this.paymentData,
    required this.onConfirm,
  });

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  bool _isProcessing = false;
  String? _selectedPaymentMethod;

  static const List<Map<String, dynamic>> _paymentMethods = [
    {
      'id': 'wallet',
      'label': 'SmartPay Wallet',
      'subtitle': 'Pay from your wallet balance',
      'icon': Icons.account_balance_wallet_outlined,
    },
    {
      'id': 'airtel_money',
      'label': 'Airtel Money',
      'subtitle': 'Pay via Airtel Money',
      'icon': Icons.phone_android_rounded,
    },
    {
      'id': 'tnm_mpamba',
      'label': 'TNM Mpamba',
      'subtitle': 'Pay via TNM Mpamba',
      'icon': Icons.smartphone_rounded,
    },
    {
      'id': 'bank_transfer',
      'label': 'Bank Transfer',
      'subtitle': 'Pay via bank account',
      'icon': Icons.account_balance_rounded,
    },
  ];

  String get _service => widget.paymentData['service'] as String? ?? '';
  String get _category => widget.paymentData['category'] as String? ?? '';
  double get _amount => (widget.paymentData['amount'] as num?)?.toDouble() ?? 0;
  String get _accountRef => widget.paymentData['accountRef'] as String? ?? '';
  String get _accountLabel =>
      widget.paymentData['accountLabel'] as String? ?? 'Account';
  IconData get _serviceIcon =>
      widget.paymentData['serviceIcon'] as IconData? ?? Icons.payment_rounded;
  Color get _serviceColor =>
      widget.paymentData['serviceColor'] as Color? ?? AppTheme.primary;

  Future<void> _handlePay() async {
    if (_selectedPaymentMethod == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Please select a payment method to continue'),
          backgroundColor: AppTheme.warning,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      );
      return;
    }
    // Rate limit check before showing PIN dialog
    final rateLimitError = await PaymentRateLimiter.instance.checkLimit(
      _accountRef,
    );
    if (rateLimitError != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.timer_outlined, color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(rateLimitError)),
            ],
          ),
          backgroundColor: AppTheme.warning,
          duration: const Duration(seconds: 4),
        ),
      );
      return;
    }

    final pinVerified =
        await showDialog<bool>(
          context: context,
          barrierDismissible: false,
          builder: (context) => _PaymentPinDialog(),
        ) ??
        false;
    if (!pinVerified || !mounted) return;

    setState(() => _isProcessing = true);
    try {
      final result = await widget.onConfirm();
      if (!mounted) return;

      // Record successful payment for rate limiting
      await PaymentRateLimiter.instance.recordPayment(_accountRef);

      setState(() => _isProcessing = false);

      await NotificationService.instance.notifyTransaction(
        service: _service,
        category: _category,
        amount: _amount,
        accountRef: _accountRef,
        token: result['token'] as String?,
      );

      _showSuccessSheet(result);
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Payment failed: $e'),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    }
  }

  void _showSuccessSheet(Map<String, dynamic> result) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      isDismissible: false,
      builder: (_) => _PaymentSuccessSheet(
        service: _service,
        amount: _amount,
        accountRef: _accountRef,
        token: result['token'] as String?,
        onDone: () {
          Navigator.of(context).pop(); // close sheet
          Navigator.of(context).pop(true); // close payment screen
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(false),
        ),
        title: Text(
          'Payment Summary',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1A1A1A),
          ),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  children: [
                    _buildServiceBadge(),
                    const SizedBox(height: 24),
                    _buildAmountCard(),
                    const SizedBox(height: 20),
                    _buildDetailsCard(),
                    const SizedBox(height: 20),
                    _buildPaymentMethodSelector(),
                    const SizedBox(height: 20),
                    _buildPinNote(),
                  ],
                ),
              ),
            ),
            _buildPayButton(),
          ],
        ),
      ),
    );
  }

  Widget _buildServiceBadge() {
    return Column(
      children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(
            color: _serviceColor.withAlpha(26),
            shape: BoxShape.circle,
            border: Border.all(color: _serviceColor.withAlpha(51), width: 2),
          ),
          child: Icon(_serviceIcon, color: _serviceColor, size: 34),
        ),
        const SizedBox(height: 12),
        Text(
          _service,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1A1A1A),
          ),
        ),
        const SizedBox(height: 4),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFFF0F4F0),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Text(
            _category.toUpperCase(),
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: AppTheme.primary,
              letterSpacing: 0.8,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAmountCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF226D64), Color(0xFF99E1D9)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppTheme.primary.withAlpha(60),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Text(
            'Amount to Pay',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: Colors.white.withAlpha(178),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'MWK ${_amount.toStringAsFixed(2).replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')}',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDetailsCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE0E0E0)),
      ),
      child: Column(
        children: [
          _buildDetailRow(
            label: _accountLabel,
            value: _accountRef,
            icon: Icons.account_circle_outlined,
            isFirst: true,
          ),
          _buildDetailRow(
            label: 'Service',
            value: _service,
            icon: _serviceIcon,
          ),
          _buildDetailRow(
            label: 'Category',
            value: _category[0].toUpperCase() + _category.substring(1),
            icon: Icons.category_outlined,
          ),
          _buildDetailRow(
            label: 'Category',
            value: _category[0].toUpperCase() + _category.substring(1),
            icon: Icons.category_outlined,
            isLast: true,
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow({
    required String label,
    required String value,
    required IconData icon,
    bool isFirst = false,
    bool isLast = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: Color(0xFFF0F0F0))),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppTheme.textMuted),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color: AppTheme.textMuted,
              ),
            ),
          ),
          Text(
            value,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF1A1A1A),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPaymentMethodSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Payment Method',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF1A1A1A),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '(required)',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: AppTheme.error,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        ..._paymentMethods.map((method) {
          final isSelected = _selectedPaymentMethod == method['id'];
          return GestureDetector(
            onTap: () =>
                setState(() => _selectedPaymentMethod = method['id'] as String),
            child: Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: isSelected
                    ? AppTheme.primary.withAlpha(10)
                    : Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected
                      ? AppTheme.primary
                      : const Color(0xFFE0E0E0),
                  width: isSelected ? 2 : 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppTheme.primary.withAlpha(20)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      method['icon'] as IconData,
                      size: 18,
                      color: isSelected ? AppTheme.primary : AppTheme.textMuted,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          method['label'] as String,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF1A1A1A),
                          ),
                        ),
                        Text(
                          method['subtitle'] as String,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (isSelected)
                    const Icon(
                      Icons.check_circle_rounded,
                      color: AppTheme.primary,
                      size: 20,
                    )
                  else
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFD0D0D0),
                          width: 2,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildPinNote() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F4F0),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.primaryContainer),
      ),
      child: Row(
        children: [
          const Icon(Icons.shield_outlined, size: 18, color: AppTheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'You will be asked to enter your 4-digit payment PIN to confirm this transaction.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: AppTheme.primary,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPayButton() {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: Color(0xFFF0F0F0))),
      ),
      child: SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: _isProcessing ? null : _handlePay,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primary,
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
          child: _isProcessing
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.lock_rounded, size: 18),
                    const SizedBox(width: 8),
                    Text(
                      'Pay MWK ${_amount.toStringAsFixed(0)}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}

class _PaymentSuccessSheet extends StatelessWidget {
  final String service;
  final double amount;
  final String accountRef;
  final String? token;
  final VoidCallback onDone;

  const _PaymentSuccessSheet({
    required this.service,
    required this.amount,
    required this.accountRef,
    this.token,
    required this.onDone,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 40),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: const Color(0xFFE0E0E0),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(height: 28),
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppTheme.success.withAlpha(26),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.check_circle_rounded,
              color: AppTheme.success,
              size: 40,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Payment Successful!',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1A1A1A),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'MWK ${amount.toStringAsFixed(2)} paid to $service',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              color: AppTheme.textMuted,
            ),
            textAlign: TextAlign.center,
          ),
          if (token != null) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFF0F4F0),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.primaryContainer),
              ),
              child: Column(
                children: [
                  Text(
                    'Token',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: AppTheme.textMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    token!,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.primary,
                      letterSpacing: 2,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: onDone,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: Text(
                'Done',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// Define the _PaymentPinDialog widget here
class _PaymentPinDialog extends StatefulWidget {
  @override
  _PaymentPinDialogState createState() => _PaymentPinDialogState();
}

class _PaymentPinDialogState extends State<_PaymentPinDialog> {
  final TextEditingController _pinController = TextEditingController();
  int _attempts = 0;

  Future<bool> _verifyPin() async {
    // Simulate a network request
    await Future.delayed(const Duration(seconds: 1));
    final enteredPin = _pinController.text;
    final correctPin = '1234'; // Replace with your actual PIN logic

    if (enteredPin == correctPin) {
      return true;
    } else {
      _attempts++;
      if (_attempts >= 3) {
        // Too many attempts, lock the app or show a message
        return false;
      }
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Enter Payment PIN'),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _pinController,
              obscureText: true,
              decoration: InputDecoration(
                hintText: 'Enter 4-digit PIN',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Attempts remaining: ${3 - _attempts}',
              style: TextStyle(color: _attempts >= 3 ? Colors.red : null),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            Navigator.of(context).pop(false);
          },
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          onPressed: () async {
            final verified = await _verifyPin();
            if (verified) {
              Navigator.of(context).pop(true);
            }
          },
          child: const Text('Pay'),
        ),
      ],
    );
  }
}
