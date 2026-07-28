import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../theme/app_theme.dart';

class PresetAmountsWidget extends StatelessWidget {
  final double? selectedAmount;
  final Function(double) onAmountSelected;

  const PresetAmountsWidget({
    required this.selectedAmount,
    required this.onAmountSelected,
    super.key,
  });

  static const List<double> _presets = [1000, 2000, 5000, 10000];

  @override
  Widget build(BuildContext context) {
    return Row(
      children: _presets
          .map(
            (amount) => Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: amount != _presets.last ? 8 : 0,
                ),
                child: _PresetChip(
                  amount: amount,
                  isSelected: selectedAmount == amount,
                  onTap: () => onAmountSelected(amount),
                ),
              ),
            ),
          )
          .toList(),
    );
  }
}

class _PresetChip extends StatelessWidget {
  final double amount;
  final bool isSelected;
  final VoidCallback onTap;

  const _PresetChip({
    required this.amount,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: isSelected ? AppTheme.primary : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppTheme.primary : const Color(0xFFE0E0E0),
            width: isSelected ? 2 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: AppTheme.primary.withAlpha(51),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Column(
          children: [
            Text(
              _formatK(amount),
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: isSelected ? Colors.white : const Color(0xFF1A1A1A),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            Text(
              'MWK',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 10,
                fontWeight: FontWeight.w500,
                color: isSelected
                    ? Colors.white.withAlpha(204)
                    : AppTheme.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatK(double amount) {
    if (amount >= 1000) return '${(amount / 1000).toStringAsFixed(0)}K';
    return amount.toStringAsFixed(0);
  }
}
