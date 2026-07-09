import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import '../models/models.dart';
import '../utils/app_error.dart';
import '../utils/theme.dart';
import '../widgets/error_states.dart';
import '../widgets/fintech_components.dart';
import 'buy_token_screen.dart';

class SubscriptionsTab extends StatefulWidget {
  const SubscriptionsTab({super.key});

  @override
  State<SubscriptionsTab> createState() => _SubscriptionsTabState();
}

class _SubscriptionsTabState extends State<SubscriptionsTab> {
  List<Subscription> _subscriptions = [];
  bool _loading = true;
  AppError? _error;

  @override
  void initState() {
    super.initState();
    _loadSubscriptions();
  }

  Future<void> _loadSubscriptions() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final subscriptions = await ApiService.getSubscriptions();
      if (mounted) {
        setState(() {
          _subscriptions = subscriptions;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is ApiException ? e.error : AppError.fromException(e);
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('TV Subscriptions'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            onPressed: _showAddSubscription,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadSubscriptions,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ListView(
                    children: [
                      SizedBox(
                        height: MediaQuery.of(context).size.height * 0.65,
                        child: AppErrorView(error: _error!, onRetry: _loadSubscriptions),
                      ),
                    ],
                  )
                : _subscriptions.isEmpty
                ? _buildEmptyState(isDark)
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      // Expiring Soon Section
                      ..._buildExpiringSection(isDark),
                      // All Subscriptions
                      const FintechSectionLabel(title: 'Your Subscriptions'),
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
      Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: FintechBanner(
          type: FintechBannerType.warning,
          icon: Icons.warning_amber_rounded,
          title: 'Expiring Soon',
          message: '${expiringSoon.length} subscription(s) need renewal',
          child: Column(
            children: expiringSoon.map<Widget>((sub) => Padding(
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
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                  TextButton(
                    onPressed: () => _renewSubscription(sub),
                    child: const Text('Renew'),
                  ),
                ],
              ),
            )).toList(),
          ),
        ),
      ),
    ];
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: FintechEmptyState(
        icon: Icons.tv_off_outlined,
        title: 'No subscriptions yet',
        subtitle: 'Add your DStv or GOtv subscription',
        action: ElevatedButton.icon(
          onPressed: _showAddSubscription,
          icon: const Icon(Icons.add),
          label: const Text('Add Subscription'),
        ),
      ),
    );
  }

  Widget _buildSubscriptionCard(Subscription sub, bool isDark) {
    final isExpired = sub.expiresAt != null && sub.expiresAt!.isBefore(DateTime.now());
    final daysLeft = sub.expiresAt?.difference(DateTime.now()).inDays;

    String statusText;

    if (isExpired) {
      statusText = 'Expired';
    } else if (daysLeft != null && daysLeft <= 3) {
      statusText = '$daysLeft days left';
    } else if (daysLeft != null && daysLeft <= 7) {
      statusText = '$daysLeft days left';
    } else {
      statusText = 'Active';
    }

    final isDstv = sub.providerCode.toLowerCase().contains('dstv');

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: FintechCard(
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
                    child: const Icon(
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
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          sub.packageName ?? 'Standard Package',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  FintechStatusBadge(status: statusText),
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
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          sub.accountNumber,
                          style: AppTypography.mono(
                            fontWeight: FontWeight.w600,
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
                            style: Theme.of(context).textTheme.labelSmall,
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
      ),
    );
  }

  Future<void> _showAddSubscription() async {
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
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: FintechCard(
        onTap: () {
          Navigator.pop(context);
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => BuyTokenScreen(provider: provider),
            ),
          );
        },
        accentColor: AppColors.tv,
        interactive: true,
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.tv.withAlpha(26),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.tv, color: AppColors.tv),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(
                provider.name,
                style: Theme.of(context).textTheme.titleMedium,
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
