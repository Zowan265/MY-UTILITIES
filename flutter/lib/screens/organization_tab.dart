import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/models.dart' as models;
import '../services/api_service.dart';
import '../utils/theme.dart';
import 'payment_screen.dart';

class OrganizationTab extends StatefulWidget {
  const OrganizationTab({super.key});

  @override
  State<OrganizationTab> createState() => _OrganizationTabState();
}

class _OrganizationTabState extends State<OrganizationTab> {
  List<Map<String, dynamic>> _organizations = [];
  Map<String, dynamic>? _selectedOrg;
  Map<String, dynamic>? _orgDetails;
  bool _loading = true;
  final List<Map<String, dynamic>> _selectedMetersForPayment = [];

  @override
  void initState() {
    super.initState();
    _loadOrganizations();
  }

  Future<void> _loadOrganizations() async {
    setState(() => _loading = true);
    final orgs = await ApiService.getMyOrganizations();
    if (mounted) {
      setState(() {
        _organizations = List<Map<String, dynamic>>.from(orgs);
        _loading = false;
        if (_organizations.isNotEmpty) {
          _selectedOrg = _organizations[0];
          _loadOrgDetails(_selectedOrg!['id']);
        }
      });
    }
  }

  Future<void> _loadOrgDetails(String orgId) async {
    final details = await ApiService.getOrganizationDetails(orgId);
    if (mounted) {
      setState(() => _orgDetails = details);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Corporate Payments'),
        actions: [
          if (_organizations.isEmpty)
            IconButton(
              icon: const Icon(Icons.add),
              onPressed: () => _showRegisterDialog(),
            ),
        ],
      ),
      body: _organizations.isEmpty
          ? _buildEmptyState(isDark)
          : _buildOrganizationContent(isDark),
      floatingActionButton: _selectedMetersForPayment.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: () => _showPaymentMethodSheet(),
              icon: const Icon(Icons.payments_outlined),
              label: Text('Pay (${_selectedMetersForPayment.length})'),
              backgroundColor: AppColors.primary,
            )
          : null,
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(24),
              decoration: BoxDecoration(
                color: isDark ? AppColors.cardDark : AppColors.cardLight,
                borderRadius: BorderRadius.circular(50),
              ),
              child: Icon(
                Icons.business_outlined,
                size: 64,
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'No Organization Registered',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Register your organization to enable bulk utility payments via mobile money, wallet, or cheque.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
            const SizedBox(height: 24),
            ElevatedButton.icon(
              onPressed: () => _showRegisterDialog(),
              icon: const Icon(Icons.add),
              label: const Text('Register Organization'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOrganizationContent(bool isDark) {
    return RefreshIndicator(
      onRefresh: _loadOrganizations,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Organization Selector
            if (_organizations.length > 1) ...[
              Text(
                'Select Organization',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              _buildOrgSelector(isDark),
              const SizedBox(height: 24),
            ],

            // Organization Info
            if (_selectedOrg != null) ...[
              _buildOrgInfoCard(isDark),
              const SizedBox(height: 24),

              // Meters Section
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Organization Meters',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () => _showAddMeterDialog(),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add Meter'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _buildMetersList(isDark),
              const SizedBox(height: 24),

              // Pending Requests
              if ((_orgDetails?['pending_requests'] as List?)?.isNotEmpty ?? false) ...[
                Text(
                  'Pending Cheque Requests',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                _buildPendingRequests(isDark),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildOrgSelector(bool isDark) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: _organizations.map<Widget>((org) {
          final isSelected = _selectedOrg?['id'] == org['id'];
          return GestureDetector(
            onTap: () {
              setState(() => _selectedOrg = org);
              _loadOrgDetails(org['id']);
            },
            child: Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: isSelected ? AppColors.primary.withAlpha(26) : (isDark ? AppColors.cardDark : AppColors.cardLight),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected ? AppColors.primary : (isDark ? AppColors.borderDark : AppColors.borderLight),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    org['name'] ?? '',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: isSelected ? AppColors.primary : null,
                    ),
                  ),
                  const SizedBox(height: 4),
                  _buildStatusBadge(org['status'] ?? 'pending'),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    Color color;
    switch (status) {
      case 'approved':
        color = AppColors.success;
        break;
      case 'pending':
        color = AppColors.warning;
        break;
      default:
        color = AppColors.error;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color.withAlpha(26),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        status.toUpperCase(),
        style: TextStyle(
          fontSize: 10,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  Widget _buildOrgInfoCard(bool isDark) {
    final org = _orgDetails?['organization'] ?? _selectedOrg;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      org?['name'] ?? '',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${org?['address'] ?? ''}, ${org?['city'] ?? ''}',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                      ),
                    ),
                  ],
                ),
              ),
              _buildStatusBadge(org?['status'] ?? 'pending'),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildInfoItem('Contact', org?['contact_person'] ?? '', isDark),
              ),
              Expanded(
                child: _buildInfoItem('Phone', org?['contact_phone'] ?? '', isDark),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _buildInfoItem('Meters', '${(_orgDetails?['meters'] as List?)?.length ?? 0}', isDark),
              ),
              Expanded(
                child: _buildInfoItem(
                  'Credit Limit',
                  'MWK ${NumberFormat('#,###').format(org?['credit_limit'] ?? 0)}',
                  isDark,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoItem(String label, String value, bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  Widget _buildMetersList(bool isDark) {
    final meters = List<Map<String, dynamic>>.from(_orgDetails?['meters'] ?? []);

    if (meters.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: isDark ? AppColors.cardDark : AppColors.cardLight,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Center(
          child: Column(
            children: [
              Icon(
                Icons.speed_outlined,
                size: 48,
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
              const SizedBox(height: 12),
              const Text('No meters added yet'),
            ],
          ),
        ),
      );
    }

    return Column(
      children: meters.map<Widget>((meter) {
        final isSelected = _selectedMetersForPayment.any((m) => m['meter_number'] == meter['meter_number']);
        final isElectricity = meter['meter_type'] == 'electricity';

        return GestureDetector(
          onTap: () => _toggleMeterSelection(meter),
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isSelected
                  ? AppColors.info.withAlpha(26)
                  : (isDark ? AppColors.cardDark : AppColors.cardLight),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: isSelected ? AppColors.info : (isDark ? AppColors.borderDark : AppColors.borderLight),
                width: isSelected ? 2 : 1,
              ),
            ),
            child: Row(
              children: [
                Checkbox(
                  value: isSelected,
                  onChanged: (_) => _toggleMeterSelection(meter),
                  activeColor: AppColors.primary,
                ),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: (isElectricity ? AppColors.electricity : AppColors.water).withAlpha(26),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    isElectricity ? Icons.bolt : Icons.water_drop,
                    color: isElectricity ? AppColors.electricity : AppColors.water,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        meter['meter_number'] ?? '',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 16,
                        ),
                      ),
                      Text(
                        meter['location_name'] ?? '',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(
                  meter['provider_code'] ?? '',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildPendingRequests(bool isDark) {
    final requests = List<Map<String, dynamic>>.from(_orgDetails?['pending_requests'] ?? []);

    return Column(
      children: requests.map<Widget>((req) {
        return Container(
          margin: const EdgeInsets.only(bottom: 12),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: isDark ? AppColors.cardDark : AppColors.cardLight,
            borderRadius: BorderRadius.circular(16),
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
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.receipt_long, color: AppColors.info),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      req['request_number'] ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      '${(req['meters'] as List?)?.length ?? 0} meters • MWK ${NumberFormat('#,###').format(req['total_amount'] ?? 0)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                      ),
                    ),
                  ],
                ),
              ),
              _buildStatusBadge(req['status'] ?? 'pending'),
            ],
          ),
        );
      }).toList(),
    );
  }

  void _toggleMeterSelection(Map<String, dynamic> meter) {
    setState(() {
      final exists = _selectedMetersForPayment.any((m) => m['meter_number'] == meter['meter_number']);
      if (exists) {
        _selectedMetersForPayment.removeWhere((m) => m['meter_number'] == meter['meter_number']);
      } else {
        _selectedMetersForPayment.add({...meter, 'payment_amount': 0.0});
      }
    });
  }

  void _showRegisterDialog() {
    final formKey = GlobalKey<FormState>();
    final nameController = TextEditingController();
    final regNumberController = TextEditingController();
    final addressController = TextEditingController();
    final cityController = TextEditingController();
    final contactPersonController = TextEditingController();
    final contactPhoneController = TextEditingController();
    final contactEmailController = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Register Organization'),
        content: SingleChildScrollView(
          child: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'Organization Name *'),
                  validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
                ),
                TextFormField(
                  controller: regNumberController,
                  decoration: const InputDecoration(labelText: 'Registration Number *'),
                  validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
                ),
                TextFormField(
                  controller: addressController,
                  decoration: const InputDecoration(labelText: 'Address *'),
                  validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
                ),
                TextFormField(
                  controller: cityController,
                  decoration: const InputDecoration(labelText: 'City *'),
                  validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
                ),
                TextFormField(
                  controller: contactPersonController,
                  decoration: const InputDecoration(labelText: 'Contact Person *'),
                  validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
                ),
                TextFormField(
                  controller: contactPhoneController,
                  decoration: const InputDecoration(labelText: 'Contact Phone *'),
                  keyboardType: TextInputType.phone,
                  validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
                ),
                TextFormField(
                  controller: contactEmailController,
                  decoration: const InputDecoration(labelText: 'Contact Email *'),
                  keyboardType: TextInputType.emailAddress,
                  validator: (v) => v?.isEmpty ?? true ? 'Required' : null,
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              if (formKey.currentState?.validate() ?? false) {
                final result = await ApiService.registerOrganization({
                  'name': nameController.text,
                  'registration_number': regNumberController.text,
                  'address': addressController.text,
                  'city': cityController.text,
                  'contact_person': contactPersonController.text,
                  'contact_phone': contactPhoneController.text,
                  'contact_email': contactEmailController.text,
                });
                if (!context.mounted) return;
                Navigator.pop(context);
                if (result['success'] == true) {
                  messenger.showSnackBar(
                    const SnackBar(content: Text('Organization registered! Pending approval.')),
                  );
                  if (mounted) _loadOrganizations();
                } else {
                  messenger.showSnackBar(
                    SnackBar(content: Text(result['error'] ?? 'Registration failed')),
                  );
                }
              }
            },
            child: const Text('Register'),
          ),
        ],
      ),
    );
  }

  void _showAddMeterDialog() {
    final meterNumberController = TextEditingController();
    final locationNameController = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);
    String providerCode = 'ESCOM';
    String meterType = 'electricity';

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Add Meter'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: meterNumberController,
                decoration: const InputDecoration(labelText: 'Meter Number'),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: providerCode,
                decoration: const InputDecoration(labelText: 'Provider'),
                items: const [
                  DropdownMenuItem(value: 'ESCOM', child: Text('ESCOM (Electricity)')),
                  DropdownMenuItem(value: 'LLWB', child: Text('Lilongwe Water Board')),
                  DropdownMenuItem(value: 'BWB', child: Text('Blantyre Water Board')),
                ],
                onChanged: (value) {
                  setDialogState(() {
                    providerCode = value!;
                    meterType = value.contains('ESCOM') ? 'electricity' : 'water';
                  });
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: locationNameController,
                decoration: const InputDecoration(labelText: 'Location Name (e.g., Head Office)'),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final result = await ApiService.addOrganizationMeter(
                  _selectedOrg!['id'],
                  {
                    'meter_number': meterNumberController.text,
                    'provider_code': providerCode,
                    'meter_type': meterType,
                    'location_name': locationNameController.text,
                  },
                );
                if (!context.mounted) return;
                Navigator.pop(context);
                if (result['success'] == true) {
                  if (mounted) _loadOrgDetails(_selectedOrg!['id']);
                  messenger.showSnackBar(
                    const SnackBar(content: Text('Meter added successfully')),
                  );
                }
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  double get _selectedTotal => _selectedMetersForPayment.fold<double>(
        0,
        (sum, m) => sum + (m['payment_amount'] as double? ?? 0),
      );

  List<Map<String, dynamic>> _metersPayload() {
    return _selectedMetersForPayment
        .map((m) => {
              'meter_number': m['meter_number'],
              'provider_code': m['provider_code'],
              'amount': m['payment_amount'] ?? 0,
            })
        .toList();
  }

  void _showPaymentMethodSheet() async {
    final orgStatus = _orgDetails?['organization']?['status'] ??
        _selectedOrg?['status'] ??
        'pending';
    if (orgStatus != 'approved') {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Organization must be approved before making payments'),
        ),
      );
      return;
    }

    if (_selectedTotal <= 0) {
      final ready = await _showAmountEntryDialog();
      if (ready != true || !mounted) return;
    }

    if (!mounted) return;
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        final total = _selectedTotal;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Choose payment method',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${_selectedMetersForPayment.length} meters · MWK ${NumberFormat('#,###').format(total)}',
                  style: TextStyle(
                    color: Theme.of(context).brightness == Brightness.dark
                        ? AppColors.textSecondaryDark
                        : AppColors.textSecondaryLight,
                  ),
                ),
                const SizedBox(height: 20),
                ListTile(
                  leading: const Icon(Icons.phone_android, color: AppColors.primary),
                  title: const Text('Mobile money / card'),
                  subtitle: const Text('Pay instantly via PayChangu'),
                  onTap: total > 0
                      ? () {
                          Navigator.pop(context);
                          _startPayChanguPayment();
                        }
                      : null,
                ),
                ListTile(
                  leading: const Icon(Icons.account_balance_wallet_outlined, color: AppColors.primary),
                  title: const Text('Wallet'),
                  subtitle: const Text('Pay from your SmartPay wallet balance'),
                  onTap: total > 0
                      ? () {
                          Navigator.pop(context);
                          _startWalletPayment();
                        }
                      : null,
                ),
                ListTile(
                  leading: const Icon(Icons.receipt_long_outlined, color: AppColors.primary),
                  title: const Text('Cheque'),
                  subtitle: const Text('Submit a cheque request for admin approval'),
                  onTap: () {
                    Navigator.pop(context);
                    _showChequeRequestDialog();
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<bool?> _showAmountEntryDialog() {
    return showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final total = _selectedTotal;
          return AlertDialog(
            title: const Text('Enter payment amounts'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: _selectedMetersForPayment.map<Widget>((meter) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            meter['meter_number']?.toString() ?? '',
                            style: const TextStyle(fontWeight: FontWeight.w500),
                          ),
                        ),
                        SizedBox(
                          width: 120,
                          child: TextFormField(
                            initialValue: '${meter['payment_amount'] ?? 0}',
                            decoration: const InputDecoration(
                              prefixText: 'MWK ',
                              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            ),
                            keyboardType: TextInputType.number,
                            onChanged: (value) {
                              setDialogState(() {
                                meter['payment_amount'] = double.tryParse(value) ?? 0;
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: total > 0 ? () => Navigator.pop(context, true) : null,
                child: const Text('Continue'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _startPayChanguPayment() async {
    if (_selectedOrg == null || _selectedTotal <= 0) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm payment'),
        content: Text(
          'Pay MWK ${NumberFormat('#,###').format(_selectedTotal)} (+ platform fee) '
          'for ${_selectedMetersForPayment.length} meters via PayChangu?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Continue')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    final result = await ApiService.createOrganizationPayment(
      _selectedOrg!['id'],
      {'meters': _metersPayload()},
      paymentMethod: 'paychangu',
    );

    if (!mounted) return;
    Navigator.pop(context);

    if (result['success'] != true || result['transaction'] == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result['error']?.toString() ?? 'Could not start payment')),
      );
      return;
    }

    final transaction = result['transaction'] as models.Transaction;
    final meterCount = result['meter_count'] as int? ?? _selectedMetersForPayment.length;
    final provider = models.Provider(
      code: 'CORP',
      name: result['organization_name']?.toString() ?? 'Corporate Payment',
      type: 'corporate',
      accountLabel: 'Organization',
    );

    setState(() => _selectedMetersForPayment.clear());

    await Navigator.push(
      context,
      MaterialPageRoute(
        settings: const RouteSettings(name: PaymentScreen.routeName),
        builder: (_) => PaymentScreen(
          transaction: transaction,
          provider: provider,
          timeoutSeconds: result['payment_timeout_seconds'] as int? ??
              ApiService.paymentTimeoutSeconds,
          checkoutPreview: {
            'fee': (result['fee'] as num?)?.toDouble(),
            'total': (result['total'] as num?)?.toDouble(),
          },
          isOrgBulkPayment: true,
          orgBulkMeterCount: meterCount,
        ),
      ),
    );

    if (mounted && _selectedOrg != null) {
      _loadOrgDetails(_selectedOrg!['id']);
    }
  }

  Future<void> _startWalletPayment() async {
    if (_selectedOrg == null || _selectedTotal <= 0) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pay from wallet'),
        content: Text(
          'Charge your wallet for MWK ${NumberFormat('#,###').format(_selectedTotal)} '
          '(+ platform fee) across ${_selectedMetersForPayment.length} meters?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Pay')),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(child: CircularProgressIndicator()),
    );

    final result = await ApiService.createOrganizationPayment(
      _selectedOrg!['id'],
      {'meters': _metersPayload()},
      paymentMethod: 'wallet',
    );

    if (!mounted) return;
    Navigator.pop(context);

    if (result['success'] != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result['error']?.toString() ?? 'Wallet payment failed')),
      );
      return;
    }

    final tokens = List<Map<String, dynamic>>.from(result['tokens'] ?? []);
    setState(() => _selectedMetersForPayment.clear());
    if (_selectedOrg != null) {
      _loadOrgDetails(_selectedOrg!['id']);
    }

    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Payment complete'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tokens issued for ${tokens.length} meters.'),
              const SizedBox(height: 12),
              ...tokens.map((entry) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          entry['meter_number']?.toString() ?? '',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        SelectableText(entry['token']?.toString() ?? ''),
                      ],
                    ),
                  )),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Done')),
        ],
      ),
    );
  }

  void _showChequeRequestDialog() {
    final chequeNumberController = TextEditingController();
    final bankNameController = TextEditingController();
    final notesController = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);
    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final total = _selectedMetersForPayment.fold<double>(
            0,
            (sum, m) => sum + (m['payment_amount'] as double? ?? 0),
          );

          return AlertDialog(
            title: const Text('Create Cheque Request'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Selected Meters (${_selectedMetersForPayment.length})',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  ..._selectedMetersForPayment.map<Widget>((meter) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                meter['meter_number'] ?? '',
                                style: const TextStyle(fontWeight: FontWeight.w500),
                              ),
                              Text(
                                meter['location_name'] ?? '',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 120,
                          child: TextFormField(
                            initialValue: '${meter['payment_amount'] ?? 0}',
                            decoration: const InputDecoration(
                              prefixText: 'MWK ',
                              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            ),
                            keyboardType: TextInputType.number,
                            onChanged: (value) {
                              setDialogState(() {
                                meter['payment_amount'] = double.tryParse(value) ?? 0;
                              });
                            },
                          ),
                        ),
                      ],
                    ),
                  )),
                  const Divider(),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Total:', style: TextStyle(fontWeight: FontWeight.bold)),
                      Text(
                        'MWK ${NumberFormat('#,###').format(total)}',
                        style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: chequeNumberController,
                    decoration: const InputDecoration(labelText: 'Cheque Number'),
                  ),
                  TextFormField(
                    controller: bankNameController,
                    decoration: const InputDecoration(labelText: 'Bank Name'),
                  ),
                  TextFormField(
                    controller: notesController,
                    decoration: const InputDecoration(labelText: 'Notes'),
                    maxLines: 2,
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: total > 0
                    ? () async {
                        final result = await ApiService.createChequeRequest(
                          _selectedOrg!['id'],
                          {
                            'meters': _selectedMetersForPayment.map((m) => {
                              'meter_number': m['meter_number'],
                              'provider_code': m['provider_code'],
                              'amount': m['payment_amount'],
                            }).toList(),
                            'cheque_number': chequeNumberController.text,
                            'bank_name': bankNameController.text,
                            'notes': notesController.text,
                          },
                        );
                        if (!context.mounted) return;
                        Navigator.pop(context);
                        if (result['success'] == true) {
                          if (mounted) {
                            setState(() => _selectedMetersForPayment.clear());
                            _loadOrgDetails(_selectedOrg!['id']);
                          }
                          messenger.showSnackBar(
                            const SnackBar(content: Text('Cheque request submitted!')),
                          );
                        }
                      }
                    : null,
                child: const Text('Submit Request'),
              ),
            ],
          );
        },
      ),
    );
  }
}
