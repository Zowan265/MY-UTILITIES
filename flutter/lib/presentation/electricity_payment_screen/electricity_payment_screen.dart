import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../theme/app_theme.dart';
import './widgets/preset_amounts_widget.dart';
import './widgets/saved_meters_widget.dart';
import './widgets/token_confirmation_dialog.dart';
import '../payment_screen/payment_screen.dart';

class ElectricityPaymentScreen extends StatefulWidget {
  const ElectricityPaymentScreen({super.key});

  @override
  State<ElectricityPaymentScreen> createState() =>
      _ElectricityPaymentScreenState();
}

class _ElectricityPaymentScreenState extends State<ElectricityPaymentScreen> {
  final _formKey = GlobalKey<FormState>();
  final _meterController = TextEditingController();
  final _customAmountController = TextEditingController();
  double? _selectedPresetAmount;
  bool _isLoading = false;
  bool _hasError = false;
  String? _errorMessage;

  final List<Map<String, dynamic>> _savedMeters = [
    {'name': 'Home Meter', 'number': '12345678', 'type': 'ESCOM'},
    {'name': 'Office Meter', 'number': '87654321', 'type': 'ESCOM'},
  ];

  @override
  void dispose() {
    _meterController.dispose();
    _customAmountController.dispose();
    super.dispose();
  }

  double get _effectiveAmount {
    if (_selectedPresetAmount != null) return _selectedPresetAmount!;
    return double.tryParse(_customAmountController.text.replaceAll(',', '')) ??
        0;
  }

  Future<void> _handleBuyToken() async {
    if (!_formKey.currentState!.validate()) return;
    if (_effectiveAmount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter or select an amount')),
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _hasError = false;
      _errorMessage = null;
    });

    try {
      final result = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (_) => PaymentScreen(
            paymentData: {
              'service': 'ESCOM Prepaid Token',
              'category': 'electricity',
              'amount': _effectiveAmount,
              'accountRef': _meterController.text,
              'accountLabel': 'Meter Number',
              'serviceIcon': Icons.bolt_rounded,
              'serviceColor': const Color(0xFFF59E0B),
            },
            onConfirm: () async {
              await Future.delayed(const Duration(milliseconds: 1200));
              const token = '1234-5678-9012-3456-7890';
              return {'token': token};
            },
          ),
        ),
      );

      if (mounted) setState(() => _isLoading = false);

      if (result == true && mounted) {
        const token = '1234-5678-9012-3456-7890';
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => TokenConfirmationDialog(
            meterNumber: _meterController.text,
            amount: _effectiveAmount,
            token: token,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = true;
          _errorMessage = 'Payment failed. Please try again.';
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.error_outline, color: Colors.white, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text('Payment failed: ${e.toString()}')),
              ],
            ),
            backgroundColor: AppTheme.error,
            action: SnackBarAction(
              label: 'Retry',
              textColor: Colors.white,
              onPressed: _handleBuyToken,
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        scrolledUnderElevation: 1,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Buy Electricity',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1A1A1A),
          ),
        ),
        centerTitle: false,
        actions: _hasError
            ? [
                IconButton(
                  icon: const Icon(Icons.refresh_rounded),
                  tooltip: 'Retry',
                  onPressed: () => setState(() {
                    _hasError = false;
                    _errorMessage = null;
                  }),
                ),
              ]
            : null,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (_hasError)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppTheme.error.withAlpha(20),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.error.withAlpha(60)),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline,
                            color: AppTheme.error,
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage ?? 'Something went wrong.',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                color: AppTheme.error,
                              ),
                            ),
                          ),
                          TextButton(
                            onPressed: () => setState(() {
                              _hasError = false;
                              _errorMessage = null;
                            }),
                            child: Text(
                              'Dismiss',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                color: AppTheme.error,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                _buildServiceHeader(),
                const SizedBox(height: 24),
                SavedMetersWidget(
                  meters: _savedMeters,
                  onMeterSelected: (meter) {
                    setState(
                      () => _meterController.text = meter['number'] as String,
                    );
                  },
                ),
                const SizedBox(height: 20),
                _buildMeterInput(),
                const SizedBox(height: 24),
                _buildAmountSection(),
                const SizedBox(height: 32),
                _buildSummaryCard(),
                const SizedBox(height: 24),
                _buildBuyButton(),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildServiceHeader() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFFFFFBEB), Color(0xFFFEF3C7)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFFDE68A)),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: const Color(0xFFF59E0B).withAlpha(38),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.bolt_rounded,
              color: Color(0xFFF59E0B),
              size: 26,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'ESCOM Prepaid Token',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF1A1A1A),
                  ),
                ),
                Text(
                  'Electricity Supply Corporation of Malawi',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    color: AppTheme.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMeterInput() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Meter Number',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF1A1A1A),
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _meterController,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            hintText: 'Enter meter number',
            prefixIcon: const Icon(Icons.electric_meter_outlined, size: 20),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppTheme.primary, width: 2),
            ),
            helperText: 'Enter your ESCOM prepaid meter number',
          ),
          validator: (v) {
            if (v == null || v.isEmpty) return 'Meter number is required';
            if (v.length < 6) return 'Enter a valid meter number';
            return null;
          },
        ),
      ],
    );
  }

  Widget _buildAmountSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select Amount (MWK)',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF1A1A1A),
          ),
        ),
        const SizedBox(height: 12),
        PresetAmountsWidget(
          selectedAmount: _selectedPresetAmount,
          onAmountSelected: (amount) {
            setState(() {
              _selectedPresetAmount = amount;
              _customAmountController.clear();
            });
          },
        ),
        const SizedBox(height: 16),
        Text(
          'Or enter custom amount',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color: AppTheme.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _customAmountController,
          keyboardType: TextInputType.number,
          onChanged: (_) => setState(() => _selectedPresetAmount = null),
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            hintText: '0.00',
            prefixText: 'MWK  ',
            prefixStyle: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w600,
              color: const Color(0xFF424242),
            ),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFE0E0E0)),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppTheme.primary, width: 2),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryCard() {
    final amount = _effectiveAmount;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(13),
            blurRadius: 12,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          _summaryRow(
            'Meter Number',
            _meterController.text.isEmpty ? '—' : _meterController.text,
          ),
          const SizedBox(height: 8),
          _summaryRow(
            'Amount',
            amount > 0 ? 'MWK ${_formatAmount(amount)}' : '—',
          ),
          const SizedBox(height: 8),
          _summaryRow('Service Fee', 'MWK 0.00'),
          const Divider(height: 20),
          _summaryRow(
            'Total',
            amount > 0 ? 'MWK ${_formatAmount(amount)}' : '—',
            isTotal: true,
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value, {bool isTotal = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: isTotal ? 14 : 13,
            fontWeight: isTotal ? FontWeight.w700 : FontWeight.w400,
            color: isTotal ? const Color(0xFF1A1A1A) : AppTheme.textSecondary,
          ),
        ),
        Text(
          value,
          style: GoogleFonts.plusJakartaSans(
            fontSize: isTotal ? 14 : 13,
            fontWeight: isTotal ? FontWeight.w700 : FontWeight.w500,
            color: isTotal ? AppTheme.primary : const Color(0xFF1A1A1A),
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }

  Widget _buildBuyButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: _isLoading ? null : _handleBuyToken,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppTheme.primary,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: _isLoading
            ? const SizedBox(
                height: 20,
                width: 20,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
            : Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.bolt_rounded, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Buy Token',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  String _formatAmount(double amount) {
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
}
