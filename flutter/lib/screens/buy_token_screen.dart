import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import '../constants/malawi_location.dart';
import '../services/api_service.dart';
import '../services/location_service.dart';
import '../models/models.dart' as models;
import '../utils/app_error.dart';
import '../utils/app_navigation.dart';
import '../utils/amount_limits.dart';
import '../utils/theme.dart';
import '../widgets/error_states.dart';
import '../widgets/fintech_components.dart';
import 'payment_screen.dart';

class BuyTokenScreen extends StatefulWidget {
  final models.Provider provider;
  final String? prefilledAccount;
  final double? prefilledAmount;

  const BuyTokenScreen({
    super.key,
    required this.provider,
    this.prefilledAccount,
    this.prefilledAmount,
  });

  @override
  State<BuyTokenScreen> createState() => _BuyTokenScreenState();
}

class _BuyTokenScreenState extends State<BuyTokenScreen> {
  final _accountController = TextEditingController();
  final _amountController = TextEditingController();

  bool get _isTaxProvider =>
      widget.provider.type == 'tax' || widget.provider.code == 'MRA';

  double get _minAmount =>
      _isTaxProvider ? 0 : widget.provider.minAmount;

  double get _maxAmount => widget.provider.maxAmount;

  bool get _showsSuggestedAmount {
    final suggested = widget.prefilledAmount;
    if (suggested == null || suggested <= 0 || _isTaxProvider) return false;
    final text = suggested == suggested.roundToDouble()
        ? suggested.toInt().toString()
        : suggested.toString();
    return _amountController.text == text;
  }
  
  int _step = 1; // 1: account entry, 2: amount/package, 3: confirm
  bool _loading = false;
  bool _validating = false;
  bool _loadingLocation = false;
  
