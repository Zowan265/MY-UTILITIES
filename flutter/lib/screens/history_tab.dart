import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import '../models/models.dart';
import '../utils/app_error.dart';
import '../utils/theme.dart';
import '../widgets/error_states.dart';
import '../widgets/fintech_components.dart';

class HistoryTab extends StatefulWidget {
  const HistoryTab({super.key});

  @override
  State<HistoryTab> createState() => _HistoryTabState();
}

class _HistoryTabState extends State<HistoryTab> {
  List<Transaction> _transactions = [];
  bool _loading = true;
  AppError? _error;
  String _statusFilter = 'all';
  String _providerFilter = 'all';
  String _searchQuery = '';
  bool _showFilters = false;
  final _searchController = TextEditingController();
  
  final List<Map<String, dynamic>> _statusOptions = [
    {'value': 'all', 'label': 'All Status'},
    {'value': 'completed', 'label': 'Completed'},
    {'value': 'pending', 'label': 'Pending'},
    {'value': 'failed', 'label': 'Failed'},
  ];
  
  final List<Map<String, dynamic>> _providerOptions = [
    {'value': 'all', 'label': 'All Providers'},
    {'value': 'ESCOM', 'label': 'ESCOM'},
    {'value': 'LLWB', 'label': 'Lilongwe Water'},
    {'value': 'BWB', 'label': 'Blantyre Water'},
    {'value': 'DSTV', 'label': 'DStv'},
    {'value': 'GOTV', 'label': 'GOtv'},
  ];

  @override
  void initState() {
    super.initState();
    _loadTransactions();
  }

  Future<void> _loadTransactions() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final transactions = await ApiService.getTransactionsFiltered(
        search: _searchQuery.isNotEmpty ? _searchQuery : null,
        status: _statusFilter != 'all' ? _statusFilter : null,
        providerCode: _providerFilter != 'all' ? _providerFilter : null,
      );

