import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../utils/app_error.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import '../utils/utility_billers.dart';
import '../widgets/error_states.dart';
import '../widgets/fintech_components.dart';
import 'buy_token_screen.dart';

class OrganizationTab extends StatefulWidget {
  const OrganizationTab({super.key});

  @override
  State<OrganizationTab> createState() => _OrganizationTabState();
}

class _OrganizationTabState extends State<OrganizationTab> {
  List<Map<String, dynamic>> _organizations = [];
  Map<String, dynamic>? _selectedOrg;
  Map<String, dynamic>? _orgDetails;
  List<SavedAccount> _accounts = [];
  List<Provider> _providers = [];
  List<dynamic> _groups = [];
  List<Map<String, dynamic>> _pendingSplits = [];
  bool _loading = true;
  AppError? _error;
  final List<Map<String, dynamic>> _selectedMetersForPayment = [];

  List<Map<String, dynamic>> get _chequeRequests {
    return List<Map<String, dynamic>>.from(_orgDetails?['cheque_requests'] ?? []);
  }

  List<Provider> get _meterProviders => UtilityBillers.electricityAndWater(_providers);

  @override
  void initState() {
    super.initState();
    _loadHub();
  }

  Future<void> _loadHub() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        ApiService.getSavedAccounts(),
        ApiService.getProviders(),
        ApiService.getPaymentGroups(),
        ApiService.getPendingSplitBills(),
      ]);
      List<Map<String, dynamic>> orgs = [];
      try {
        orgs = List<Map<String, dynamic>>.from(await ApiService.getMyOrganizations());
      } catch (_) {
        orgs = [];
      }
      if (!mounted) return;
      setState(() {
        _accounts = results[0] as List<SavedAccount>;
        _providers = results[1] as List<Provider>;
        _groups = results[2] as List<dynamic>;
        _pendingSplits = List<Map<String, dynamic>>.from(results[3] as List);
        _organizations = orgs;
        _loading = false;
        if (orgs.isNotEmpty) {
          _selectedOrg = orgs[0];
        }
      });
      if (orgs.isNotEmpty) {
        _loadOrgDetails(orgs[0]['id']);
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ApiException ? e.error : AppError.fromException(e);
        _loading = false;
      });
    }
  }

  Future<void> _loadOrganizations() => _loadHub();

  Future<void> _loadOrgDetails(String orgId) async {
    try {
      final details = await ApiService.getOrganizationDetails(orgId);
      if (mounted) {
        setState(() => _orgDetails = details);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e is ApiException ? e.error.message : 'Could not load organisation details')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_loading) {
      return const Scaffold(
        backgroundColor: Colors.transparent,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Family & teams'),
      ),
      body: _error != null
          ? AppErrorView(error: _error!, onRetry: _loadHub)
          : RefreshIndicator(
              onRefresh: _loadHub,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    'Pay Mum’s meter, split with roommates, or cover the whole house — no company needed.',
                    style: TextStyle(
                      color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_pendingSplits.isNotEmpty) ...[
                    const FintechSectionLabel(title: 'Your share due'),
                    const SizedBox(height: 12),
                    ..._pendingSplits.map(_buildPendingSplitCard),
                    const SizedBox(height: 24),
                  ],
                  Row(
                    children: [
                      const Expanded(child: FintechSectionLabel(title: 'People & meters you pay for')),
                      TextButton.icon(
                        onPressed: _providers.isEmpty ? null : _showAddFamilyMeterDialog,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildHouseholdMeters(isDark),
                  const SizedBox(height: 24),
                  Row(
                    children: [
                      const Expanded(child: FintechSectionLabel(title: 'Household groups')),
                      TextButton.icon(
                        onPressed: _showCreateGroupDialog,
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('Start'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _buildHouseholdGroups(isDark),
                  const SizedBox(height: 24),
                  const FintechSectionLabel(title: 'Property managers'),
                  const SizedBox(height: 12),
                  if (_organizations.isEmpty)
                    FintechCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Pay several meters in one request',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Register the property, add each ESCOM or water meter, tick the ones due, and submit one payment for all of them.',
                            style: TextStyle(
                              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                            ),
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: _showRegisterDialog,
                            child: const Text('Register property'),
                          ),
                        ],
                      ),
                    )
                  else
                    _buildOrganizationContent(isDark),
                ],
              ),
            ),
      floatingActionButton: _selectedMetersForPayment.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: () => _showChequeRequestDialog(),
              icon: const Icon(Icons.receipt_long),
              label: Text('Pay ${_selectedMetersForPayment.length} meters'),
              backgroundColor: AppColors.primary,
            )
          : null,
    );
  }

  Widget _buildPendingSplitCard(Map<String, dynamic> bill) {
    final remaining = (bill['my_remaining'] as num?)?.toDouble() ?? 0;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: FintechCard(
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(bill['group_name']?.toString() ?? 'Split bill', style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(
                    '${bill['provider_code'] ?? ''} · remaining MWK ${NumberFormat('#,###').format(remaining)}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            ElevatedButton(
              onPressed: remaining <= 0 ? null : () => _contributePending(bill),
              child: const Text('Pay share'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHouseholdMeters(bool isDark) {
    if (_accounts.isEmpty) {
      return FintechEmptyState(
        icon: Icons.home_outlined,
        title: 'No household meters yet',
        subtitle: 'Save Mum’s ESCOM or a rental meter and pay it in one tap.',
        action: ElevatedButton.icon(
          onPressed: _providers.isEmpty ? null : _showAddFamilyMeterDialog,
          icon: const Icon(Icons.add),
          label: const Text('Add a family meter'),
        ),
      );
    }
    return Column(
      children: _accounts.map((account) {
        Provider? provider;
        try {
          provider = _providers.firstWhere((p) => p.code == account.providerCode);
        } catch (_) {
          provider = null;
        }
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: FintechCard(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(account.nickname ?? 'Unnamed meter', style: const TextStyle(fontWeight: FontWeight.w600)),
                      Text(
                        '${account.providerCode} · ${account.accountNumber}',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                        ),
                      ),
                    ],
                  ),
                ),
                ElevatedButton(
                  onPressed: () => _payForAccount(account, provider),
                  child: const Text('Pay now'),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildHouseholdGroups(bool isDark) {
    if (_groups.isEmpty) {
      return const FintechEmptyState(
        icon: Icons.groups_outlined,
        title: 'Split bills with family or roommates',
        subtitle: 'Create a group, add people by phone, then split a meter when the bill is due.',
      );
    }
    return Column(
      children: _groups.map<Widget>((raw) {
        final group = Map<String, dynamic>.from(raw as Map);
        final members = List.from(group['members'] ?? []);
        final meters = List.from(group['meters'] ?? []);
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: FintechCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(group['name']?.toString() ?? 'Group', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16)),
                Text(
                  '${group['group_type'] ?? 'household'} · ${members.length} people · ${group['split_method'] ?? 'equal'} split',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                  ),
                ),
                if (meters.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: meters.map<Widget>((m) {
                      final meter = Map<String, dynamic>.from(m as Map);
                      return Chip(
                        label: Text('${meter['name'] ?? ''} · ${meter['meter_number'] ?? ''}'),
                        visualDensity: VisualDensity.compact,
                      );
                    }).toList(),
                  ),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(onPressed: () => _showAddMemberDialog(group), child: const Text('Add person')),
                    TextButton(onPressed: () => _showAddGroupMeterDialog(group), child: const Text('Add meter')),
                    TextButton(onPressed: () => _showCreateSplitDialog(group), child: const Text('Split a bill')),
                  ],
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  void _payForAccount(SavedAccount account, Provider? provider) {
    final p = provider ??
        Provider(code: account.providerCode, name: account.providerCode, type: 'electricity');
    AppNavigation.push(
      context,
      BuyTokenScreen(provider: p, prefilledAccount: account.accountNumber),
    );
  }

  Future<void> _contributePending(Map<String, dynamic> bill) async {
    final amount = (bill['my_remaining'] as num?)?.toDouble() ?? 0;
    if (amount <= 0) return;
    final result = await ApiService.contributeToSplitBill(bill['bill_id'].toString(), amount);
    if (!mounted) return;
    if (result['success'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Your share is paid from wallet')));
      _loadHub();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result['error']?.toString() ?? 'Top up your wallet first')),
      );
    }
  }

  Widget _buildOrganizationContent(bool isDark) {
    return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Organization Selector
            if (_organizations.length > 1) ...[
              const FintechSectionLabel(title: 'Select Organization'),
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
                  const Expanded(
                    child: FintechSectionLabel(title: 'Property meters'),
                  ),
                  TextButton.icon(
                    onPressed: () => _showAddMeterDialog(),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Add meter'),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Add every meter on the property. Tick the ones to pay, enter an amount for each, and submit them together.',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
              if ((_orgDetails?['organization']?['status'] ?? _selectedOrg?['status']) != 'approved') ...[
                const SizedBox(height: 8),
                const Text(
                  'Combined payment opens after an admin approves this property. You can add the meters now.',
                  style: TextStyle(fontSize: 12, color: AppColors.warning),
                ),
              ],
              const SizedBox(height: 12),
              _buildMetersList(isDark),
              const SizedBox(height: 24),

              // Pending Requests
              if (_chequeRequests.isNotEmpty) ...[
                const FintechSectionLabel(title: 'Combined payments'),
                const SizedBox(height: 12),
                _buildPendingRequests(isDark),
              ],
            ],
          ],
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
    return FintechStatusBadge(status: status);
  }

  Widget _buildOrgInfoCard(bool isDark) {
    final org = _orgDetails?['organization'] ?? _selectedOrg;

    return FintechCard(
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
                  NumberFormat('#,###').format(org?['credit_limit'] ?? 0),
                  isDark,
                  isMoney: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoItem(String label, String value, bool isDark, {bool isMoney = false}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: Theme.of(context).textTheme.labelSmall),
        const SizedBox(height: 2),
        isMoney
            ? FintechMoneyText(amount: value, fontSize: 14)
            : Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    );
  }

  Widget _buildMetersList(bool isDark) {
    final meters = List<Map<String, dynamic>>.from(_orgDetails?['meters'] ?? []);

    if (meters.isEmpty) {
      return const FintechEmptyState(
        icon: Icons.speed_outlined,
        title: 'No meters added yet',
      );
    }

    return Column(
      children: meters.map<Widget>((meter) {
        final isSelected = _selectedMetersForPayment.any((m) => m['meter_number'] == meter['meter_number']);
        final isElectricity = meter['meter_type'] == 'electricity';

        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: FintechCard(
            onTap: () => _toggleMeterSelection(meter),
            accentColor: isSelected ? AppColors.info : null,
            interactive: isSelected,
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
    final requests = _chequeRequests;

    return Column(
      children: requests.map<Widget>((req) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: FintechCard(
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
                    Row(
                      children: [
                        Text(
                          '${(req['meters'] as List?)?.length ?? 0} meters • ',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        FintechMoneyText(
                          amount: NumberFormat('#,###').format(req['total_amount'] ?? 0),
                          fontSize: 12,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              _buildStatusBadge(req['status'] ?? 'pending'),
            ],
          ),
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

  void _showAddFamilyMeterDialog() {
    String? selectedCode = _providers.isNotEmpty ? _providers.first.code : null;
    final accountCtrl = TextEditingController();
    final nicknameCtrl = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
          ),
          child: StatefulBuilder(
            builder: (context, setModalState) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Add a family meter', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: selectedCode,
                    decoration: const InputDecoration(labelText: 'Provider'),
                    items: _providers
                        .map((p) => DropdownMenuItem(value: p.code, child: Text(p.name)))
                        .toList(),
                    onChanged: (v) => setModalState(() => selectedCode = v),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: accountCtrl,
                    decoration: const InputDecoration(labelText: 'Meter / account number'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nicknameCtrl,
                    decoration: const InputDecoration(labelText: 'Nickname (e.g. Mum’s house)'),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () async {
                      final code = selectedCode;
                      final number = accountCtrl.text.trim();
                      if (code == null || number.isEmpty) return;
                      Navigator.pop(ctx);
                      final res = await ApiService.createSavedAccount(
                        providerCode: code,
                        accountNumber: number,
                        nickname: nicknameCtrl.text.trim().isEmpty ? number : nicknameCtrl.text.trim(),
                      );
                      if (!mounted) return;
                      if (res['success'] == true || res['id'] != null) {
                        messenger.showSnackBar(const SnackBar(content: Text('Meter saved')));
                        _loadHub();
                      } else {
                        messenger.showSnackBar(SnackBar(content: Text(res['error']?.toString() ?? 'Failed to save meter')));
                      }
                    },
                    child: const Text('Save meter'),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  void _showCreateGroupDialog() {
    final nameCtrl = TextEditingController();
    var groupType = 'household';
    var splitMethod = 'equal';
    final messenger = ScaffoldMessenger.of(context);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Start a household group'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Group name')),
              DropdownButtonFormField<String>(
                initialValue: groupType,
                items: const [
                  DropdownMenuItem(value: 'household', child: Text('Household')),
                  DropdownMenuItem(value: 'roommates', child: Text('Roommates')),
                  DropdownMenuItem(value: 'community', child: Text('Community')),
                ],
                onChanged: (v) => setDialogState(() => groupType = v ?? 'household'),
              ),
              DropdownButtonFormField<String>(
                initialValue: splitMethod,
                items: const [
                  DropdownMenuItem(value: 'equal', child: Text('Split equally')),
                  DropdownMenuItem(value: 'percentage', child: Text('By percentage')),
                ],
                onChanged: (v) => setDialogState(() => splitMethod = v ?? 'equal'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                if (name.isEmpty) return;
                Navigator.pop(ctx);
                final result = await ApiService.createPaymentGroup(name: name, groupType: groupType, splitMethod: splitMethod);
                if (!mounted) return;
                if (result['success'] == true || result['group'] != null) {
                  messenger.showSnackBar(const SnackBar(content: Text('Household group created')));
                  _loadHub();
                } else {
                  messenger.showSnackBar(SnackBar(content: Text(result['error']?.toString() ?? 'Failed')));
                }
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }

  void _showAddMemberDialog(Map<String, dynamic> group) {
    final nameCtrl = TextEditingController();
    final phoneCtrl = TextEditingController();
    final messenger = ScaffoldMessenger.of(context);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Add person to ${group['name'] ?? 'group'}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Name')),
            TextField(controller: phoneCtrl, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Phone')),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () async {
              final name = nameCtrl.text.trim();
              final phone = phoneCtrl.text.trim();
              if (name.isEmpty || phone.isEmpty) return;
              Navigator.pop(ctx);
              final result = await ApiService.addGroupMember(groupId: group['id'].toString(), name: name, phone: phone);
              if (!mounted) return;
              if (result['success'] == true || result['member'] != null) {
                messenger.showSnackBar(const SnackBar(content: Text('Person added')));
                _loadHub();
              } else {
                messenger.showSnackBar(SnackBar(content: Text(result['error']?.toString() ?? 'Failed')));
              }
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  void _showAddGroupMeterDialog(Map<String, dynamic> group) {
    final nameCtrl = TextEditingController();
    final meterCtrl = TextEditingController();
    var providerCode = 'ESCOM';
    final messenger = ScaffoldMessenger.of(context);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Add meter to group'),
          content: SingleChildScrollView(
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Name (e.g. House electricity)')),
              TextField(controller: meterCtrl, decoration: const InputDecoration(labelText: 'Meter number')),
              DropdownButtonFormField<String>(
                initialValue: providerCode,
                isExpanded: true,
                items: _meterProviders
                    .map((p) => DropdownMenuItem(value: p.code, child: Text(p.name)))
                    .toList(),
                onChanged: (v) => setDialogState(() => providerCode = v ?? 'ESCOM'),
              ),
            ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final name = nameCtrl.text.trim();
                final meter = meterCtrl.text.trim();
                if (name.isEmpty || meter.isEmpty) return;
                Navigator.pop(ctx);
                final result = await ApiService.addGroupMeter(
                  groupId: group['id'].toString(),
                  meterNumber: meter,
                  providerCode: providerCode,
                  name: name,
                );
                if (!mounted) return;
                if (result['success'] == true || result['meter'] != null) {
                  messenger.showSnackBar(const SnackBar(content: Text('Meter added')));
                  _loadHub();
                } else {
                  messenger.showSnackBar(SnackBar(content: Text(result['error']?.toString() ?? 'Failed')));
                }
              },
              child: const Text('Add'),
            ),
          ],
        ),
      ),
    );
  }

  void _showCreateSplitDialog(Map<String, dynamic> group) {
    final meters = List.from(group['meters'] ?? []);
    if (meters.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Add a meter to this group first')));
      return;
    }
    final amountCtrl = TextEditingController();
    var selected = '${meters.first['meter_number']}|${meters.first['provider_code']}';
    final messenger = ScaffoldMessenger.of(context);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Split a bill'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: selected,
                items: meters.map<DropdownMenuItem<String>>((m) {
                  final meter = Map<String, dynamic>.from(m as Map);
                  return DropdownMenuItem(
                    value: '${meter['meter_number']}|${meter['provider_code']}',
                    child: Text('${meter['name'] ?? ''} · ${meter['meter_number'] ?? ''}'),
                  );
                }).toList(),
                onChanged: (v) => setDialogState(() => selected = v ?? selected),
              ),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Total amount (MWK)'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                final amount = double.tryParse(amountCtrl.text.trim());
                if (amount == null || amount <= 0) return;
                final parts = selected.split('|');
                final members = List.from(group['members'] ?? []);
                final myPhone = ApiService.currentUser?.phone ?? '';
                final phones = members
                    .map((m) => Map<String, dynamic>.from(m as Map)['phone']?.toString().trim() ?? '')
                    .where((phone) => phone.isNotEmpty && phone != myPhone)
                    .toSet()
                    .toList();
                if (phones.isEmpty) {
                  messenger.showSnackBar(const SnackBar(
                    content: Text('Add a person with their SmartPay phone before splitting'),
                  ));
                  return;
                }
                Navigator.pop(ctx);
                final created = await ApiService.createSplitBillGroup(
                  name: group['name']?.toString() ?? 'Household',
                  memberPhones: phones,
                );
                if (!mounted) return;
                if (created['success'] != true) {
                  messenger.showSnackBar(SnackBar(content: Text(created['error']?.toString() ?? 'Could not start the split')));
                  return;
                }
                final splitGroupId = (created['group'] as Map)['id'].toString();
                final result = await ApiService.createSplitBill(
                  groupId: splitGroupId,
                  providerCode: parts.length > 1 ? parts[1] : 'ESCOM',
                  accountNumber: parts[0],
                  totalAmount: amount,
                  description: group['name']?.toString(),
                );
                if (!mounted) return;
                if (result['success'] == true) {
                  final missing = (created['members_not_found'] as List?)?.map((e) => e.toString()).toList() ?? [];
                  messenger.showSnackBar(SnackBar(
                    content: Text(
                      missing.isEmpty
                          ? 'Split created. Each person pays their share from the wallet.'
                          : 'Split created. These phones are not on SmartPay yet: ${missing.join(', ')}',
                    ),
                  ));
                  _loadHub();
                } else {
                  messenger.showSnackBar(SnackBar(content: Text(result['error']?.toString() ?? 'Failed')));
                }
              },
              child: const Text('Create split'),
            ),
          ],
        ),
      ),
    );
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
    final options = _meterProviders;
    String providerCode = options.first.code;
    String meterType = options.first.type;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Add meter'),
          content: SingleChildScrollView(
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: meterNumberController,
                decoration: const InputDecoration(labelText: 'Meter or account number'),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: providerCode,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Provider'),
                items: options
                    .map((p) => DropdownMenuItem(value: p.code, child: Text(p.name)))
                    .toList(),
                onChanged: (value) {
                  final picked = options.firstWhere((p) => p.code == value, orElse: () => options.first);
                  setDialogState(() {
                    providerCode = picked.code;
                    meterType = picked.type;
                  });
                },
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: locationNameController,
                decoration: const InputDecoration(labelText: 'Location (e.g. Flat 2, Area 47)'),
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
              onPressed: () async {
                if (meterNumberController.text.trim().isEmpty || locationNameController.text.trim().isEmpty) {
                  messenger.showSnackBar(const SnackBar(content: Text('Enter the meter number and a location')));
                  return;
                }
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
                    const SnackBar(content: Text('Meter added. Tick it with the others when you pay them together.')),
                  );
                } else {
                  messenger.showSnackBar(
                    SnackBar(content: Text(result['error']?.toString() ?? result['detail']?.toString() ?? 'Could not add meter')),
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
                            const SnackBar(content: Text('Combined payment submitted. An admin approves it, then each meter is paid.')),
                          );
                        } else {
                          messenger.showSnackBar(
                            SnackBar(content: Text(result['error']?.toString() ?? 'Could not submit the payment')),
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
