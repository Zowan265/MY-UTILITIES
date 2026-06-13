import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/models.dart';
import 'theme.dart';

/// Mobbin-style relative date label for activity grouping.
String transactionDateLabel(DateTime date) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(date.year, date.month, date.day);
  if (day == today) return 'Today';
  if (day == today.subtract(const Duration(days: 1))) return 'Yesterday';
  if (day.isAfter(today.subtract(const Duration(days: 7)))) {
    return DateFormat('EEEE').format(date);
  }
  return DateFormat('d MMM yyyy').format(date);
}

/// Groups transactions preserving list order within each day bucket.
List<MapEntry<String, List<Transaction>>> groupTransactionsByDate(
  List<Transaction> transactions,
) {
  final ordered = <String, List<Transaction>>{};
  final keys = <String>[];
  for (final txn in transactions) {
    final key = transactionDateLabel(txn.createdAt);
    if (!ordered.containsKey(key)) {
      ordered[key] = [];
      keys.add(key);
    }
    ordered[key]!.add(txn);
  }
  return keys.map((k) => MapEntry(k, ordered[k]!)).toList();
}

IconData providerIcon(String code) {
  final upper = code.toUpperCase();
  if (upper.contains('ESCOM') || upper.contains('ELEC')) return Icons.bolt_rounded;
  if (upper.contains('WATER') || upper.contains('LWB') || upper.contains('BWB')) {
    return Icons.water_drop_rounded;
  }
  if (upper.contains('MRA') || upper.contains('TAX')) return Icons.receipt_long_rounded;
  return Icons.tv_rounded;
}

Color providerAccent(String code) {
  final upper = code.toUpperCase();
  if (upper.contains('ESCOM') || upper.contains('ELEC')) return AppColors.electricity;
  if (upper.contains('WATER') || upper.contains('LWB') || upper.contains('BWB')) {
    return AppColors.water;
  }
  if (upper.contains('MRA') || upper.contains('TAX')) return AppColors.tax;
  return AppColors.tv;
}