      if (mounted) {
        setState(() {
          _transactions = transactions;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e is ApiException ? e.error : AppError.fromException(e);
          _loading = false;
        });
      }
    }
  }

  void _onSearchChanged(String value) {
    setState(() => _searchQuery = value);
    // Debounce search
    Future.delayed(const Duration(milliseconds: 500), () {
      if (_searchQuery == value) {
        _loadTransactions();
      }
    });
  }

  void _clearFilters() {
    setState(() {
      _statusFilter = 'all';
      _providerFilter = 'all';
      _searchQuery = '';
      _searchController.clear();
    });
    _loadTransactions();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasActiveFilters = _statusFilter != 'all' || _providerFilter != 'all' || _searchQuery.isNotEmpty;
    // Clear the floating nav bar / FAB (MainScreen uses extendBody: true).
    final bottomPad = 96 + MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Your bill history'),
        actions: [
          if (hasActiveFilters)
            TextButton(
              onPressed: _clearFilters,
              child: const Text('Clear'),
            ),
          IconButton(
            icon: Icon(_showFilters ? Icons.filter_list_off : Icons.filter_list),
            onPressed: () => setState(() => _showFilters = !_showFilters),
          ),
        ],
      ),
      body: Column(
        children: [
          // Search Bar
          Container(
            padding: const EdgeInsets.all(16),
            color: isDark ? AppColors.surfaceDark : Colors.white,
            child: TextField(
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Search by reference, meter number...',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                        },
                      )
                    : null,
                filled: true,
                fillColor: isDark ? AppColors.backgroundDark : Colors.grey[100],
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              ),
            ),
          ),
          
          // Filter Chips
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: _showFilters ? null : 0,
            child: _showFilters
                ? Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    color: isDark ? AppColors.surfaceDark : Colors.white,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Status Filter
                        const Text('Status', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: _statusOptions.map<Widget>((option) {
                              final isSelected = _statusFilter == option['value'];
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(option['label']),
                                  selected: isSelected,
                                  onSelected: (selected) {
                                    setState(() => _statusFilter = option['value']);
                                    _loadTransactions();
                                  },
                                  selectedColor: AppColors.primary.withValues(alpha: 0.2),
                                  labelStyle: TextStyle(
                                    color: isSelected ? AppColors.primary : null,
                                    fontWeight: isSelected ? FontWeight.w600 : null,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        
                        const SizedBox(height: 12),
                        
                        // Provider Filter
                        const Text('Provider', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                        const SizedBox(height: 8),
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: _providerOptions.map<Widget>((option) {
                              final isSelected = _providerFilter == option['value'];
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(option['label']),
                                  selected: isSelected,
                                  onSelected: (selected) {
                                    setState(() => _providerFilter = option['value']);
                                    _loadTransactions();
                                  },
                                  selectedColor: AppColors.primary.withValues(alpha: 0.2),
                                  labelStyle: TextStyle(
                                    color: isSelected ? AppColors.primary : null,
                                    fontWeight: isSelected ? FontWeight.w600 : null,
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        
                        const SizedBox(height: 8),
                      ],
                    ),
                  )
                : const SizedBox.shrink(),
          ),
          
          // Results Count
          if (!_loading && hasActiveFilters)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              width: double.infinity,
              color: isDark ? AppColors.surfaceDark.withValues(alpha: 0.5) : Colors.grey[100],
              child: Text(
                '${_transactions.length} result${_transactions.length == 1 ? '' : 's'} found',
                style: TextStyle(
                  fontSize: 12,
                  color: Colors.grey[600],
                ),
              ),
            ),
          
          // Transaction List
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadTransactions,
              color: AppColors.primary,
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? ListView(
                          children: [
                            SizedBox(
                              height: MediaQuery.of(context).size.height * 0.6,
                              child: AppErrorView(error: _error!, onRetry: _loadTransactions),
                            ),
                          ],
                        )
                      : _transactions.isEmpty
                      ? _buildEmptyState(isDark, hasActiveFilters)
                      : ListView.builder(
                          padding: EdgeInsets.fromLTRB(16, 16, 16, bottomPad),
                          itemCount: _transactions.length,
                          itemBuilder: (context, index) {
                            return _buildTransactionCard(_transactions[index], isDark);
                          },
                        ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(bool isDark, bool hasFilters) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: FintechEmptyState(
          icon: hasFilters ? Icons.search_off : Icons.receipt_long_outlined,
          title: hasFilters ? 'No matching bills' : 'No bills paid yet',
          subtitle: hasFilters
              ? 'Try adjusting your search or filters'
              : 'Your first one is a tap away — electricity, water, or TV.',
          action: hasFilters
              ? TextButton.icon(
                  onPressed: _clearFilters,
                  icon: const Icon(Icons.clear_all),
                  label: const Text('Clear Filters'),
                )
              : null,
        ),
      ),
    );
  }

  Widget _buildTransactionCard(Transaction transaction, bool isDark) {
    final dateFormat = DateFormat('MMM d, yyyy • h:mm a');
    final providerIcon = _getProviderIcon(transaction.providerCode);
    final providerColor = _getProviderColor(transaction.providerCode);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: FintechCard(
        onTap: () => _showTransactionDetails(transaction, isDark),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: providerColor.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(providerIcon, color: providerColor, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    transaction.providerCode,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 15),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    transaction.accountNumber,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    dateFormat.format(transaction.createdAt),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                FintechMoneyText(
                  amount: NumberFormat('#,###').format(transaction.amount),
                  fontSize: 16,
                ),
                const SizedBox(height: 4),
                FintechStatusBadge(status: transaction.status),
              ],
            ),
          ],
        ),
      ),
    );
  }

  void _showTransactionDetails(Transaction transaction, bool isDark) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: BoxDecoration(
          color: isDark ? AppColors.cardDark : AppColors.cardLight,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: DraggableScrollableSheet(
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: 0.9,
          expand: false,
          builder: (context, scrollController) => SingleChildScrollView(
            controller: scrollController,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Handle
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
                const SizedBox(height: 20),
                
                // Header
                Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: _getProviderColor(transaction.providerCode).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        _getProviderIcon(transaction.providerCode),
                        color: _getProviderColor(transaction.providerCode),
                        size: 28,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            transaction.providerCode,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                            ),
                          ),
                          Text(
                            transaction.accountNumber,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    FintechStatusBadge(status: transaction.status),
                  ],
                ),
                
                const SizedBox(height: 24),
                
                FintechCard(
                  accentColor: AppColors.primary,
                  child: Column(
                    children: [
                      Text(
                        'AMOUNT',
                        style: Theme.of(context).textTheme.labelSmall,
                      ),
                      const SizedBox(height: 4),
                      FintechMoneyText(
                        amount: NumberFormat('#,###').format(transaction.amount),
                        fontSize: 32,
                        color: AppColors.primary,
                      ),
                    ],
                  ),
                ),
                
                const SizedBox(height: 20),
                
                // Details
                _buildDetailRow('Reference', transaction.reference ?? 'N/A', isDark),
                _buildDetailRow('Date', DateFormat('MMMM d, yyyy • h:mm a').format(transaction.createdAt), isDark),
                if (transaction.token != null)
                  _buildDetailRow('Token', transaction.token!, isDark, isToken: true),
                if (transaction.customerName != null)
                  _buildDetailRow('Customer', transaction.customerName!, isDark),
                
                const SizedBox(height: 20),
                
                // Actions
                if (transaction.status == 'completed') ...[
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        // Share token
                      },
                      icon: const Icon(Icons.share),
                      label: const Text('Share Receipt'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, bool isDark, {bool isToken = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 100,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          Expanded(
            child: isToken
                ? Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? AppColors.inputDark : AppColors.inputLight,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: SelectableText(
                      value,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontWeight: FontWeight.bold,
                        letterSpacing: 2,
                      ),
                    ),
                  )
                : Text(
                    value,
                    style: const TextStyle(fontWeight: FontWeight.w500),
                  ),
          ),
        ],
      ),
    );
  }

  IconData _getProviderIcon(String providerCode) {
    if (providerCode.contains('ESCOM')) return Icons.bolt;
    if (providerCode.contains('WATER') || providerCode.contains('WB')) return Icons.water_drop;
    if (providerCode.contains('DSTV') || providerCode.contains('GOTV') || providerCode.contains('TV')) return Icons.tv;
    return Icons.receipt;
  }

  Color _getProviderColor(String providerCode) {
    if (providerCode.contains('ESCOM')) return AppColors.electricity;
    if (providerCode.contains('WATER') || providerCode.contains('WB')) return AppColors.water;
    if (providerCode.contains('DSTV') || providerCode.contains('GOTV') || providerCode.contains('TV')) {
      return AppColors.tv;
    }
    return AppColors.primary;
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }
}