  Map<String, dynamic>? _validationResult;
  String? _validationKey;
  List<models.TvPackage> _packages = [];
  bool _packagesLoading = false;
  AppError? _packagesError;
  AppError? _actionError;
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
    final suggested = widget.prefilledAmount;
    if (suggested != null && suggested > 0) {
      _amountController.text = suggested == suggested.roundToDouble()
          ? suggested.toInt().toString()
          : suggested.toString();
    }
    if (widget.provider.type == 'tv') {
      _loadPackages();
    }
    _getCurrentLocation();
  }

  Future<void> _loadPackages() async {
    setState(() {
      _packagesLoading = true;
      _packagesError = null;
    });
    try {
      final packages = await ApiService.getTvPackages(widget.provider.code);
      if (mounted) {
        setState(() {
          _packages = packages;
          _packagesLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _packagesError = e is ApiException ? e.error : AppError.fromException(e);
          _packagesLoading = false;
        });
      }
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

  double? _parsedAmount({bool showErrors = true}) {
    if (widget.provider.type == 'tv') return null;

    final amountText = _amountController.text.trim();
    if (amountText.isEmpty) {
      if (showErrors) _showError('Please enter an amount');
      return null;
    }
    final amount = double.tryParse(amountText) ?? 0;
    if (amount <= 0) {
      if (showErrors) _showError('Please enter a valid amount');
      return null;
    }
    if (!_isTaxProvider) {
      final error = AmountLimits.validateProviderAmount(
        amount,
        minAmount: _minAmount,
        maxAmount: _maxAmount,
        providerName: widget.provider.name,
      );
      if (error != null) {
        if (showErrors) _showError(error);
        return null;
      }
    }
    return amount;
  }

  String _holderLabel() {
    if (widget.provider.type == 'electricity') return 'Meter holder';
    if (widget.provider.type == 'water') return 'Account holder';
    if (_isTaxProvider) return 'Taxpayer';
    return 'Account holder';
  }

  Future<void> _validateAccount() async {
    final account = _accountController.text.trim();
    if (account.isEmpty) {
      _showError('Please enter your ${widget.provider.accountLabel ?? "account number"}');
      return;
    }

    if (widget.provider.type == 'tv') {
      if (_selectedPackage == null) {
        _showError('Please select a package');
        return;
      }
      setState(() => _step = 2);
      return;
    }

    final amount = _parsedAmount();
    if (amount == null) return;

    final validationKey = '${account}|$amount';
    if (_validationResult != null &&
        _validationKey == validationKey &&
        (_validationResult!['valid'] == true || _validationResult!['success'] == true)) {
      setState(() => _step = 2);
      return;
    }

    setState(() {
      _validating = true;
      _actionError = null;
    });

    final result = await ApiService.validateMeter(
      widget.provider.code,
      account,
      amount: amount,
    );

    if (mounted) {
      setState(() {
        _validating = false;
        _validationResult = result;
        _validationKey = validationKey;
      });

      if (result['valid'] == true || result['success'] == true) {
        final holderName = ApiService.customerNameFromValidation(result);
        if (result['validation_degraded'] == true) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                result['message']?.toString() ??
                    'PayChangu validation timed out — you can still continue.',
              ),
            ),
          );
        } else if (holderName != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${_holderLabel()} verified: $holderName'),
              backgroundColor: AppColors.success,
            ),
          );
        }
      } else {
        setState(() {
          _validationKey = null;
          _actionError = AppError.fromApiResult(
            result['message']?.toString(),
            fallback: 'We could not verify that account/meter number.',
          );
        });
      }
    }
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
      final parsed = _parsedAmount();
      if (parsed == null) return;
      amount = parsed;
    }

    setState(() {
      _loading = true;
      _actionError = null;
    });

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
        
        AppNavigation.push(
          context,
          PaymentScreen(
            transaction: transaction,
            provider: widget.provider,
            customerName: ApiService.customerNameFromValidation(_validationResult),
            timeoutSeconds: timeoutSeconds,
            location: _currentPosition,
          ),
        );
      } else {
        setState(() {
          _actionError = AppError.fromApiResult(
            result['error']?.toString(),
            fallback: 'Failed to create transaction',
          );
        });
      }
    }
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
    } else if (_isTaxProvider) {
      providerIcon = Icons.account_balance;
      providerColor = AppColors.tax;
    } else {
      providerIcon = Icons.tv;
      providerColor = AppColors.tv;
    }

    return FintechFlowScaffold(
      appBar: AppBar(
        title: Text(widget.provider.name),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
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
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FintechProviderHeader(
              name: widget.provider.name,
              subtitle: _getProviderTypeLabel(),
              icon: providerIcon,
              color: providerColor,
            ),
            const SizedBox(height: 24),

            FintechStepIndicator(
              currentStep: _step,
              labels: const ['Details', 'Confirm', 'Pay'],
            ),
            const SizedBox(height: 24),

            // Step Content
            if (_step == 1) _buildAccountStep(isDark),
            if (_step == 2) _buildAmountStep(isDark),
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
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: widget.provider.accountLabel ?? 'Account Number',
            hintText: _isTaxProvider
                ? 'Enter your duty payment reference (PRN)'
                : 'Enter your meter/account number',
            prefixIcon: const Icon(Icons.numbers),
          ),
        ),
        const SizedBox(height: 16),

        ..._buildAmountOrPackageFields(isDark),
        const SizedBox(height: 16),

        if (_actionError != null) ...[
          AppErrorBanner(error: _actionError!),
          const SizedBox(height: 16),
        ],

        FintechCard(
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

        if (_validationResult != null &&
            _validationKey == '${_accountController.text.trim()}|${_parsedAmount(showErrors: false) ?? ''}' &&
            (_validationResult!['valid'] == true || _validationResult!['success'] == true))
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: FintechBanner(
              type: FintechBannerType.success,
              icon: Icons.check_circle,
              title: ApiService.customerNameFromValidation(_validationResult) != null
                  ? '${_holderLabel()}: ${ApiService.customerNameFromValidation(_validationResult)}'
                  : (_isTaxProvider ? 'Reference Verified' : 'Account Verified'),
              message: _accountController.text.trim(),
            ),
          ),

        ElevatedButton(
          onPressed: _validating ? null : _validateAccount,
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
                    Text(
                      _validationResult != null &&
                              _validationKey ==
                                  '${_accountController.text.trim()}|${_parsedAmount(showErrors: false) ?? ''}' &&
                              (_validationResult!['valid'] == true ||
                                  _validationResult!['success'] == true)
                          ? 'Continue to payment'
                          : (_isTaxProvider ? 'Validate reference' : 'Verify meter'),
                    ),
                    const SizedBox(width: 8),
                    const Icon(Icons.arrow_forward),
                  ],
                ),
        ),
      ],
    );
  }

  List<Widget> _buildAmountOrPackageFields(bool isDark) {
    if (widget.provider.type == 'tv') {
      return [
        Text(
          'Select Package',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        if (_packagesLoading)
          const Center(child: CircularProgressIndicator())
        else if (_packagesError != null)
          AppErrorBanner(error: _packagesError!, onRetry: _loadPackages)
        else if (_packages.isEmpty)
          const FintechEmptyState(
            icon: Icons.tv_off_outlined,
            title: 'No packages available',
            subtitle: 'This provider has no packages right now. Please try again later.',
          )
        else
          ..._packages.map<Widget>((pkg) => _buildPackageCard(pkg, isDark)),
      ];
    }

    return [
      Text(
        _isTaxProvider ? 'Enter payment amount' : 'Enter Amount',
        style: Theme.of(context).textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.bold,
        ),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _amountController,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) => _validateAccount(),
        decoration: InputDecoration(
          labelText: 'Amount (MWK)',
          hintText: _isTaxProvider
              ? 'Enter exact amount from your PRN'
              : 'MWK ${NumberFormat('#,###').format(_minAmount)} – ${NumberFormat('#,###').format(_maxAmount)}',
          prefixIcon: const Icon(Icons.attach_money),
          prefixText: 'MWK ',
        ),
      ),
      if (_isTaxProvider) ...[
        const SizedBox(height: 8),
        Text(
          'Use the exact duty/tax amount from your MRA PRN. Bank transfer is recommended.',
          style: TextStyle(
            fontSize: 12,
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
          ),
        ),
      ],
      if (_showsSuggestedAmount) ...[
        const SizedBox(height: 8),
        Text(
          'Suggested for about 7 days of recent usage. You can change it.',
          style: TextStyle(
            fontSize: 12,
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
          ),
        ),
      ],
      const SizedBox(height: 12),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: (_isTaxProvider
                ? [500, 1000, 5000, 10000, 25000]
                : [500, 1000, 2000, 5000, 10000])
            .map<Widget>((amount) {
          return FintechAmountChip(
            amount: amount,
            onSelected: (value) {
              _amountController.text = value.toString();
            },
          );
        }).toList(),
      ),
    ];
  }

  Widget _buildAmountStep(bool isDark) {
    final holderName = ApiService.customerNameFromValidation(_validationResult);
    final accountLabel = widget.provider.accountLabel ?? 'Account';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_validationResult != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: FintechBanner(
              type: FintechBannerType.success,
              icon: Icons.check_circle,
              title: holderName ??
                  (_isTaxProvider ? 'Reference Verified' : 'Account Verified'),
              message: holderName != null
                  ? '$accountLabel: ${_accountController.text}'
                  : _accountController.text,
            ),
          ),

        Text(
          'Review payment details',
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        FintechCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (holderName != null) _buildReviewRow(_holderLabel(), holderName),
              _buildReviewRow(accountLabel, _accountController.text),
              if (widget.provider.type == 'tv' && _selectedPackage != null)
                _buildReviewRow('Package', _selectedPackage!.name)
              else
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(
                        width: 88,
                        child: Text(
                          'Amount',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ),
                      Expanded(
                        child: FintechMoneyText(
                          amount: NumberFormat('#,###').format(
                            _parsedAmount(showErrors: false) ?? 0,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),

        if (_actionError != null) ...[
          const SizedBox(height: 16),
          AppErrorBanner(error: _actionError!),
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

  Widget _buildReviewRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 88,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  Widget _buildPackageCard(models.TvPackage pkg, bool isDark) {
    final isSelected = _selectedPackage?.id == pkg.id;

    return GestureDetector(
      onTap: () => setState(() => _selectedPackage = pkg),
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
        return 'Duty / Tax Payment';
      default:
        return widget.provider.code == 'MRA' ? 'Duty / Tax Payment' : 'Utility Payment';
    }
  }

  @override
  void dispose() {
    _accountController.dispose();
    _amountController.dispose();
    super.dispose();
  }
}
