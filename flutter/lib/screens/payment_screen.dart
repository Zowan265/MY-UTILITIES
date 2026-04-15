import 'package:flutter/material.dart';
import '../services/api_service.dart';
import '../models/models.dart';
import '../utils/theme.dart';

class PaymentScreen extends StatefulWidget {
  final Provider provider;

  const PaymentScreen({super.key, required this.provider});

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  final _meterController = TextEditingController();
  final _amountController = TextEditingController();
  bool _validating = false;
  bool _paying = false;
  bool _validated = false;
  String? _customerName;
  String? _error;

  Future<void> _validateMeter() async {
    if (_meterController.text.isEmpty) {
      setState(() => _error = 'Please enter meter/account number');
      return;
    }

    setState(() {
      _validating = true;
      _error = null;
      _validated = false;
      _customerName = null;
    });

    try {
      final result = await ApiService.validateMeter(
        widget.provider.code,
        _meterController.text,
      );
      if (result['valid'] == true || result['customer_name'] != null) {
        setState(() {
          _validated = true;
          _customerName = result['customer_name'] ?? 'Customer';
        });
      } else {
        setState(() => _error = result['message'] ?? 'Invalid meter number');
      }
    } catch (e) {
      setState(() => _error = 'Validation error: $e');
    } finally {
      if (mounted) setState(() => _validating = false);
    }
  }

  Future<void> _pay() async {
    if (_amountController.text.isEmpty) {
      setState(() => _error = 'Please enter amount');
      return;
    }

    final amount = double.tryParse(_amountController.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Please enter a valid amount');
      return;
    }

    setState(() {
      _paying = true;
      _error = null;
    });

    try {
      final result = await ApiService.initiatePayment(
        widget.provider.code,
        _meterController.text,
        amount,
      );

      if (result['checkout_url'] != null) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Payment initiated. Redirect to: ${result['checkout_url']}'),
              duration: const Duration(seconds: 5),
              backgroundColor: AppColors.success,
            ),
          );
          Navigator.pop(context);
        }
      } else if (result['status'] == 'completed') {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Payment completed successfully!'),
              backgroundColor: AppColors.success,
            ),
          );
          Navigator.pop(context);
        }
      } else {
        setState(() => _error = result['detail'] ?? 'Payment failed');
      }
    } catch (e) {
      setState(() => _error = 'Payment error: $e');
    } finally {
      if (mounted) setState(() => _paying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    IconData providerIcon;
    Color providerColor;
    
    switch (widget.provider.type) {
      case 'electricity':
        providerIcon = Icons.bolt;
        providerColor = AppColors.electricity;
        break;
      case 'water':
        providerIcon = Icons.water_drop;
        providerColor = AppColors.water;
        break;
      default:
        providerIcon = Icons.tv;
        providerColor = AppColors.tv;
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.provider.name),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Provider header
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    providerColor.withAlpha(26),
                    providerColor.withAlpha(13),
                  ],
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: providerColor.withAlpha(51)),
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: providerColor.withAlpha(26),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(providerIcon, size: 48, color: providerColor),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    widget.provider.name,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.provider.type.toUpperCase(),
                    style: TextStyle(
                      color: isDark ? AppColors.mutedForegroundDark : AppColors.mutedForegroundLight,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            
            // Error message
            if (_error != null)
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: AppColors.error.withAlpha(26),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.error.withAlpha(51)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, color: AppColors.error, size: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(_error!, style: const TextStyle(color: AppColors.error)),
                    ),
                  ],
                ),
              ),
            
            // Meter input
            TextField(
              controller: _meterController,
              enabled: !_validated,
              decoration: InputDecoration(
                labelText: 'Meter/Account Number',
                hintText: 'Enter your meter number',
                prefixIcon: const Icon(Icons.numbers),
                suffixIcon: _validated
                    ? const Icon(Icons.check_circle, color: AppColors.success)
                    : null,
              ),
            ),
            const SizedBox(height: 16),
            
            if (!_validated)
              ElevatedButton(
                onPressed: _validating ? null : _validateMeter,
                child: _validating
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Text('Validate Meter'),
              ),
            
            if (_validated) ...[
              // Validation success
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.success.withAlpha(26),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.success.withAlpha(51)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.check_circle, color: AppColors.success),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Meter Validated',
                            style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.success),
                          ),
                          Text(
                            _customerName ?? '',
                            style: TextStyle(
                              color: isDark ? AppColors.mutedForegroundDark : AppColors.mutedForegroundLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        setState(() {
                          _validated = false;
                          _customerName = null;
                          _meterController.clear();
                        });
                      },
                      child: const Text('Change'),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              
              // Amount input
              TextField(
                controller: _amountController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Amount (MWK)',
                  hintText: 'Enter amount',
                  prefixIcon: Icon(Icons.attach_money),
                ),
              ),
              const SizedBox(height: 8),
              
              // Quick amounts
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [1000, 2000, 5000, 10000].map((amount) {
                  return ActionChip(
                    label: Text('MWK $amount'),
                    onPressed: () {
                      _amountController.text = amount.toString();
                    },
                  );
                }).toList(),
              ),
              const SizedBox(height: 24),
              
              // Pay button
              ElevatedButton(
                onPressed: _paying ? null : _pay,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.success,
                ),
                child: _paying
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                      )
                    : const Text('Pay Now'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _meterController.dispose();
    _amountController.dispose();
    super.dispose();
  }
}
