import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import '../models/models.dart';
import '../utils/theme.dart';

class HistoryTab extends StatefulWidget {
  const HistoryTab({super.key});

  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> {
  List<Transaction> _transactions = [];
  bool _loading = true;
  String _filter = 'all'; // all, completed, pending, failed

  @override
  void initState() {
    super.initState();
    _loadTransactions();
  }

  Future<void> _loadTransactions() async {
    setState(() => _loading = true);
    final transactions = await ApiService.getTransactions();
    if (mounted) {
      setState(() {
        _transactions = transactions;
        _loading = false;
      });
    }
  }

  List<Transaction> get _filteredTransactions {
    if (_filter == 'all') return _transactions;
    return _transactions.where((tx) => tx.status == _filter).toList();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isIOS = Platform.isIOS;

    return Scaffold(
      backgroundColor: isDark ? AppColors.backgroundDark : AppColors.backgroundLight,
      appBar: isIOS
          ? CupertinoNavigationBar(
              middle: const Text('Transaction History'),
              backgroundColor: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
              trailing: CupertinoButton(
                padding: EdgeInsets.zero,
                child: const Icon(CupertinoIcons.line_horizontal_3_decrease),
                onPressed: () => _showFilterSheet(context, isIOS),
              ),
            ) as PreferredSizeWidget?
          : AppBar(
              title: const Text('Transaction History'),
              actions: [
                IconButton(
                  icon: const Icon(Icons.filter_list),
                  onPressed: () => _showFilterSheet(context, isIOS),
                ),
              ],
            ),
      body: RefreshIndicator(
        onRefresh: _loadTransactions,
        color: AppColors.primary,
        child: _loading
            ? const Center(child: CircularProgressIndicator())
            : _filteredTransactions.isEmpty
                ? _buildEmptyState(isDark)
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: _filteredTransactions.length,
                    itemBuilder: (context, index) {
                      return _buildTransactionCard(_filteredTransactions[index], isDark);
                    },
                  ),
      ),
    );
  }
  
