import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../../models/models.dart';
import '../../theme/app_theme.dart';
import '../status_badge_widget.dart';

class RecentTransactionsWidget extends StatelessWidget {
  final List<Transaction> transactions;
  final VoidCallback? onViewAll;
  final void Function(Transaction)? onTap;

  const RecentTransactionsWidget({
    super.key,
    required this.transactions,
    this.onViewAll,
    this.onTap,
  });

  IconData _iconFor(String code) {
    if (code.contains('ESCOM')) return Icons.bolt_rounded;
    if (code.contains('LWB') || code.contains('BWB') || code.contains('NRWB')) {
      return Icons.water_drop_rounded;
    }
    if (code.contains('DSTV') || code.contains('GOTV') || code.contains('STAR')) {
      return Icons.tv_rounded;
    }
    if (code.contains('MRA')) return Icons.account_balance_rounded;
    return Icons.receipt_rounded;
  }

  Color _colorFor(String code) {
    if (code.contains('ESCOM')) return const Color(0xFFF59E0B);
    if (code.contains('LWB') || code.contains('BWB') || code.contains('NRWB')) {
      return const Color(0xFF3B82F6);
    }
    if (code.contains('DSTV') || code.contains('GOTV')) return const Color(0xFF8B5CF6);
    return AppTheme.primary;
  }

  Color _bgFor(String code) {
    if (code.contains('ESCOM')) return const Color(0xFFFFFBEB);
    if (code.contains('LWB') || code.contains('BWB') || code.contains('NRWB')) {
      return const Color(0xFFEFF6FF);
    }
    if (code.contains('DSTV') || code.contains('GOTV')) return const Color(0xFFF5F3FF);
    return AppTheme.primaryContainer;
  }

  TransactionStatus _status(String s) {
    switch (s) {
      case 'success':
        return TransactionStatus.success;
      case 'failed':
        return TransactionStatus.failed;
      default:
        return TransactionStatus.pending;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Text(
                    'Recent Transactions',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF1A1A1A),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFF10B981),
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
              if (onViewAll != null)
                GestureDetector(
                  onTap: onViewAll,
                  child: Text(
                    'View all',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      color: AppTheme.primary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (transactions.isEmpty)
            Container(
              padding: const EdgeInsets.all(32),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Center(
                child: Column(
                  children: [
                    Icon(Icons.receipt_long_outlined, size: 40, color: AppTheme.textMuted.withAlpha(140)),
                    const SizedBox(height: 10),
                    Text(
                      'Your first bill is waiting — it only takes a moment.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        color: AppTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(13),
                    blurRadius: 16,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: transactions.length,
                separatorBuilder: (_, __) => const Divider(
                  height: 1,
                  indent: 72,
                  color: Color(0xFFF0F0F0),
                ),
                itemBuilder: (context, index) {
                  final tx = transactions[index];
                  final icon = _iconFor(tx.providerCode);
                  final iconColor = _colorFor(tx.providerCode);
                  final iconBg = _bgFor(tx.providerCode);

                  return GestureDetector(
                    onTap: onTap != null ? () => onTap!(tx) : null,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
                            child: Icon(icon, color: iconColor, size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  tx.providerCode.replaceAll('_', ' '),
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF1A1A1A),
                                  ),
                                ),
                                Text(
                                  tx.accountNumber,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    color: AppTheme.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                'MWK ${NumberFormat('#,##0').format(tx.amount)}',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  fontFeatures: const [FontFeature.tabularFigures()],
                                ),
                              ),
                              const SizedBox(height: 4),
                              StatusBadgeWidget(status: _status(tx.status)),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
