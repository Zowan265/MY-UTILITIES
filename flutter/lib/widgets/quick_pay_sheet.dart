import 'dart:ui';
import 'package:flutter/material.dart';
import '../models/models.dart';
import '../screens/buy_token_screen.dart';
import '../services/api_service.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';

const _waterBoardCodes = ['LWB', 'BWB', 'NRWB'];

final _fallbackProviders = <String, Provider>{
  'ESCOM': Provider(
    code: 'ESCOM',
    name: 'ESCOM Prepaid',
    type: 'electricity',
    accountLabel: 'Meter Number',
  ),
  'MRA': Provider(
    code: 'MRA',
    name: 'Malawi Revenue Authority',
    type: 'tax',
    accountLabel: 'TPIN',
  ),
  'LWB': Provider(
    code: 'LWB',
    name: 'Lilongwe Water Board',
    type: 'water',
    accountLabel: 'Account Number',
  ),
  'BWB': Provider(
    code: 'BWB',
    name: 'Blantyre Water Board',
    type: 'water',
    accountLabel: 'Account Number',
  ),
  'NRWB': Provider(
    code: 'NRWB',
    name: 'Northern Region Water Board',
    type: 'water',
    accountLabel: 'Account Number',
  ),
};

Provider resolveProvider(String code, List<Provider> providers) {
  for (final p in providers) {
    if (p.code.toUpperCase() == code.toUpperCase()) return p;
  }
  // Legacy aliases
  if (code == 'LWB') {
    for (final p in providers) {
      if (p.code == 'LLWB') return p;
    }
  }
  return _fallbackProviders[code] ??
      Provider(code: code, name: code, type: 'utility');
}

/// Opens a glass bottom sheet with ESCOM, MRA, and water board shortcuts.
Future<void> showQuickPaySheet(BuildContext context) async {
  final providers = await ApiService.getProviders();

  if (!context.mounted) return;

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => _QuickPaySheet(
      providers: providers,
      onSelect: (code) {
        Navigator.pop(sheetContext);
        final provider = resolveProvider(code, providers);
        AppNavigation.push(context, BuyTokenScreen(provider: provider));
      },
    ),
  );
}

class _QuickPaySheet extends StatelessWidget {
  const _QuickPaySheet({
    required this.providers,
    required this.onSelect,
  });

  final List<Provider> providers;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bottomInset = MediaQuery.of(context).padding.bottom;

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
        child: Container(
          padding: EdgeInsets.fromLTRB(20, 12, 20, 16 + bottomInset),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: isDark
                  ? [
                      Colors.white.withValues(alpha: 0.12),
                      const Color(0xFF18181B).withValues(alpha: 0.94),
                    ]
                  : [
                      Colors.white.withValues(alpha: 0.92),
                      Colors.white.withValues(alpha: 0.88),
                    ],
            ),
            border: Border(
              top: BorderSide(
                color: Colors.white.withValues(alpha: isDark ? 0.2 : 0.7),
              ),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: isDark ? AppColors.borderDark : AppColors.borderLight,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                'Quick pay',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                  color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Choose a biller to pay now',
                style: TextStyle(
                  fontSize: 13,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(
                    child: _QuickPayTile(
                      label: 'ESCOM',
                      subtitle: 'Electricity',
                      icon: Icons.bolt_rounded,
                      color: AppColors.electricity,
                      isDark: isDark,
                      onTap: () => onSelect('ESCOM'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _QuickPayTile(
                      label: 'MRA',
                      subtitle: 'Tax · TPIN',
                      icon: Icons.receipt_long_rounded,
                      color: AppColors.tax,
                      isDark: isDark,
                      onTap: () => onSelect('MRA'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              Text(
                'Water boards',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.4,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
              const SizedBox(height: 10),
              ..._waterBoardCodes.map((code) {
                final p = resolveProvider(code, providers);
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _WaterBoardRow(
                    name: p.name,
                    code: code,
                    isDark: isDark,
                    onTap: () => onSelect(code),
                  ),
                );
              }),
            ],
          ),
        ),
      ),
    );
  }
}

class _QuickPayTile extends StatelessWidget {
  const _QuickPayTile({
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.isDark,
    required this.onTap,
  });

  final String label;
  final String subtitle;
  final IconData icon;
  final Color color;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Ink(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: color.withValues(alpha: isDark ? 0.14 : 0.1),
            border: Border.all(color: color.withValues(alpha: 0.25)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(icon, color: color, size: 24),
              ),
              const SizedBox(height: 12),
              Text(
                label,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WaterBoardRow extends StatelessWidget {
  const _WaterBoardRow({
    required this.name,
    required this.code,
    required this.isDark,
    required this.onTap,
  });

  final String name;
  final String code;
  final bool isDark;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: AppColors.water.withValues(alpha: isDark ? 0.1 : 0.07),
            border: Border.all(
              color: isDark ? AppColors.borderDark : AppColors.borderLight,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.water.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(Icons.water_drop_rounded, color: AppColors.water, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 14,
                        color: isDark ? AppColors.textPrimaryDark : AppColors.textPrimaryLight,
                      ),
                    ),
                    Text(
                      code,
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: isDark ? AppColors.textTertiaryDark : AppColors.textTertiaryLight,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
