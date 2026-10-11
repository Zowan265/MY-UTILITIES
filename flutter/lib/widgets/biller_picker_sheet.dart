import 'package:flutter/material.dart';
import '../models/models.dart';
import '../utils/theme.dart';
import '../utils/utility_billers.dart';
import 'fintech_components.dart';

/// Center Pay FAB — opens a grouped biller picker sheet.
Future<void> showBillerPickerSheet(
  BuildContext context, {
  required List<Provider> providers,
  required void Function(Provider provider) onProviderSelected,
  VoidCallback? onTopUp,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;

  final known = <String, Provider>{for (final provider in providers) provider.code: provider};
  for (final provider in UtilityBillers.catalog) {
    known.putIfAbsent(provider.code, () => provider);
  }
  final all = known.values.toList();
  final order = [for (final provider in UtilityBillers.catalog) provider.code];
  int rank(Provider provider) {
    final index = order.indexOf(provider.code);
    return index == -1 ? order.length : index;
  }
  List<Provider> ofType(String type) {
    final matches = all.where((p) => p.type == type).toList();
    matches.sort((a, b) => rank(a).compareTo(rank(b)));
    return matches;
  }
  final electricity = ofType('electricity');
  final water = ofType('water');
  final tv = ofType('tv');
  final tax = ofType('tax');

  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
    ),
    builder: (ctx) {
      final bottomInset = MediaQuery.of(ctx).padding.bottom;
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.92,
        builder: (_, scrollController) {
          return Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Theme.of(ctx).dividerColor,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Pay a household bill',
                            style: Theme.of(ctx).textTheme.headlineMedium?.copyWith(fontSize: 22),
                          ),
                          Text(
                            'Top up the wallet, then pay electricity, water, TV, or tax.',
                            style: Theme.of(ctx).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: EdgeInsets.fromLTRB(16, 0, 16, bottomInset + 16),
                  children: [
                    if (onTopUp != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: FintechCard(
                          padding: const EdgeInsets.all(14),
                          onTap: () {
                            Navigator.pop(ctx);
                            onTopUp();
                          },
                          accentColor: AppColors.primary,
                          interactive: true,
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: AppColors.primary.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(13),
                                ),
                                child: const Icon(Icons.account_balance_wallet_rounded, color: AppColors.primary, size: 22),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Top up wallet',
                                      style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontSize: 14.5),
                                    ),
                                    Text(
                                      'Add money before a token or bill payment',
                                      style: Theme.of(ctx).textTheme.bodySmall,
                                    ),
                                  ],
                                ),
                              ),
                              Icon(Icons.chevron_right, color: Theme.of(ctx).textTheme.bodySmall?.color),
                            ],
                          ),
                        ),
                      ),
                    if (electricity.isNotEmpty)
                      _BillerSection(
                        title: 'Electricity',
                        icon: Icons.bolt,
                        color: AppColors.electricity,
                        providers: electricity,
                        onTap: (p) {
                          Navigator.pop(ctx);
                          onProviderSelected(p);
                        },
                      ),
                    if (water.isNotEmpty)
                      _BillerSection(
                        title: 'Water',
                        icon: Icons.water_drop,
                        color: AppColors.water,
                        providers: water,
                        onTap: (p) {
                          Navigator.pop(ctx);
                          onProviderSelected(p);
                        },
                      ),
                    if (tv.isNotEmpty)
                      _BillerSection(
                        title: 'TV packages',
                        icon: Icons.live_tv,
                        color: AppColors.tv,
                        providers: tv,
                        onTap: (p) {
                          Navigator.pop(ctx);
                          onProviderSelected(p);
                        },
                      ),
                    if (tax.isNotEmpty)
                      _BillerSection(
                        title: 'Tax & household extras',
                        icon: Icons.account_balance,
                        color: AppColors.tax,
                        providers: tax,
                        onTap: (p) {
                          Navigator.pop(ctx);
                          onProviderSelected(p);
                        },
                      ),
                    if (all.isEmpty)
                      const Padding(
                        padding: EdgeInsets.all(32),
                        child: FintechEmptyState(
                          icon: Icons.search_off,
                          title: 'No providers available',
                          subtitle: 'Pull to refresh or try again later',
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        },
      );
    },
  );
}

class _BillerSection extends StatelessWidget {
  const _BillerSection({
    required this.title,
    required this.icon,
    required this.color,
    required this.providers,
    required this.onTap,
  });

  final String title;
  final IconData icon;
  final Color color;
  final List<Provider> providers;
  final void Function(Provider) onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 10),
          child: Row(
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 8),
              Text(
                title.toUpperCase(),
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
              ),
            ],
          ),
        ),
        ...providers.map(
          (p) => Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: FintechCard(
              padding: const EdgeInsets.all(14),
              onTap: () => onTap(p),
              accentColor: color,
              interactive: true,
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: color.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(icon, color: color, size: 22),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.name,
                          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 14.5),
                        ),
                        if (p.accountLabel != null)
                          Text(
                            p.accountLabel!,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                    ),
                  ),
                  Icon(
                    Icons.chevron_right,
                    color: Theme.of(context).textTheme.bodySmall?.color,
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