  void _showFilterSheet(BuildContext context, bool isIOS) {
    if (isIOS) {
      showCupertinoModalPopup(
        context: context,
        builder: (_) => CupertinoActionSheet(
          title: const Text('Filter Transactions'),
          actions: [
            CupertinoActionSheetAction(
              onPressed: () { setState(() => _filter = 'all'); Navigator.pop(context); },
              child: Text('All', style: TextStyle(color: _filter == 'all' ? AppColors.primary : null)),
            ),
            CupertinoActionSheetAction(
              onPressed: () { setState(() => _filter = 'completed'); Navigator.pop(context); },
              child: Text('Completed', style: TextStyle(color: _filter == 'completed' ? AppColors.primary : null)),
            ),
            CupertinoActionSheetAction(
              onPressed: () { setState(() => _filter = 'pending'); Navigator.pop(context); },
              child: Text('Pending', style: TextStyle(color: _filter == 'pending' ? AppColors.primary : null)),
            ),
            CupertinoActionSheetAction(
              onPressed: () { setState(() => _filter = 'failed'); Navigator.pop(context); },
              child: Text('Failed', style: TextStyle(color: _filter == 'failed' ? AppColors.primary : null)),
            ),
          ],
          cancelButton: CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ),
      );
    } else {
      showModalBottomSheet(
        context: context,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 40, height: 4, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2))),
              const SizedBox(height: 16),
              const Text('Filter Transactions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              ListTile(
                leading: Icon(Icons.all_inclusive, color: _filter == 'all' ? AppColors.primary : null),
                title: const Text('All'),
                trailing: _filter == 'all' ? Icon(Icons.check, color: AppColors.primary) : null,
                onTap: () { setState(() => _filter = 'all'); Navigator.pop(context); },
              ),
              ListTile(
                leading: Icon(Icons.check_circle, color: _filter == 'completed' ? Colors.green : null),
                title: const Text('Completed'),
                trailing: _filter == 'completed' ? const Icon(Icons.check, color: Colors.green) : null,
                onTap: () { setState(() => _filter = 'completed'); Navigator.pop(context); },
              ),
              ListTile(
                leading: Icon(Icons.pending, color: _filter == 'pending' ? Colors.amber : null),
                title: const Text('Pending'),
                trailing: _filter == 'pending' ? const Icon(Icons.check, color: Colors.amber) : null,
                onTap: () { setState(() => _filter = 'pending'); Navigator.pop(context); },
              ),
              ListTile(
                leading: Icon(Icons.error, color: _filter == 'failed' ? Colors.red : null),
                title: const Text('Failed'),
                trailing: _filter == 'failed' ? const Icon(Icons.check, color: Colors.red) : null,
                onTap: () { setState(() => _filter = 'failed'); Navigator.pop(context); },
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      );
    }
  }

  Widget _buildEmptyState(bool isDark) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: isDark ? AppColors.cardDark : AppColors.cardLight,
              borderRadius: BorderRadius.circular(50),
            ),
            child: Icon(
              Icons.receipt_long_outlined,
              size: 64,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            _filter == 'all' ? 'No transactions yet' : 'No $_filter transactions',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          Text(
            'Your payment history will appear here',
            style: TextStyle(
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransactionCard(Transaction tx, bool isDark) {
    IconData icon;
    Color color;
    String providerName = tx.providerCode;

    if (tx.providerCode.toLowerCase().contains('escom')) {
      icon = Icons.bolt;
      color = AppColors.electricity;
      providerName = 'ESCOM Electricity';
    } else if (tx.providerCode.toLowerCase().contains('water') || 
               tx.providerCode.toLowerCase().contains('wb') ||
               tx.providerCode.toLowerCase().contains('llwb')) {
      icon = Icons.water_drop;
      color = AppColors.water;
      providerName = 'Water Board';
    } else if (tx.providerCode.toLowerCase().contains('dstv')) {
      icon = Icons.tv;
      color = AppColors.tv;
      providerName = 'DStv';
    } else if (tx.providerCode.toLowerCase().contains('gotv')) {
      icon = Icons.tv;
      color = AppColors.tv;
      providerName = 'GOtv';
    } else {
      icon = Icons.receipt;
      color = AppColors.primary;
    }

    final statusColor = tx.status == 'completed'
        ? AppColors.success
        : (tx.status == 'failed' ? AppColors.error : AppColors.warning);

    final dateFormat = DateFormat('MMM d, yyyy • h:mm a');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: isDark ? AppColors.cardDark : AppColors.cardLight,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppColors.borderDark : AppColors.borderLight,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => _showTransactionDetails(tx),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: color.withAlpha(26),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(icon, color: color, size: 24),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            providerName,
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            tx.accountNumber,
                            style: TextStyle(
                              fontSize: 13,
                              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'MWK ${NumberFormat('#,###').format(tx.amount)}',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: statusColor.withAlpha(26),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            tx.status.toUpperCase(),
                            style: TextStyle(
                              color: statusColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      dateFormat.format(tx.createdAt),
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                      ),
                    ),
                    if (tx.token != null && tx.status == 'completed')
                      Row(
                        children: [
                          Icon(Icons.key, size: 14, color: AppColors.success),
                          const SizedBox(width: 4),
                          Text(
                            'Token received',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.success,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showTransactionDetails(Transaction tx) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: isDark ? AppColors.surfaceDark : AppColors.surfaceLight,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        ),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? AppColors.borderDark : AppColors.borderLight,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'Transaction Details',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 24),
            _detailRow('Provider', tx.providerCode, isDark),
            _detailRow('Account', tx.accountNumber, isDark),
            _detailRow('Amount', 'MWK ${NumberFormat('#,###').format(tx.amount)}', isDark),
            _detailRow('Status', tx.status.toUpperCase(), isDark),
            if (tx.reference != null)
              _detailRow('Reference', tx.reference!, isDark),
            if (tx.token != null && tx.status == 'completed')
              _detailRow('Token', tx.token!, isDark, isToken: true),
            if (tx.customerName != null)
              _detailRow('Customer', tx.customerName!, isDark),
            _detailRow('Date', DateFormat('MMMM d, yyyy • h:mm a').format(tx.createdAt), isDark),
            const SizedBox(height: 24),
            if (tx.token != null && tx.status == 'completed')
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    // Copy token to clipboard
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Token copied to clipboard')),
                    );
                  },
                  icon: const Icon(Icons.copy),
                  label: const Text('Copy Token'),
                ),
              ),
            const SizedBox(height: 16),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value, bool isDark, {bool isToken = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: TextStyle(
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontFamily: isToken ? 'monospace' : null,
                fontSize: isToken ? 14 : null,
                color: isToken ? AppColors.success : null,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
