import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../theme/app_theme.dart';
import '../../../widgets/status_badge_widget.dart';
import '../../../services/transaction_service.dart';
import '../../transaction_detail_screen/transaction_detail_screen.dart';

class RecentTransactionsWidget extends StatefulWidget {
  const RecentTransactionsWidget({super.key});

  @override
  State<RecentTransactionsWidget> createState() =>
      _RecentTransactionsWidgetState();
}

class _RecentTransactionsWidgetState extends State<RecentTransactionsWidget> {
  List<TransactionModel> _transactions = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadTransactions();
    _subscribeRealtime();
  }

  @override
  void dispose() {
    TransactionService.instance.unsubscribeRealtime();
    super.dispose();
  }

  Future<void> _loadTransactions() async {
    setState(() => _isLoading = true);
    final txs = await TransactionService.instance.fetchTransactions();
    if (mounted) {
      setState(() {
        _transactions = txs.take(5).toList();
        _isLoading = false;
      });
    }
  }

  void _subscribeRealtime() {
    TransactionService.instance.subscribeRealtime(
      onInsert: (tx) {
        if (mounted) {
          setState(() {
            _transactions.insert(0, tx);
            if (_transactions.length > 5) {
              _transactions = _transactions.take(5).toList();
            }
          });
        }
      },
      onUpdate: (tx) {
        if (mounted) {
          setState(() {
            final idx = _transactions.indexWhere((t) => t.id == tx.id);
            if (idx >= 0) _transactions[idx] = tx;
          });
        }
      },
      onDelete: (id) {
        if (mounted) {
          setState(() => _transactions.removeWhere((t) => t.id == id));
        }
      },
    );
  }

  IconData _iconForCategory(String category) {
    switch (category) {
      case 'electricity':
        return Icons.bolt_rounded;
      case 'water':
        return Icons.water_drop_rounded;
      case 'tv':
        return Icons.tv_rounded;
      case 'airtime':
        return Icons.phone_android_rounded;
      default:
        return Icons.receipt_rounded;
    }
  }

  Color _iconColorForCategory(String category) {
    switch (category) {
      case 'electricity':
        return const Color(0xFFF59E0B);
      case 'water':
        return const Color(0xFF3B82F6);
      case 'tv':
        return const Color(0xFF8B5CF6);
      case 'airtime':
        return const Color(0xFF10B981);
      default:
        return AppTheme.primary;
    }
  }

  Color _iconBgForCategory(String category) {
    switch (category) {
      case 'electricity':
        return const Color(0xFFFFFBEB);
      case 'water':
        return const Color(0xFFEFF6FF);
      case 'tv':
        return const Color(0xFFF5F3FF);
      case 'airtime':
        return const Color(0xFFECFDF5);
      default:
        return AppTheme.primaryContainer;
    }
  }

  TransactionStatus _statusFromString(String s) {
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
    return Column(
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
                // Live indicator dot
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
            Text(
              'View all',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color: AppTheme.primary,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_isLoading)
          Container(
            height: 200,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Center(child: CircularProgressIndicator()),
          )
        else if (_transactions.isEmpty)
          Container(
            padding: const EdgeInsets.all(32),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Center(
              child: Text(
                'No transactions yet',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color: AppTheme.textMuted,
                ),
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
              itemCount: _transactions.length,
              separatorBuilder: (_, __) => const Divider(
                height: 1,
                indent: 72,
                color: Color(0xFFF0F0F0),
              ),
              itemBuilder: (context, index) {
                final tx = _transactions[index];
                final icon = _iconForCategory(tx.category);
                final iconColor = _iconColorForCategory(tx.category);
                final iconBg = _iconBgForCategory(tx.category);
                final status = _statusFromString(tx.txStatus);

                return GestureDetector(
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => TransactionDetailScreen(
                          transaction: {
                            'id': tx.id,
                            'service': tx.service,
                            'description': tx.description,
                            'account': tx.accountRef,
                            'amount': -tx.amount,
                            'timeLabel': tx.timeLabel,
                            'icon': icon,
                            'iconColor': iconColor,
                            'iconBg': iconBg,
                            'status': status,
                            'txId': tx.txRef ?? tx.id,
                            'category': tx.category,
                            'token': tx.token,
                            'txModel': tx,
                          },
                        ),
                      ),
                    );
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: iconBg,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(icon, color: iconColor, size: 20),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                tx.service,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF1A1A1A),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                tx.accountRef,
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
                              'MWK ${tx.formattedAmount}',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF1A1A1A),
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                            const SizedBox(height: 4),
                            StatusBadgeWidget(status: status),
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
    );
  }
}
