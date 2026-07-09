import 'package:flutter/material.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../utils/app_error.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import '../widgets/error_states.dart';
import '../widgets/fintech_components.dart';
import 'buy_token_screen.dart';

class SavedAccountsScreen extends StatefulWidget {
  const SavedAccountsScreen({super.key});

  @override
  State<SavedAccountsScreen> createState() => _SavedAccountsScreenState();
}

class _SavedAccountsScreenState extends State<SavedAccountsScreen> {
  List<SavedAccount> _accounts = [];
  List<Provider> _providers = [];
  bool _loading = true;
  AppError? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        ApiService.getSavedAccounts(),
        ApiService.getProviders(),
      ]);
      if (!mounted) return;
      setState(() {
        _accounts = results[0] as List<SavedAccount>;
        _providers = results[1] as List<Provider>;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ApiException ? e.error : AppError.fromException(e);
        _loading = false;
      });
    }
  }

  Provider? _providerFor(SavedAccount account) {
    try {
      return _providers.firstWhere((p) => p.code == account.providerCode);
    } catch (_) {
      return null;
    }
  }

  IconData _iconForType(String? type) {
    switch (type) {
      case 'electricity':
        return Icons.bolt;
      case 'water':
        return Icons.water_drop;
      case 'tv':
        return Icons.tv;
      default:
        return Icons.account_balance_wallet_outlined;
    }
  }

  Color _colorForType(String? type) {
    switch (type) {
      case 'electricity':
        return AppColors.electricity;
      case 'water':
        return AppColors.water;
      case 'tv':
        return AppColors.tv;
      default:
        return AppColors.primary;
    }
  }

  Future<void> _deleteAccount(SavedAccount account) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete saved meter?'),
        content: Text(
          'Remove ${account.nickname ?? account.accountNumber} from saved accounts?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete', style: TextStyle(color: AppColors.error)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    final res = await ApiService.deleteSavedAccount(account.id);
    if (!mounted) return;
    if (res['success'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Account removed')),
      );
      await _load();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['error']?.toString() ?? 'Delete failed'),
          backgroundColor: AppColors.error,
        ),
      );
    }
  }

  Future<void> _showAddDialog() async {
    String? selectedCode =
        _providers.isNotEmpty ? _providers.first.code : null;
    final accountCtrl = TextEditingController();
    final nicknameCtrl = TextEditingController();

    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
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
                  const Text(
                    'Add saved meter',
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    value: selectedCode,
                    decoration: const InputDecoration(labelText: 'Provider'),
                    items: _providers
                        .map(
                          (p) => DropdownMenuItem(
                            value: p.code,
                            child: Text(p.name),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setModalState(() => selectedCode = v),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: accountCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Meter / account number',
                    ),
                    keyboardType: TextInputType.text,
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: nicknameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nickname (optional)',
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: () async {
                      if (selectedCode == null ||
                          accountCtrl.text.trim().isEmpty) {
                        return;
                      }
                      final res = await ApiService.createSavedAccount(
                        providerCode: selectedCode!,
                        accountNumber: accountCtrl.text.trim(),
                        nickname: nicknameCtrl.text.trim().isEmpty
                            ? null
                            : nicknameCtrl.text.trim(),
                      );
                      if (ctx.mounted) {
                        Navigator.pop(ctx, res['success'] == true);
                      }
                    },
                    child: const Text('Save'),
                  ),
                ],
              );
            },
          ),
        );
      },
    );

    accountCtrl.dispose();
    nicknameCtrl.dispose();

    if (saved == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Account saved')),
      );
      await _load();
    }
  }

  void _payWithAccount(SavedAccount account, Provider? provider) {
    final p = provider ??
        Provider(
          code: account.providerCode,
          name: account.providerCode,
          type: 'electricity',
        );
    AppNavigation.push(
      context,
      BuyTokenScreen(
        provider: p,
        prefilledAccount: account.accountNumber,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Saved Meters'),
        centerTitle: false,
        actions: [
          IconButton(
            icon: const Icon(Icons.add_circle_outline),
            onPressed: _providers.isEmpty ? null : _showAddDialog,
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              color: AppColors.primary,
              child: _error != null
                  ? ListView(
                      children: [
                        SizedBox(
                          height: MediaQuery.sizeOf(context).height * 0.6,
                          child: AppErrorView(error: _error!, onRetry: _load),
                        ),
                      ],
                    )
                  : _accounts.isEmpty
                  ? ListView(
                      children: [
                        SizedBox(height: MediaQuery.sizeOf(context).height * 0.15),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          child: FintechEmptyState(
                            icon: Icons.bookmark_border,
                            title: 'No saved meters yet',
                            subtitle: 'Save meters for faster payments',
                            action: ElevatedButton.icon(
                              onPressed:
                                  _providers.isEmpty ? null : _showAddDialog,
                              icon: const Icon(Icons.add),
                              label: const Text('Add meter'),
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        FintechSectionLabel(title: '${_accounts.length} saved'),
                        const SizedBox(height: 4),
                        Text(
                          'Tap to pay · swipe actions via menu',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const SizedBox(height: 12),
                        ..._accounts.map((account) {
                          final provider = _providerFor(account);
                          final type = provider?.type;
                          final color = _colorForType(type);
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: FintechCard(
                              onTap: () => _payWithAccount(account, provider),
                              accentColor: color,
                              interactive: true,
                              child: Row(
                                children: [
                                  Container(
                                    width: 48,
                                    height: 48,
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.15),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      _iconForType(type),
                                      color: color,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          account.nickname ??
                                              account.customerName ??
                                              'Saved meter',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleMedium,
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          '${account.providerCode} · ${account.accountNumber}',
                                          style: Theme.of(context).textTheme.bodySmall,
                                        ),
                                      ],
                                    ),
                                  ),
                                  PopupMenuButton<String>(
                                    onSelected: (v) {
                                      if (v == 'delete') {
                                        _deleteAccount(account);
                                      } else if (v == 'pay') {
                                        _payWithAccount(account, provider);
                                      }
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                        value: 'pay',
                                        child: Text('Pay now'),
                                      ),
                                      PopupMenuItem(
                                        value: 'delete',
                                        child: Text('Delete'),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
            ),
    );
  }
}
