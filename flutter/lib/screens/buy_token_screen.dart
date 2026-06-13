import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import '../constants/malawi_location.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../models/models.dart' as models;
import '../utils/theme.dart';
import '../widgets/eco_design_system.dart';
import 'payment_screen.dart';

class BuyTokenScreen extends StatefulWidget {
  final models.Provider provider;
  final String? prefilledAccount;

  const BuyTokenScreen({
    super.key,
    required this.provider,
    this.prefilledAccount,
  });

  @override
  State<BuyTokenScreen> createState() => _BuyTokenScreenState();
}

class _BuyTokenScreenState extends State<BuyTokenScreen> {
  final _accountController = TextEditingController();
  final _amountController = TextEditingController();
  
  int _step = 1; // 1: account entry, 2: amount/package, 3: confirm
  bool _loading = false;
  bool _validating = false;
  bool _loadingLocation = false;
  
  Map<String, dynamic>? _validationResult;
  Map<String, dynamic>? _checkoutPreview;
  List<models.TvPackage> _packages = [];
  models.TvPackage? _selectedPackage;
  Position? _currentPosition;
  String? _locationAddress;
  bool _locationOutsideMalawi = false;

  @override
  void initState() {
    super.initState();
    if (widget.prefilledAccount != null) {
      _accountController.text = widget.prefilledAccount!;
    }
    if (widget.provider.type == 'tv') {
      _loadPackages();
    }
    _getCurrentLocation();
  }

  Future<void> _loadPackages() async {
    final packages = await ApiService.getTvPackages(widget.provider.code);
    if (mounted) {
      setState(() => _packages = packages);
    }
  }

