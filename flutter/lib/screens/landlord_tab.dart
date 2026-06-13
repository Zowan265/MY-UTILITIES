import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/models.dart' as models;
import '../services/api_service.dart';
import '../utils/theme.dart';
import 'payment_screen.dart';

class LandlordTab extends StatefulWidget {
  const LandlordTab({super.key});

  @override
  State<LandlordTab> createState() => _LandlordTabState();
}

class _LandlordTabState extends State<LandlordTab> {
  List<Map<String, dynamic>> _ownedProperties = [];
  List<Map<String, dynamic>> _payableUnits = [];
  final List<Map<String, dynamic>> _selectedUnitsForPayment = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _loading = true);
    final results = await Future.wait([
      ApiService.getLandlordProperties(),
      ApiService.getLandlordPayableUnits(),
    ]);
    if (!mounted) return;
    final properties = Map<String, dynamic>.from(results[0] as Map);
    setState(() {
      _ownedProperties = List<Map<String, dynamic>>.from(properties['owned'] ?? []);
      _payableUnits = List<Map<String, dynamic>>.from(results[1] as List);
      _loading = false;
    });
  }

  double get _selectedTotal => _selectedUnitsForPayment.fold<double>(
        0,
        (sum, u) => sum + (u['payment_amount'] as double? ?? 0),
      );

  List<Map<String, dynamic>> _unitsPayload() {
    return _selectedUnitsForPayment
        .map((u) => {
              'unit_id': u['unit_id'],
              'amount': u['payment_amount'] ?? 0,
            })
        .toList();
  }

  void _toggleUnitSelection(Map<String, dynamic> unit) {
    setState(() {
      final exists = _selectedUnitsForPayment.any((u) => u['unit_id'] == unit['unit_id']);
      if (exists) {
        _selectedUnitsForPayment.removeWhere((u) => u['unit_id'] == unit['unit_id']);
      } else {
        _selectedUnitsForPayment.add({...unit, 'payment_amount': 0.0});
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rental Properties'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_home_work_outlined),
            onPressed: () => _showAddPropertyDialog(),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _buildBulkPayIntro(isDark),
                  const SizedBox(height: 16),
                  if (_payableUnits.isNotEmpty) ...[
                    _buildPayableUnitsList(isDark),
                    const SizedBox(height: 24),
                  ],
                  _buildPropertiesSection(isDark),
                ],
              ),
            ),
      floatingActionButton: _selectedUnitsForPayment.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: () => _showPaymentMethodSheet(),
              icon: const Icon(Icons.payments_outlined),
              label: Text('Pay (${_selectedUnitsForPayment.length})'),
              backgroundColor: AppColors.primary,
            )
          : null,
    );
  }

  Widget _buildBulkPayIntro(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.deepPurple.withAlpha(40),
            AppColors.primary.withAlpha(30),
          ],
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.home_work_outlined, color: Colors.deepPurple.shade300),
              const SizedBox(width: 8),
              const Text(
                'Pay all units in one go',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Select Airbnb or rental units across your properties and pay every utility bill in a single checkout.',
            style: TextStyle(
              fontSize: 13,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPayableUnitsList(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Units with meters (${_payableUnits.length})',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
        ),
        const SizedBox(height: 12),
        ..._payableUnits.map((unit) => _buildUnitTile(unit, isDark)),
      ],
    );
  }

  Widget _buildUnitTile(Map<String, dynamic> unit, bool isDark) {
    final isSelected = _selectedUnitsForPayment.any((u) => u['unit_id'] == unit['unit_id']);
    final isElectricity = unit['provider_code'] == 'ESCOM';
    final tenant = unit['tenant'] as Map<String, dynamic>?;

    return GestureDetector(
      onTap: () => _toggleUnitSelection(unit),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.info.withAlpha(26)
              : (isDark ? AppColors.cardDark : AppColors.cardLight),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? AppColors.info
                : (isDark ? AppColors.borderDark : AppColors.borderLight),
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Checkbox(
              value: isSelected,
              onChanged: (_) => _toggleUnitSelection(unit),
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
                    '${unit['unit_name']} · ${unit['meter_number']}',
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  Text(
                    '${unit['property_name']}${tenant != null ? ' — ${tenant['name']}' : ' — vacant'}',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              unit['provider_code']?.toString() ?? '',
              style: TextStyle(
                fontSize: 12,
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPropertiesSection(bool isDark) {
    if (_ownedProperties.isEmpty) {
      return _buildEmptyState(isDark);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Your properties',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
            ),
            TextButton.icon(
              onPressed: () => _showAddPropertyDialog(),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        ..._ownedProperties.map((property) => _buildPropertyCard(property, isDark)),
      ],
    );
  }

  Widget _buildEmptyState(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        children: [
          Icon(
            Icons.apartment_outlined,
            size: 56,
            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
          ),
          const SizedBox(height: 16),
          const Text(
            'No properties yet',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
          ),
          const SizedBox(height: 8),
          Text(
            'Add your Airbnb or rental properties with unit meters to enable bulk payments.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () => _showAddPropertyDialog(),
            icon: const Icon(Icons.add),
            label: const Text('Add Property'),
          ),
        ],
      ),
    );
  }

  Widget _buildPropertyCard(Map<String, dynamic> property, bool isDark) {
    final units = List<Map<String, dynamic>>.from(property['units'] ?? []);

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
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            property['name']?.toString() ?? '',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16),
          ),
          Text(
            '${property['address'] ?? ''} · ${units.length} units',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _showAddUnitDialog(property),
                icon: const Icon(Icons.door_front_door_outlined, size: 16),
                label: const Text('Add unit'),
              ),
            ],
          ),
          if (units.isNotEmpty) ...[
            const SizedBox(height: 12),
            const Divider(),
            ...units.map((unit) {
              final hasMeter = (unit['meter_number']?.toString() ?? '').isNotEmpty;
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        unit['unit_name']?.toString() ?? '',
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ),
                    Text(
                      hasMeter ? unit['meter_number'].toString() : 'No meter',
                      style: TextStyle(
                        fontSize: 12,
                        color: hasMeter
                            ? (isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight)
                            : Colors.orange,
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  void _showAddPropertyDialog() {
    final nameController = TextEditingController();
    final addressController = TextEditingController();
    final districtController = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Property'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: nameController,
                decoration: const InputDecoration(labelText: 'Property name *'),
              ),
              TextField(
                controller: addressController,
                decoration: const InputDecoration(labelText: 'Address *'),
              ),
              TextField(
                controller: districtController,
                decoration: const InputDecoration(labelText: 'District'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              if (nameController.text.trim().isEmpty || addressController.text.trim().isEmpty) {
                messenger.showSnackBar(
                  const SnackBar(content: Text('Name and address are required')),
                );
                return;
              }
              Navigator.pop(ctx);
              final result = await ApiService.createLandlordProperty({
                'name': nameController.text.trim(),
                'address': addressController.text.trim(),
                if (districtController.text.trim().isNotEmpty)
                  'district': districtController.text.trim(),
              });
              if (!mounted) return;
              if (result['success'] == true) {
                messenger.showSnackBar(const SnackBar(content: Text('Property created')));
                _loadData();
              } else {
                messenger.showSnackBar(
                  SnackBar(content: Text(result['error']?.toString() ?? 'Failed to create property')),
                );
              }
            },
            child: const Text('Create'),
          ),
        ],
      ),
    );
  }

  void _showAddUnitDialog(Map<String, dynamic> property) {
    final unitNameController = TextEditingController();
    final meterController = TextEditingController();
    var providerCode = 'ESCOM';
    final messenger = ScaffoldMessenger.of(context);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('Add Unit — ${property['name']}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: unitNameController,
                  decoration: const InputDecoration(labelText: 'Unit name *'),
                ),
                TextField(
                  controller: meterController,
                  decoration: const InputDecoration(labelText: 'Meter / account number *'),
                  keyboardType: TextInputType.number,
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: providerCode,
                  decoration: const InputDecoration(labelText: 'Provider'),
                  items: const [
                    DropdownMenuItem(value: 'ESCOM', child: Text('ESCOM')),
                    DropdownMenuItem(value: 'LWB', child: Text('Lilongwe Water Board')),
                    DropdownMenuItem(value: 'BWB', child: Text('Blantyre Water Board')),
                    DropdownMenuItem(value: 'NRWB', child: Text('Northern Region Water Board')),
                  ],
                  onChanged: (v) => setDialogState(() => providerCode = v ?? 'ESCOM'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                if (unitNameController.text.trim().isEmpty || meterController.text.trim().isEmpty) {
                  messenger.showSnackBar(
                    const SnackBar(content: Text('Unit name and meter number are required')),
                  );
                  return;
                }
                Navigator.pop(ctx);
                final result = await ApiService.addLandlordUnit(
                  property['id'].toString(),
                  {
                    'unit_name': unitNameController.text.trim(),
                    'meter_number': meterController.text.trim(),
                    'provider_code': providerCode,
                  },
                );
                if (!mounted) return;
                if (result['success'] == true) {
                  messenger.showSnackBar(const SnackBar(content: Text('Unit added')));
                  _loadData();
                } else {
                  messenger.showSnackBar(
                    SnackBar(content: Text(result['detail']?.toString() ?? result['error']?.toString() ?? 'Failed')),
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

  void _showPaymentMethodSheet() async {
    if (_selectedTotal <= 0) {
      final ready = await _showAmountEntryDialog();
      if (ready != true || !mounted) return;
    }

    if (!mounted) return;
    final total = _selectedTotal;
    showModalBottomSheet<void>(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) {
        final isDark = Theme.of(context).brightness == Brightness.dark;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Pay rental utilities',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                Text(
                  '${_selectedUnitsForPayment.length} units · MWK ${NumberFormat('#,###').format(total)} (+ 4% fee)',
                  style: TextStyle(
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                  ),
                ),
                const SizedBox(height: 20),
                ListTile(
                  leading: const Icon(Icons.phone_android, color: AppColors.primary),
                  title: const Text('Mobile money / card'),
                  subtitle: const Text('One PayChangu checkout for all units'),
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
                  subtitle: const Text('Pay instantly from your SmartPay wallet'),
                  onTap: total > 0
                      ? () {
                          Navigator.pop(context);
                          _startWalletPayment();
                        }
                      : null,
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
                children: _selectedUnitsForPayment.map<Widget>((unit) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                unit['unit_name']?.toString() ?? '',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              Text(
                                '${unit['property_name']} · ${unit['meter_number']}',
                                style: const TextStyle(fontSize: 12),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(
                          width: 120,
                          child: TextFormField(
                            initialValue: '${unit['payment_amount'] ?? 0}',
                            decoration: const InputDecoration(
                              prefixText: 'MWK ',
                              contentPadding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                            ),
                            keyboardType: TextInputType.number,
                            onChanged: (value) {
                              setDialogState(() {
                                unit['payment_amount'] = double.tryParse(value) ?? 0;
                              });
                              setState(() {});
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
    if (_selectedTotal <= 0) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm payment'),
        content: Text(
          'Pay MWK ${NumberFormat('#,###').format(_selectedTotal)} (+ platform fee) '
          'for ${_selectedUnitsForPayment.length} units via PayChangu?',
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

    final result = await ApiService.createLandlordPayment(
      {'meters': _unitsPayload()},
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
    final unitCount = result['meter_count'] as int? ?? _selectedUnitsForPayment.length;
    final provider = models.Provider(
      code: 'RENTAL',
      name: 'Rental Bulk Payment',
      type: 'rental',
      accountLabel: 'Units',
    );

    setState(() => _selectedUnitsForPayment.clear());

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
          orgBulkMeterCount: unitCount,
        ),
      ),
    );

    if (mounted) _loadData();
  }

  Future<void> _startWalletPayment() async {
    if (_selectedTotal <= 0) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pay from wallet'),
        content: Text(
          'Charge your wallet for MWK ${NumberFormat('#,###').format(_selectedTotal)} '
          '(+ platform fee) across ${_selectedUnitsForPayment.length} units?',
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

    final result = await ApiService.createLandlordPayment(
      {'meters': _unitsPayload()},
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
    setState(() => _selectedUnitsForPayment.clear());
    _loadData();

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
              Text('Tokens issued for ${tokens.length} units.'),
              const SizedBox(height: 12),
              ...tokens.map((entry) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${entry['unit_name'] ?? entry['property_name'] ?? ''} · ${entry['meter_number']}',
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
}
