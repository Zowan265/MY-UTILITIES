import 'dart:convert';
import 'dart:io' if (dart.library.io) 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:universal_html/html.dart' as html;
import '../services/transaction_service.dart';

class CsvExportService {
  static Future<void> exportTransactions(
    List<TransactionModel> transactions,
  ) async {
    final buffer = StringBuffer();
    // Header row
    buffer.writeln(
      'Date,Service,Account,Amount (MWK),Status,Category,Reference',
    );
    // Data rows
    for (final tx in transactions) {
      final row = [
        _escapeCsv(tx.timeLabel),
        _escapeCsv(tx.service),
        _escapeCsv(tx.accountRef),
        tx.amount.toStringAsFixed(2),
        _escapeCsv(tx.txStatus),
        _escapeCsv(tx.category),
        _escapeCsv(tx.txRef ?? tx.id),
      ].join(',');
      buffer.writeln(row);
    }

    final csvContent = buffer.toString();
    final fileName =
        'smartpay_transactions_${DateTime.now().millisecondsSinceEpoch}.csv';

    if (kIsWeb) {
      final bytes = utf8.encode(csvContent);
      final blob = html.Blob([bytes], 'text/csv');
      final url = html.Url.createObjectUrlFromBlob(blob);
      final anchor = html.AnchorElement(href: url)
        ..setAttribute('download', fileName)
        ..click();
      html.Url.revokeObjectUrl(url);
    } else {
      final directory = await getApplicationDocumentsDirectory();
      final file = File('${directory.path}/$fileName');
      await file.writeAsString(csvContent);
    }
  }

  static String _escapeCsv(String value) {
    if (value.contains(',') || value.contains('"') || value.contains('\n')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }
}