  Future<void> _getCurrentLocation() async {
    setState(() => _loadingLocation = true);

    try {
      // Use the enhanced LocationService with global support
      final result = await LocationService.getCurrentPosition(
        accuracy: LocationAccuracy.medium,
        timeout: const Duration(seconds: 30),
        includeAddress: true, // Get address from coordinates
      );

      if (mounted) {
        if (result.success && result.position != null) {
          if (result.outsideMalawi) {
            setState(() {
              _loadingLocation = false;
              _locationOutsideMalawi = true;
              _currentPosition = null;
              _locationAddress =
                  'GPS is outside Malawi (simulator often shows USA). Choose your city.';
            });
            _showMalawiLocationPicker();
            return;
          }
          setState(() {
            _currentPosition = result.position;
            _locationOutsideMalawi = false;
            _locationAddress = result.locationString;
            _loadingLocation = false;
          });
        } else {
          setState(() {
            _loadingLocation = false;
            _locationAddress = result.error ?? 'Could not get location';
          });
          
          // Show option to open settings if permission denied
          if (result.errorType == LocationErrorType.permissionDenied) {
            _showLocationPermissionDialog();
          } else if (result.errorType == LocationErrorType.serviceDisabled) {
            _showLocationServiceDialog();
          }
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _loadingLocation = false;
          _locationAddress = 'Could not get location';
        });
      }
    }
  }

  void _showLocationPermissionDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Location Permission'),
        content: const Text(
          'Location permission is required to tag your purchase location. Please enable it in Settings.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              LocationService.openAppSettings();
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  void _applyLocationResult(LocationResult result) {
    if (!result.success || result.position == null) return;
    setState(() {
      _currentPosition = result.position;
      _locationOutsideMalawi = false;
      _locationAddress = result.locationString;
      _loadingLocation = false;
    });
  }

  Future<void> _showMalawiLocationPicker() async {
    const places = MalawiLocation.popularPlaces;

    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Select your location in Malawi',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                'Simulator GPS often defaults to the USA. Pick your city for accurate tagging.',
                style: TextStyle(fontSize: 13),
              ),
            ),
            for (final p in places)
              ListTile(
                leading: const Icon(Icons.location_city),
                title: Text(p['name'] as String),
                subtitle: Text(p['region'] as String),
                onTap: () {
                  Navigator.pop(ctx);
                  _applyLocationResult(LocationService.resultFromPlace(p));
                },
              ),
          ],
        ),
      ),
    );
  }

  void _showLocationServiceDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Location Services Disabled'),
        content: const Text('Please enable Location Services to tag your purchase location.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              LocationService.openLocationSettings();
            },
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );
  }

  bool get _isTaxProvider =>
      widget.provider.type == 'tax' ||
      const {'MRA', 'MASM'}.contains(widget.provider.code.toUpperCase());

  bool get _needsAmountBeforeValidation => _isTaxProvider;

  Future<void> _continueFromAccountStep() async {
    final account = _accountController.text.trim();
    if (account.isEmpty) {
      _showError('Please enter your ${widget.provider.accountLabel ?? "account number"}');
      return;
    }
    if (_needsAmountBeforeValidation) {
      setState(() => _step = 2);
      return;
    }
    await _validateAccount();
  }

  Future<void> _validateAccount({double? amount}) async {
    final account = _accountController.text.trim();
    if (account.isEmpty) {
      _showError('Please enter your ${widget.provider.accountLabel ?? "account number"}');
      return;
    }

    setState(() => _validating = true);

    final result = await ApiService.validateMeter(
      widget.provider.code,
      account,
      amount: amount,
    );

    if (mounted) {
      setState(() => _validating = false);

      if (result['valid'] == true || result['success'] == true) {
        setState(() {
          _validationResult = result;
          _step = 2;
        });
        if (result['validation_degraded'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                result['message']?.toString() ??
                    'PayChangu validation timed out — you can still continue.',
              ),
            ),
          );
        }
      } else {
        _showError(result['message'] ?? 'Account validation failed');
      }
    }
  }

  Future<void> _refreshCheckoutPreview(double amount) async {
    if (amount < 100) {
      setState(() => _checkoutPreview = null);
      return;
    }
    final preview = await ApiService.getEmergencyCreditCheckoutPreview(amount);
    if (mounted) setState(() => _checkoutPreview = preview);
  }

  Future<void> _proceedToPayment() async {
    double amount;
    String? packageName;

    if (widget.provider.type == 'tv') {
      if (_selectedPackage == null) {
        _showError('Please select a package');
        return;
      }
      amount = _selectedPackage!.price;
      packageName = _selectedPackage!.name;
    } else {
      final amountText = _amountController.text.trim();
      if (amountText.isEmpty) {
        _showError('Please enter an amount');
        return;
      }
      amount = double.tryParse(amountText) ?? 0;
      if (amount < 100) {
        _showError('Minimum amount is MWK 100');
        return;
      }
    }

    if (_needsAmountBeforeValidation && _validationResult == null) {
      setState(() => _validating = true);
      final validation = await ApiService.validateMeter(
        widget.provider.code,
        _accountController.text.trim(),
        amount: amount,
      );
      if (!mounted) return;
      setState(() => _validating = false);
      if (validation['valid'] != true && validation['success'] != true) {
        _showError(validation['message'] ?? 'Account validation failed');
        return;
      }
      setState(() => _validationResult = validation);
    }

    setState(() => _loading = true);
    final preview = await ApiService.getEmergencyCreditCheckoutPreview(amount);
    if (!mounted) return;
    setState(() {
      _loading = false;
      _checkoutPreview = preview;
    });

    final creditRepayment = (preview['credit_repayment'] as num?)?.toDouble() ?? 0;
    final fee = (preview['fee'] as num?)?.toDouble() ?? amount * 0.04;
    final total = (preview['total'] as num?)?.toDouble() ?? amount * 1.04;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm payment'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _confirmRow('Utility amount', amount),
            if (creditRepayment > 0) ...[
              _confirmRow('Emergency credit repayment', creditRepayment, highlight: true),
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text(
                  'Outstanding credit is deducted first, then your utility is paid.',
                  style: TextStyle(fontSize: 12, color: Colors.orange),
                ),
              ),
            ],
            _confirmRow('Platform fee (4%)', fee),
            const Divider(),
            _confirmRow('Total to pay', total, bold: true),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Pay now')),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    setState(() => _loading = true);

    final holderName = ApiService.customerNameFromValidation(_validationResult);

    final result = await ApiService.createTransaction(
      providerCode: widget.provider.code,
      accountNumber: _accountController.text.trim(),
      amount: amount,
      packageName: packageName,
      customerName: holderName,
    );

    if (mounted) {
      setState(() => _loading = false);

      if (result['success'] == true) {
        final transaction = result['transaction'] as models.Transaction;
        final timeoutSeconds = result['paymentTimeoutSeconds'] ?? ApiService.paymentTimeoutSeconds;
        final checkoutPreview = {
          'utility_amount': amount,
          'credit_repayment': result['creditRepayment'] ?? creditRepayment,
          'fee': result['fee'] ?? fee,
          'total': result['total'] ?? total,
        };

        Navigator.push(
          context,
          MaterialPageRoute(
            settings: const RouteSettings(name: PaymentScreen.routeName),
            builder: (_) => PaymentScreen(
              transaction: transaction,
              provider: widget.provider,
              customerName: ApiService.customerNameFromValidation(_validationResult),
              timeoutSeconds: timeoutSeconds,
              location: _currentPosition,
              checkoutPreview: checkoutPreview,
            ),
          ),
        );
      } else {
        _showError(result['error'] ?? 'Failed to create transaction');
      }
    }
  }

  Widget _confirmRow(String label, double value, {bool bold = false, bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: bold ? FontWeight.bold : FontWeight.normal,
                color: highlight ? Colors.orange : null,
                fontSize: bold ? 16 : 14,
              ),
            ),
          ),
          Text(
            'MWK ${NumberFormat('#,###').format(value)}',
            style: TextStyle(
              fontWeight: bold ? FontWeight.bold : FontWeight.w600,
              color: highlight ? Colors.orange : (bold ? AppColors.primary : null),
              fontSize: bold ? 18 : 14,
            ),
          ),
        ],
      ),
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.error),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    IconData providerIcon;
    Color providerColor;

    if (widget.provider.type == 'electricity') {
      providerIcon = Icons.bolt;
      providerColor = AppColors.electricity;
    } else if (widget.provider.type == 'water') {
      providerIcon = Icons.water_drop;
      providerColor = AppColors.water;
    } else if (widget.provider.type == 'tax') {
      providerIcon = Icons.receipt_long;
      providerColor = AppColors.tax;
    } else {
      providerIcon = Icons.tv;
      providerColor = AppColors.tv;
    }

    return Scaffold(
      backgroundColor: EcoColors.canvas(isDark),
      appBar: AppBar(
        backgroundColor: EcoColors.canvas(isDark),
        elevation: 0,
        title: Text(
          'Make a Payment',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () {
            if (_step > 1) {
              setState(() => _step--);
            } else {
              Navigator.pop(context);
            }
          },
        ),
      ),
      body: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: providerColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(providerIcon, color: providerColor, size: 24),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.provider.name,
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                            color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                          ),
                        ),
                        Text(
                          _getProviderTypeLabel(),
                          style: TextStyle(
                            fontSize: 13,
                            color: isDark ? AppColors.textSecondaryDark : EcoColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            HaloFlowStepper(
              labels: const ['ACCOUNT', 'AMOUNT', 'CONFIRM'],
              currentStep: _step,
              isDark: isDark,
            ),
            const SizedBox(height: 20),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_step == 1) _buildAccountStep(isDark),
                  if (_step == 2) _buildAmountStep(isDark),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildAccountStep(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Enter ${widget.provider.accountLabel ?? "Account Number"}',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 16),

        TextField(
          controller: _accountController,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _continueFromAccountStep(),
          decoration: InputDecoration(
            labelText: widget.provider.accountLabel ?? 'Account Number',
            hintText: 'Enter your meter/account number',
            prefixIcon: const Icon(Icons.numbers),
          ),
        ),
        const SizedBox(height: 16),

        // Location Display
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? AppColors.cardDark : AppColors.cardLight,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: isDark ? AppColors.borderDark : AppColors.borderLight,
            ),
          ),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.info.withAlpha(26),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: _loadingLocation
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        _currentPosition != null ? Icons.location_on : Icons.location_off,
                        color: _currentPosition != null ? AppColors.success : AppColors.warning,
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Location',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      _locationAddress ?? 'Getting location...',
                      style: TextStyle(
                        fontSize: 12,
                        color: _locationOutsideMalawi
                            ? AppColors.warning
                            : (isDark
                                ? AppColors.textSecondaryDark
                                : AppColors.textSecondaryLight),
                      ),
                    ),
                  ],
                ),
              ),
              if (!_loadingLocation)
                TextButton(
                  onPressed: _locationOutsideMalawi
                      ? _showMalawiLocationPicker
                      : _getCurrentLocation,
                  child: Text(_locationOutsideMalawi ? 'Choose city' : 'Retry'),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),

        ElevatedButton(
          onPressed: _validating ? null : _continueFromAccountStep,
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
          ),
          child: _validating
              ? const SizedBox(
                  height: 24,
                  width: 24,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(_needsAmountBeforeValidation ? 'Continue' : 'Validate Account'),
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_forward),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildAmountStep(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Customer Info
        if (_validationResult != null)
          Container(
            padding: const EdgeInsets.all(16),
            margin: const EdgeInsets.only(bottom: 16),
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
                        'Account Verified',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.success,
                        ),
                      ),
                      if (ApiService.customerNameFromValidation(_validationResult) != null)
                        Text(
                          ApiService.customerNameFromValidation(_validationResult)!,
                          style: const TextStyle(fontSize: 13),
                        ),
                      Text(
                        _accountController.text,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

        // Amount or Package Selection
        if (widget.provider.type == 'tv') ...[
          Text(
            'Select Package',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          if (_packages.isEmpty)
            const Center(child: CircularProgressIndicator())
          else
            ..._packages.map<Widget>((pkg) => _buildPackageCard(pkg, isDark)),
        ] else ...[
          Text(
            'Enter Amount',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amountController,
            keyboardType: TextInputType.number,
            onChanged: (v) {
              final n = double.tryParse(v.trim());
              if (n != null) _refreshCheckoutPreview(n);
            },
            decoration: InputDecoration(
              labelText: 'Amount (MWK)',
              hintText: _isTaxProvider ? 'Enter amount' : 'Minimum MWK 100',
              prefixText: 'MWK ',
            ),
          ),
          if (!_isTaxProvider) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [500, 1000, 2000, 5000, 10000].map<Widget>((amount) {
                return ActionChip(
                  label: Text('MWK ${NumberFormat('#,###').format(amount)}'),
                  onPressed: () {
                    _amountController.text = amount.toString();
                  },
                );
              }).toList(),
            ),
          ],
          if (_checkoutPreview != null &&
              ((_checkoutPreview!['credit_repayment'] as num?)?.toDouble() ?? 0) > 0) ...[
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.orange.withAlpha(26),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.orange.withAlpha(51)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.info_outline, color: Colors.orange, size: 20),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'MWK ${NumberFormat('#,###').format((_checkoutPreview!['credit_repayment'] as num).toDouble())} emergency credit will be added to checkout and deducted first.',
                      style: const TextStyle(fontSize: 12, color: Colors.orange),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],

        const SizedBox(height: 24),

        ElevatedButton(
          onPressed: (_loading || _validating) ? null : _proceedToPayment,
          style: ElevatedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 16),
            backgroundColor: AppColors.success,
          ),
          child: (_loading || _validating)
              ? const SizedBox(
                  height: 24,
                  width: 24,
                  child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                )
              : const Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text('Proceed to Payment'),
                    SizedBox(width: 8),
                    Icon(Icons.payment),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildPackageCard(models.TvPackage pkg, bool isDark) {
    final isSelected = _selectedPackage?.id == pkg.id;

    return GestureDetector(
      onTap: () {
        setState(() => _selectedPackage = pkg);
        _refreshCheckoutPreview(pkg.price);
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primary.withAlpha(26) : (isDark ? AppColors.cardDark : AppColors.cardLight),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? AppColors.primary : (isDark ? AppColors.borderDark : AppColors.borderLight),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? AppColors.primary : Colors.grey,
                  width: 2,
                ),
                color: isSelected ? AppColors.primary : Colors.transparent,
              ),
              child: isSelected
                  ? const Icon(Icons.check, color: Colors.white, size: 16)
                  : null,
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    pkg.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  if (pkg.description != null)
                    Text(
                      pkg.description!,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                      ),
                    ),
                  if (pkg.channels != null)
                    Text(
                      '${pkg.channels} channels',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                      ),
                    ),
                ],
              ),
            ),
            Text(
              'MWK ${NumberFormat('#,###').format(pkg.price)}',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: AppColors.primary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _getProviderTypeLabel() {
    switch (widget.provider.type) {
      case 'electricity':
        return 'Electricity Token';
      case 'water':
        return 'Water Payment';
      case 'tv':
        return 'TV Subscription';
      case 'tax':
        return 'Tax Payment';
      default:
        return 'Utility Payment';
    }
  }

  @override
  void dispose() {
    _accountController.dispose();
    _amountController.dispose();
    super.dispose();
  }
}
