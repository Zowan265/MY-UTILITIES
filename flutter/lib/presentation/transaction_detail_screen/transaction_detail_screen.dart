import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/app_theme.dart';
import '../../widgets/status_badge_widget.dart';
import '../../services/receipt_service.dart';
import '../../services/transaction_service.dart';

class TransactionDetailScreen extends StatefulWidget {
  final Map<String, dynamic> transaction;

  const TransactionDetailScreen({required this.transaction, super.key});

  @override
  State<TransactionDetailScreen> createState() =>
      _TransactionDetailScreenState();
}

class _TransactionDetailScreenState extends State<TransactionDetailScreen> {
  bool _isDownloading = false;

  Future<void> _downloadReceipt() async {
    setState(() => _isDownloading = true);
    try {
      // Use TransactionModel if available, otherwise build one from map
      final txModel = widget.transaction['txModel'] as TransactionModel?;
      if (txModel != null) {
        await ReceiptService.instance.downloadReceipt(txModel);
      } else {
        // Build a minimal TransactionModel from the map
        final amount =
            (widget.transaction['amount'] as num?)?.toDouble() ?? 0.0;
        final tx = TransactionModel(
          id:
              widget.transaction['txId'] as String? ??
              DateTime.now().millisecondsSinceEpoch.toString(),
          userId: '',
          service: widget.transaction['service'] as String? ?? 'Transaction',
          description:
              widget.transaction['description'] as String? ?? 'Payment',
          accountRef: widget.transaction['account'] as String? ?? '-',
          amount: amount.abs(),
          category: widget.transaction['category'] as String? ?? 'other',
          txStatus: _statusToString(
            widget.transaction['status'] as TransactionStatus?,
          ),
          txRef: widget.transaction['txId'] as String?,
          token: widget.transaction['token'] as String?,
          queuedOffline: false,
          createdAt: DateTime.now(),
        );
        await ReceiptService.instance.downloadReceipt(tx);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Receipt downloaded successfully',
              style: GoogleFonts.plusJakartaSans(fontSize: 13),
            ),
            backgroundColor: AppTheme.success,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Failed to download receipt',
              style: GoogleFonts.plusJakartaSans(fontSize: 13),
            ),
            backgroundColor: AppTheme.error,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isDownloading = false);
    }
  }

  String _statusToString(TransactionStatus? status) {
    switch (status) {
      case TransactionStatus.success:
        return 'success';
      case TransactionStatus.failed:
        return 'failed';
      default:
        return 'pending';
    }
  }

  @override
  Widget build(BuildContext context) {
    final String service =
        widget.transaction['service'] as String? ?? 'Transaction';
    final String description =
        widget.transaction['description'] as String? ?? 'Payment';
    final String account = widget.transaction['account'] as String? ?? '-';
    final double amount =
        (widget.transaction['amount'] as num?)?.toDouble() ?? 0;
    final String timeLabel = widget.transaction['timeLabel'] as String? ?? '-';
    final TransactionStatus status =
        widget.transaction['status'] as TransactionStatus? ??
        TransactionStatus.success;
    final IconData icon =
        widget.transaction['icon'] as IconData? ?? Icons.receipt_rounded;
    final Color iconColor =
        widget.transaction['iconColor'] as Color? ?? AppTheme.primary;
    final Color iconBg =
        widget.transaction['iconBg'] as Color? ?? AppTheme.primaryContainer;
    final String txId =
        widget.transaction['txId'] as String? ??
        'TXN${DateTime.now().millisecondsSinceEpoch}';
    final String? token = widget.transaction['token'] as String?;

    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(
          'Transaction Details',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 17,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1A1A1A),
          ),
        ),
        actions: [
          IconButton(icon: const Icon(Icons.share_outlined), onPressed: () {}),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // Status card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(24),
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
              child: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: iconBg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: iconColor, size: 30),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    service,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF1A1A1A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      color: AppTheme.textMuted,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'MWK ${_formatAmount(amount.abs())}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 32,
                      fontWeight: FontWeight.w800,
                      color: amount < 0
                          ? const Color(0xFF1A1A1A)
                          : AppTheme.success,
                      letterSpacing: -1,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(height: 12),
                  StatusBadgeWidget(status: status),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Details card
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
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
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Transaction Details',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF1A1A1A),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _DetailRow(
                    label: 'Transaction ID',
                    value: txId,
                    copyable: true,
                  ),
                  _DetailRow(label: 'Service', value: service),
                  _DetailRow(label: 'Account / Meter', value: account),
                  _DetailRow(label: 'Date & Time', value: timeLabel),
                  _DetailRow(
                    label: 'Amount',
                    value: 'MWK ${_formatAmount(amount.abs())}',
                  ),
                  if (token != null && token.isNotEmpty)
                    _DetailRow(label: 'Token', value: token),
                  _DetailRow(
                    label: 'Status',
                    value: status == TransactionStatus.success
                        ? 'Successful'
                        : status == TransactionStatus.pending
                        ? 'Pending'
                        : 'Failed',
                    isLast: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            // Action buttons
            if (status == TransactionStatus.success) ...[
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {},
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(
                    'Repeat Transaction',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
            ],
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: _isDownloading ? null : _downloadReceipt,
                icon: _isDownloading
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.download_outlined, size: 18),
                label: Text(
                  _isDownloading ? 'Generating PDF...' : 'Download Receipt',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.primary,
                  side: BorderSide(color: AppTheme.primary.withAlpha(128)),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  String _formatAmount(double amount) {
    final intPart = amount.toInt();
    final s = intPart.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buffer.write(',');
      buffer.write(s[i]);
    }
    buffer.write('.00');
    return buffer.toString();
  }
}

class _DetailRow extends StatelessWidget {
  final String label;
  final String value;
  final bool copyable;
  final bool isLast;

  const _DetailRow({
    required this.label,
    required this.value,
    this.copyable = false,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                width: 120,
                child: Text(
                  label,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: AppTheme.textMuted,
                  ),
                ),
              ),
              Expanded(
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Flexible(
                      child: Text(
                        value,
                        textAlign: TextAlign.right,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1A1A1A),
                        ),
                      ),
                    ),
                    if (copyable) ...[
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: () {
                          Clipboard.setData(ClipboardData(text: value));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Copied to clipboard'),
                              duration: Duration(seconds: 1),
                            ),
                          );
                        },
                        child: Icon(
                          Icons.copy_rounded,
                          size: 14,
                          color: AppTheme.primary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
        if (!isLast) Divider(height: 1, color: const Color(0xFFF0F0F0)),
      ],
    );
  }
}
