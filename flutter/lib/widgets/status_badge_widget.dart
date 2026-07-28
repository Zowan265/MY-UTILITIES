import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../theme/app_theme.dart';

enum TransactionStatus { success, pending, failed }

class StatusBadgeWidget extends StatelessWidget {
  final TransactionStatus status;

  const StatusBadgeWidget({required this.status, super.key});

  @override
  Widget build(BuildContext context) {
    Color bg;
    Color fg;
    String label;

    switch (status) {
      case TransactionStatus.success:
        bg = AppTheme.success.withAlpha(31);
        fg = AppTheme.success;
        label = 'Success';
        break;
      case TransactionStatus.pending:
        bg = AppTheme.pending.withAlpha(31);
        fg = AppTheme.pending;
        label = 'Pending';
        break;
      case TransactionStatus.failed:
        bg = AppTheme.error.withAlpha(31);
        fg = AppTheme.error;
        label = 'Failed';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: fg,
          letterSpacing: 0.2,
        ),
      ),
    );
  }
}
