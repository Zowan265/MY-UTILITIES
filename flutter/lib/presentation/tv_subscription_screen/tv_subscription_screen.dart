import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../theme/app_theme.dart';
import './widgets/package_selector_widget.dart';
import './widgets/tv_confirmation_dialog.dart';
import '../payment_screen/payment_screen.dart';

class TvSubscriptionScreen extends StatefulWidget {
  const TvSubscriptionScreen({super.key});

  @override
  State<TvSubscriptionScreen> createState() => _TvSubscriptionScreenState();
}

class _TvSubscriptionScreenState extends State<TvSubscriptionScreen> {
  final _formKey = GlobalKey<FormState>();
  final _smartcardController = TextEditingController();
  String _selectedProvider = 'DStv';
  String? _selectedPackage;
  bool _isLoading = false;
  bool _hasError = false;
  String? _errorMessage;

  static const Map<String, List<Map<String, dynamic>>> _packages = {
    'DStv': [
      {'name': 'Access', 'price': 4500.0, 'channels': '60+ channels'},
      {'name': 'Family', 'price': 7500.0, 'channels': '100+ channels'},
      {'name': 'Compact', 'price': 12500.0, 'channels': '130+ channels'},
      {'name': 'Compact Plus', 'price': 18500.0, 'channels': '160+ channels'},
      {'name': 'Premium', 'price': 32000.0, 'channels': '200+ channels'},
    ],
    'GOtv': [
      {'name': 'Lite', 'price': 1500.0, 'channels': '15+ channels'},
      {'name': 'Value', 'price': 2500.0, 'channels': '30+ channels'},
      {'name': 'Jolli', 'price': 4000.0, 'channels': '50+ channels'},
      {'name': 'Max', 'price': 6500.0, 'channels': '70+ channels'},
      {'name': 'Supa', 'price': 9500.0, 'channels': '95+ channels'},
    ],
  };

  double get _selectedAmount {
    if (_selectedPackage == null) return 0;
    final pkgs = _packages[_selectedProvider] ?? [];
    final pkg = pkgs.firstWhere(
      (p) => p['name'] == _selectedPackage,
      orElse: () => {},
    );
    return (pkg['price'] as double?) ?? 0;
  }

  @override
  void dispose() {
    _smartcardController.dispose();
    super.dispose();
  }

  Future<void> _handleRenew() async {
    if (!_formKey.currentState!.validate()) return;
    if (_selectedPackage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select a subscription package')),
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
              'service': _selectedProvider,
              'category': 'tv',
              'amount': _selectedAmount,
              'accountRef': _smartcardController.text,
              'accountLabel': 'Smart Card',
              'serviceIcon': Icons.tv_rounded,
              'serviceColor': const Color(0xFF7B1FA2),
            },
            onConfirm: () async {
              await Future.delayed(const Duration(milliseconds: 1200));
              return {};
            },
          ),
        ),
      );

      if (mounted) setState(() => _isLoading = false);

      if (result == true && mounted) {
        showDialog(
          context: context,
          barrierDismissible: false,
          builder: (_) => TvConfirmationDialog(
            provider: _selectedProvider,
            package: _selectedPackage!,
            smartcard: _smartcardController.text,
            amount: _selectedAmount,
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
              onPressed: _handleRenew,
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
          'TV Subscription',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1A1A1A),
          ),
        ),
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
                _buildProviderSelector(),
                const SizedBox(height: 24),
                _buildSmartcardInput(),
                const SizedBox(height: 24),
                _buildPackageSection(),
                const SizedBox(height: 24),
                _buildSummaryCard(),
                const SizedBox(height: 24),
                _buildRenewButton(),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProviderSelector() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select Provider',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF1A1A1A),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: ['DStv', 'GOtv'].map((provider) {
            final isSelected = _selectedProvider == provider;
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(right: provider == 'DStv' ? 10 : 0),
                child: GestureDetector(
                  onTap: () => setState(() {
                    _selectedProvider = provider;
                    _selectedPackage = null;
                  }),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    curve: Curves.easeOutCubic,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    decoration: BoxDecoration(
                      color: isSelected ? AppTheme.primary : Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: isSelected
                            ? AppTheme.primary
                            : const Color(0xFFE0E0E0),
                        width: isSelected ? 2 : 1,
                      ),
                      boxShadow: isSelected
                          ? [
                              BoxShadow(
                                color: AppTheme.primary.withAlpha(64),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ]
                          : [
                              BoxShadow(
                                color: Colors.black.withAlpha(10),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                    ),
                    child: Column(
                      children: [
                        Icon(
                          Icons.tv_rounded,
                          size: 28,
                          color: isSelected
                              ? Colors.white
                              : const Color(0xFF8B5CF6),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          provider,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: isSelected
                                ? Colors.white
                                : const Color(0xFF1A1A1A),
                          ),
                        ),
                        Text(
                          provider == 'DStv' ? 'Satellite TV' : 'Cable TV',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            color: isSelected
                                ? Colors.white.withAlpha(191)
                                : AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildSmartcardInput() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _selectedProvider == 'DStv' ? 'Smartcard Number' : 'IUC Number',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF1A1A1A),
          ),
        ),
        const SizedBox(height: 8),
        TextFormField(
          controller: _smartcardController,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            filled: true,
            fillColor: Colors.white,
            hintText: _selectedProvider == 'DStv'
                ? 'Enter 10-digit smartcard number'
                : 'Enter IUC number',
            prefixIcon: const Icon(Icons.credit_card_rounded, size: 20),
            helperText: _selectedProvider == 'DStv'
                ? 'Found on the back of your decoder'
                : 'Found on your GOtv decoder',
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
          validator: (v) {
            if (v == null || v.isEmpty) {
              return _selectedProvider == 'DStv'
                  ? 'Smartcard number is required'
                  : 'IUC number is required';
            }
            if (v.length < 8) return 'Enter a valid card number';
            return null;
          },
        ),
      ],
    );
  }

  Widget _buildPackageSection() {
    final packages = _packages[_selectedProvider] ?? [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select Package',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF1A1A1A),
          ),
        ),
        const SizedBox(height: 12),
        PackageSelectorWidget(
          packages: packages,
          selectedPackage: _selectedPackage,
          onPackageSelected: (pkg) => setState(() => _selectedPackage = pkg),
        ),
      ],
    );
  }

  Widget _buildSummaryCard() {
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
          _summaryRow('Provider', _selectedProvider),
          const SizedBox(height: 8),
          _summaryRow('Package', _selectedPackage ?? '—'),
          const SizedBox(height: 8),
          _summaryRow(
            'Smartcard/IUC',
            _smartcardController.text.isEmpty ? '—' : _smartcardController.text,
          ),
          const SizedBox(height: 8),
          _summaryRow('Duration', '1 Month'),
          const SizedBox(height: 8),
          _summaryRow('Service Fee', 'MWK 0.00'),
          const Divider(height: 20),
          _summaryRow(
            'Total',
            _selectedAmount > 0 ? 'MWK ${_formatAmount(_selectedAmount)}' : '—',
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

  Widget _buildRenewButton() {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton(
        onPressed: _isLoading ? null : _handleRenew,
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
                  const Icon(Icons.tv_rounded, size: 20),
                  const SizedBox(width: 8),
                  Text(
                    'Renew Subscription',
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
