import 'package:flutter/material.dart';

import '../models/models.dart';
import '../utils/theme.dart';
import '../widgets/fintech_components.dart';

/// Every ESCOM and water-board biller SmartPay can pay.
/// Live provider records override these names when the API returns them.
class UtilityBillers {
  static final List<Provider> catalog = [
    Provider(code: 'ESCOM', name: 'ESCOM Prepaid', type: 'electricity', accountLabel: 'Meter Number'),
    Provider(code: 'ESCOM_POSTPAID', name: 'ESCOM Postpaid', type: 'electricity', accountLabel: 'Account Number'),
    Provider(code: 'LWB', name: 'Lilongwe Water Board (Postpaid)', type: 'water', accountLabel: 'Account Number'),
    Provider(code: 'LWB_PREPAID', name: 'Lilongwe Water Board (Prepaid)', type: 'water', accountLabel: 'Meter Number'),
    Provider(code: 'BWB', name: 'Blantyre Water Board (Postpaid)', type: 'water', accountLabel: 'Account Number'),
    Provider(code: 'BWB_PREPAID', name: 'Blantyre Water Board (Prepaid)', type: 'water', accountLabel: 'Meter Number'),
    Provider(code: 'NRWB', name: 'Northern Region Water Board (Postpaid)', type: 'water', accountLabel: 'Account Number'),
    Provider(code: 'NRWB_PREPAID', name: 'Northern Region Water Board (Prepaid)', type: 'water', accountLabel: 'Meter Number'),
    Provider(code: 'DSTV', name: 'DStv', type: 'tv', accountLabel: 'Smart Card Number'),
    Provider(code: 'GOTV', name: 'GOtv', type: 'tv', accountLabel: 'IUC Number'),
    Provider(code: 'STARTIMES', name: 'StarTimes', type: 'tv', accountLabel: 'Smart Card Number'),
    Provider(code: 'MRA', name: 'Malawi Revenue Authority', type: 'tax', accountLabel: 'PRN or TPIN'),
  ];

  static List<Provider> ofType(String type, [List<Provider> loaded = const []]) {
    final merged = <String, Provider>{
      for (final provider in catalog)
        if (provider.type == type) provider.code: provider,
    };
    for (final provider in loaded) {
      if (provider.type == type && provider.isActive && provider.code.isNotEmpty) {
        merged[provider.code] = provider;
      }
    }
    final order = [for (final provider in catalog) provider.code];
    final options = merged.values.toList();
    options.sort((a, b) {
      final aIndex = order.indexOf(a.code);
      final bIndex = order.indexOf(b.code);
      if (aIndex == -1 && bIndex == -1) return a.name.compareTo(b.name);
      if (aIndex == -1) return 1;
      if (bIndex == -1) return -1;
      return aIndex.compareTo(bIndex);
    });
    return options;
  }

  static List<Provider> electricityAndWater([List<Provider> loaded = const []]) {
    return [
      ...ofType('electricity', loaded),
      ...ofType('water', loaded),
    ];
  }
}

/// Lets the user pick one ESCOM or water-board product before the pay screen.
Future<Provider?> showUtilityOptionsSheet(
  BuildContext context, {
  required String title,
  required String subtitle,
  required List<Provider> providers,
}) {
  final isDark = Theme.of(context).brightness == Brightness.dark;
  return showModalBottomSheet<Provider>(
    context: context,
    isScrollControlled: true,
    backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
    ),
    builder: (ctx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Theme.of(ctx).dividerColor,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(title, style: Theme.of(ctx).textTheme.headlineMedium?.copyWith(fontSize: 22)),
              const SizedBox(height: 4),
              Text(subtitle, style: Theme.of(ctx).textTheme.bodySmall),
              const SizedBox(height: 12),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: providers.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (_, index) {
                    final provider = providers[index];
                    return FintechCard(
                      padding: const EdgeInsets.all(14),
                      onTap: () => Navigator.pop(ctx, provider),
                      interactive: true,
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(provider.name, style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontSize: 15)),
                                if (provider.accountLabel != null)
                                  Text(provider.accountLabel!, style: Theme.of(ctx).textTheme.bodySmall),
                              ],
                            ),
                          ),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
