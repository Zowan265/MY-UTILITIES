import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import './transaction_service.dart';

// Web-only import
// ignore: avoid_web_libraries_in_flutter
import 'receipt_downloader_stub.dart'
    if (dart.library.html) 'receipt_downloader_web.dart'
    if (dart.library.io) 'receipt_downloader_io.dart';

class ReceiptService {
  static ReceiptService? _instance;
  static ReceiptService get instance => _instance ??= ReceiptService._();
  ReceiptService._();

  /// Generate PDF bytes for a transaction receipt
  Future<Uint8List> generateReceiptPdf(TransactionModel tx) async {
    final pdf = pw.Document();

    final primaryColor = PdfColor.fromHex('#4F46E5');
    final successColor = PdfColor.fromHex('#10B981');
    final failColor = PdfColor.fromHex('#EF4444');
    final pendingColor = PdfColor.fromHex('#F59E0B');
    final greyColor = PdfColor.fromHex('#6B7280');
    final lightGrey = PdfColor.fromHex('#F9FAFB');

    final statusColor = tx.txStatus == 'success'
        ? successColor
        : tx.txStatus == 'failed'
        ? failColor
        : pendingColor;

    final statusLabel = tx.txStatus == 'success'
        ? 'Successful'
        : tx.txStatus == 'failed'
        ? 'Failed'
        : 'Pending';

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              // Header
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(24),
                decoration: pw.BoxDecoration(
                  color: primaryColor,
                  borderRadius: pw.BorderRadius.circular(12),
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.center,
                  children: [
                    pw.Text(
                      'SmartPay',
                      style: pw.TextStyle(
                        fontSize: 28,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.white,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Text(
                      'Payment Receipt',
                      style: pw.TextStyle(fontSize: 14, color: PdfColors.white),
                    ),
                  ],
                ),
              ),
              pw.SizedBox(height: 24),

              // Status badge
              pw.Center(
                child: pw.Container(
                  padding: const pw.EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 8,
                  ),
                  decoration: pw.BoxDecoration(
                    color: statusColor,
                    borderRadius: pw.BorderRadius.circular(20),
                  ),
                  child: pw.Text(
                    statusLabel,
                    style: pw.TextStyle(
                      color: PdfColors.white,
                      fontWeight: pw.FontWeight.bold,
                      fontSize: 14,
                    ),
                  ),
                ),
              ),
              pw.SizedBox(height: 16),

              // Amount
              pw.Center(
                child: pw.Text(
                  'MWK ${tx.formattedAmount}',
                  style: pw.TextStyle(
                    fontSize: 36,
                    fontWeight: pw.FontWeight.bold,
                    color: primaryColor,
                  ),
                ),
              ),
              pw.SizedBox(height: 8),
              pw.Center(
                child: pw.Text(
                  tx.service,
                  style: pw.TextStyle(fontSize: 16, color: greyColor),
                ),
              ),
              pw.SizedBox(height: 24),

              // Details box
              pw.Container(
                width: double.infinity,
                padding: const pw.EdgeInsets.all(20),
                decoration: pw.BoxDecoration(
                  color: lightGrey,
                  borderRadius: pw.BorderRadius.circular(12),
                  border: pw.Border.all(color: PdfColor.fromHex('#E5E7EB')),
                ),
                child: pw.Column(
                  children: [
                    _buildDetailRow(
                      'Transaction ID',
                      tx.txRef ?? tx.id,
                      greyColor,
                      primaryColor,
                    ),
                    _buildDivider(),
                    _buildDetailRow(
                      'Service',
                      tx.service,
                      greyColor,
                      primaryColor,
                    ),
                    _buildDivider(),
                    _buildDetailRow(
                      'Description',
                      tx.description,
                      greyColor,
                      primaryColor,
                    ),
                    _buildDivider(),
                    _buildDetailRow(
                      'Account / Meter',
                      tx.accountRef,
                      greyColor,
                      primaryColor,
                    ),
                    _buildDivider(),
                    _buildDetailRow(
                      'Category',
                      _capitalize(tx.category),
                      greyColor,
                      primaryColor,
                    ),
                    _buildDivider(),
                    _buildDetailRow(
                      'Date & Time',
                      _formatDate(tx.createdAt),
                      greyColor,
                      primaryColor,
                    ),
                    _buildDivider(),
                    _buildDetailRow(
                      'Amount',
                      'MWK ${tx.formattedAmount}',
                      greyColor,
                      primaryColor,
                    ),
                    if (tx.token != null) ...[
                      _buildDivider(),
                      _buildDetailRow(
                        'Token',
                        tx.token!,
                        greyColor,
                        primaryColor,
                      ),
                    ],
                  ],
                ),
              ),
              pw.SizedBox(height: 24),

              // Footer
              pw.Center(
                child: pw.Text(
                  'Thank you for using SmartPay',
                  style: pw.TextStyle(fontSize: 12, color: greyColor),
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Center(
                child: pw.Text(
                  'smartpay.mw | support@smartpay.mw',
                  style: pw.TextStyle(fontSize: 10, color: greyColor),
                ),
              ),
            ],
          );
        },
      ),
    );

    return pdf.save();
  }

  pw.Widget _buildDetailRow(
    String label,
    String value,
    PdfColor labelColor,
    PdfColor valueColor,
  ) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 8),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: pw.TextStyle(fontSize: 12, color: labelColor)),
          pw.Flexible(
            child: pw.Text(
              value,
              textAlign: pw.TextAlign.right,
              style: pw.TextStyle(
                fontSize: 12,
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.black,
              ),
            ),
          ),
        ],
      ),
    );
  }

  pw.Widget _buildDivider() {
    return pw.Divider(color: PdfColor.fromHex('#E5E7EB'), height: 1);
  }

  String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  String _formatDate(DateTime dt) {
    final months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final hour = dt.hour > 12
        ? dt.hour - 12
        : dt.hour == 0
        ? 12
        : dt.hour;
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    final min = dt.minute.toString().padLeft(2, '0');
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}, $hour:$min $ampm';
  }

  /// Download the receipt PDF
  Future<void> downloadReceipt(TransactionModel tx) async {
    final bytes = await generateReceiptPdf(tx);
    final filename = 'SmartPay_Receipt_${tx.txRef ?? tx.id}.pdf';
    await downloadPdfBytes(bytes, filename);
  }
}
