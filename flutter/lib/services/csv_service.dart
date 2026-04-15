import 'dart:io';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import '../models/models.dart';

class CsvService {
  static Future<String> exportTransactions(List<Transaction> transactions) async {
    final buffer = StringBuffer();
    
    // CSV Header
    buffer.writeln('ID,Provider,Account Number,Amount,Status,Reference,Token,Date');
    
    // Data rows
    for (final tx in transactions) {
      buffer.writeln(
        '${tx.id},'
        '${tx.providerCode},'
        '${tx.accountNumber},'
        '${tx.amount},'
        '${tx.status},'
        '${tx.reference ?? ""},'
        '${tx.token ?? ""},'
        '${tx.createdAt.toIso8601String()}'
      );
    }
    
    // Save to file
    final directory = await getApplicationDocumentsDirectory();
    final timestamp = DateTime.now().millisecondsSinceEpoch;
    final file = File('${directory.path}/transactions_$timestamp.csv');
    await file.writeAsString(buffer.toString());
    
    return file.path;
  }

  static Future<void> shareTransactions(List<Transaction> transactions) async {
    final filePath = await exportTransactions(transactions);
    await Share.shareXFiles(
      [XFile(filePath)],
      subject: 'My Utilities Transactions',
      text: 'Here are my utility transactions',
    );
  }
}
