import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import '../models/models.dart';
import '../utils/theme.dart';
import 'buy_token_screen.dart';

class SubscriptionsTab extends StatefulWidget {
  const SubscriptionsTab({super.key});

  @override
  State<SubscriptionsTab> createState() => _SubscriptionsTabState();
}

class _SubscriptionsTabState extends State<SubscriptionsTab> {
  List<Subscription> _subscriptions = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadSubscriptions();
  }

  Future<void> _loadSubscriptions() async {
    setState(() => _loading = true);
    final subscriptions = await ApiService.getSubscriptions();
    if (mounted) {
      setState(() {
        _subscriptions = subscriptions;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text('TV Subscriptions'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: () => _showAddSubscription(context),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadSubscriptions,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _subscriptions.isEmpty
                ? _buildEmptyState(isDark)
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      // Expiring Soon Section
                      ..._buildExpiringSection(isDark),
                      // All Subscriptions
                      Text(
                        'Your Subscriptions',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ..._subscriptions
                          .map<Widget>((sub) => _buildSubscriptionCard(sub, isDark)),
                    ],
                  ),
      ),
    );
  }

  List<Widget> _buildExpiringSection(bool isDark) {
    final expiringSoon = _subscriptions.where((s) {
      if (s.expiresAt == null) return false;
      final daysLeft = s.expiresAt!.difference(DateTime.now()).inDays;
      return daysLeft <= 7 && daysLeft >= 0;
    }).toList();

    if (expiringSoon.isEmpty) return [];

    return [
      Container(
        padding: const EdgeInsets.all(16),
        margin: const EdgeInsets.only(bottom: 20),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.warning.withAlpha(51), AppColors.warning.withAlpha(26)],
          ),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.warning.withAlpha(77)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: AppColors.warning),
                const SizedBox(width: 8),
                Text(
                  'Expiring Soon',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppColors.warning,
                    fontSize: 16,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ...expiringSoon.map<Widget>((sub) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        sub.packageName ?? sub.providerCode,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      Text(
                        sub.accountNumber,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                        ),
                      ),
                    ],
                  ),
                  TextButton(
                    onPressed: () => _renewSubscription(sub),
                    child: const Text('Renew'),
                  ),
                ],
              ),
            )),
          ],
        ),
      ),
    ];
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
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
              Icons.tv_off_outlined,
              size: 64,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'No subscriptions yet',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            'Add your DStv or GOtv subscription',
            style: TextStyle(
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: () => _showAddSubscription(context),
            icon: const Icon(Icons.add),
            label: const Text('Add Subscription'),
          ),
        ],
      ),
    );
  }

  Widget _buildSubscriptionCard(Subscription sub, bool isDark) {
    final isExpired = sub.expiresAt != null && sub.expiresAt!.isBefore(DateTime.now());
    final daysLeft = sub.expiresAt != null 
        ? sub.expiresAt!.difference(DateTime.now()).inDays 
        : null;

    Color statusColor;
    String statusText;
    IconData statusIcon;

    if (isExpired) {
      statusColor = AppColors.error;
      statusText = 'Expired';
      statusIcon = Icons.error_outline;
    } else if (daysLeft != null && daysLeft <= 3) {
      statusColor = AppColors.error;
      statusText = '$daysLeft days left';
      statusIcon = Icons.warning_amber_rounded;
    } else if (daysLeft != null && daysLeft <= 7) {
      statusColor = AppColors.warning;
      statusText = '$daysLeft days left';
      statusIcon = Icons.schedule;
    } else {
      statusColor = AppColors.success;
      statusText = 'Active';
      statusIcon = Icons.check_circle_outline;
    }

    final isDstv = sub.providerCode.toLowerCase().contains('dstv');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.tv.withAlpha(26),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.tv,
                    color: AppColors.tv,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        isDstv ? 'DStv' : 'GOtv',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 18,
                        ),
                      ),
                      Text(
                        sub.packageName ?? 'Standard Package',
                        style: TextStyle(
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: statusColor.withAlpha(26),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(statusIcon, size: 16, color: statusColor),
                      const SizedBox(width: 4),
                      Text(
                        statusText,
                        style: TextStyle(
                          color: statusColor,
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Divider(
            height: 1,
            color: isDark ? AppColors.borderDark : AppColors.borderLight,
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Smart Card',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        sub.accountNumber,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
                if (sub.expiresAt != null)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Expires',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          DateFormat('MMM d, yyyy').format(sub.expiresAt!),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ElevatedButton(
                  onPressed: () => _renewSubscription(sub),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: isExpired ? AppColors.error : AppColors.primary,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  ),
                  child: Text(isExpired ? 'Reactivate' : 'Renew'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showAddSubscription(BuildContext context) async {
    final providers = await ApiService.getProviders();
    final tvProviders = providers.where((p) => p.type == 'tv').toList();

    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => _AddSubscriptionSheet(providers: tvProviders),
    );
  }

  void _renewSubscription(Subscription sub) async {
    final providers = await ApiService.getProviders();
    final provider = providers.firstWhere(
      (p) => p.code.toLowerCase() == sub.providerCode.toLowerCase(),
      orElse: () => Provider(code: sub.providerCode, name: sub.providerCode, type: 'tv'),
    );

    if (!mounted) return;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => BuyTokenScreen(
          provider: provider,
          prefilledAccount: sub.accountNumber,
        ),
      ),
    );
  }
}

class _AddSubscriptionSheet extends StatefulWidget {
  final List<Provider> providers;

  const _AddSubscriptionSheet({required this.providers});

  @override
  State<_AddSubscriptionSheet> createState() => _AddSubscriptionSheetState();
}

class _AddSubscriptionSheetState extends State<_AddSubscriptionSheet> {
  Provider? _selectedProvider;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: isDark ? AppColors.borderDark : AppColors.borderLight,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Add TV Subscription',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Select your TV provider to continue',
            style: TextStyle(
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
          const SizedBox(height: 24),
          ...widget.providers
              .map<Widget>((provider) => _buildProviderOption(provider, isDark)),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  Widget _buildProviderOption(Provider provider, bool isDark) {
    final isSelected = _selectedProvider?.code == provider.code;

    return GestureDetector(
      onTap: () {
        Navigator.pop(context);
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => BuyTokenScreen(provider: provider),
          ),
        );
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
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.tv.withAlpha(26),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.tv, color: AppColors.tv),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                provider.name,
                style: const TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 16,
                ),
              ),
            ),
            Icon(
              Icons.chevron_right,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ],
        ),
      ),
    );
  }
}
