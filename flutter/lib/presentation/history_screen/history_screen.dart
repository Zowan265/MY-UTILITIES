import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../theme/app_theme.dart';
import '../../widgets/status_badge_widget.dart';
import '../../widgets/error_recovery_widget.dart';
import '../../services/transaction_service.dart';
import '../../services/offline_queue_service.dart';
import '../../services/csv_export_service.dart';
import '../transaction_detail_screen/transaction_detail_screen.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  String _searchQuery = '';
  final _searchController = TextEditingController();

  List<TransactionModel> _transactions = [];
  List<QueuedPayment> _queuedPayments = [];
  bool _isLoading = true;
  bool _isOnline = true;
  bool _hasError = false;
  String? _errorMessage;
  bool _isExporting = false;
  RealtimeChannel? _realtimeChannel;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _loadData();
    _subscribeRealtime();
    _listenConnectivity();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    TransactionService.instance.unsubscribeRealtime();
    super.dispose();
  }

  Future<void> _loadData() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _hasError = false;
      _errorMessage = null;
    });
    try {
      final online = await OfflineQueueService.instance.isOnline();
      if (mounted) setState(() => _isOnline = online);

      if (online) {
        final txs = await TransactionService.instance.fetchTransactions();
        final queued = await OfflineQueueService.instance.loadQueue();
        if (mounted) {
          setState(() {
            _transactions = txs;
            _queuedPayments = queued;
            _isLoading = false;
          });
        }
      } else {
        final queued = await OfflineQueueService.instance.loadQueue();
        if (mounted) {
          setState(() {
            _queuedPayments = queued;
            _isLoading = false;
          });
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _hasError = true;
          _errorMessage = 'Failed to load transactions. Please try again.';
        });
      }
    }
  }

  void _subscribeRealtime() {
    TransactionService.instance.subscribeRealtime(
      onInsert: (tx) {
        if (mounted) setState(() => _transactions.insert(0, tx));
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

  void _listenConnectivity() {
    OfflineQueueService.instance.connectivityStream.listen((results) async {
      final online = results.any(
        (r) =>
            r == ConnectivityResult.mobile ||
            r == ConnectivityResult.wifi ||
            r == ConnectivityResult.ethernet,
      );
      if (online && !_isOnline) {
        final count = await OfflineQueueService.instance.processQueue(
          onProcessed: (p) {
            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Queued payment processed: ${p.service}'),
                  backgroundColor: AppTheme.success,
                  duration: const Duration(seconds: 2),
                ),
              );
            }
          },
        );
        if (count > 0) _loadData();
      }
      if (mounted) setState(() => _isOnline = online);
    });
  }

  Future<void> _exportCsv() async {
    if (_transactions.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No transactions to export')),
      );
      return;
    }
    setState(() => _isExporting = true);
    try {
      await CsvExportService.exportTransactions(_transactions);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Transactions exported successfully'),
            backgroundColor: AppTheme.success,
            duration: const Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Export failed: $e'),
            backgroundColor: AppTheme.error,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  List<TransactionModel> _filteredTransactions(String category) {
    var list = category == 'all'
        ? _transactions
        : _transactions.where((t) => t.category == category).toList();
    if (_searchQuery.isNotEmpty) {
      list = list
          .where(
            (t) =>
                t.service.toLowerCase().contains(_searchQuery.toLowerCase()) ||
                t.accountRef.toLowerCase().contains(_searchQuery.toLowerCase()),
          )
          .toList();
    }
    return list;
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
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Transaction History',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF1A1A1A),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _isOnline
                          ? const Color(0xFFECFDF5)
                          : const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          _isOnline
                              ? Icons.wifi_rounded
                              : Icons.wifi_off_rounded,
                          size: 12,
                          color: _isOnline
                              ? AppTheme.success
                              : const Color(0xFFF59E0B),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          _isOnline ? 'Live' : 'Offline',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _isOnline
                                ? AppTheme.success
                                : const Color(0xFFF59E0B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // CSV Export button
                  _isExporting
                      ? const SizedBox(
                          width: 36,
                          height: 36,
                          child: Padding(
                            padding: EdgeInsets.all(8.0),
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        )
                      : IconButton(
                          icon: const Icon(Icons.download_rounded),
                          tooltip: 'Export CSV',
                          onPressed: _exportCsv,
                        ),
                  IconButton(
                    icon: const Icon(Icons.refresh_rounded),
                    onPressed: _loadData,
                  ),
                ],
              ),
            ),
            if (_queuedPayments.isNotEmpty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF3C7),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFF59E0B)),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.schedule_rounded,
                        color: Color(0xFFF59E0B),
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${_queuedPayments.length} payment${_queuedPayments.length > 1 ? 's' : ''} queued offline — will sync when online',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            color: const Color(0xFF92400E),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: TextField(
                controller: _searchController,
                onChanged: (v) => setState(() => _searchQuery = v),
                decoration: InputDecoration(
                  hintText: 'Search transactions...',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _searchQuery.isNotEmpty
                      ? IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 18),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        )
                      : null,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: colorScheme.primary,
              unselectedLabelColor: AppTheme.textMuted,
              indicatorColor: colorScheme.primary,
              indicatorSize: TabBarIndicatorSize.label,
              labelStyle: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              unselectedLabelStyle: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w400,
              ),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              tabs: const [
                Tab(text: 'All'),
                Tab(text: 'Electricity'),
                Tab(text: 'Water'),
                Tab(text: 'TV'),
                Tab(text: 'Airtime'),
              ],
            ),
            Expanded(
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _hasError
                  ? ErrorRecoveryWidget(
                      title: 'Failed to load transactions',
                      message: _errorMessage,
                      onRetry: _loadData,
                    )
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _buildTransactionList('all'),
                        _buildTransactionList('electricity'),
                        _buildTransactionList('water'),
                        _buildTransactionList('tv'),
                        _buildTransactionList('airtime'),
                      ],
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransactionList(String category) {
    final list = _filteredTransactions(category);
    if (list.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.receipt_long_outlined,
              size: 48,
              color: AppTheme.textMuted,
            ),
            const SizedBox(height: 12),
            Text(
              'No transactions found',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                color: AppTheme.textMuted,
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 100),
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(height: 8),
        itemBuilder: (context, index) => _buildTransactionCard(list[index]),
      ),
    );
  }

  Widget _buildTransactionCard(TransactionModel tx) {
    final iconColor = _iconColorForCategory(tx.category);
    final iconBg = _iconBgForCategory(tx.category);
    final icon = _iconForCategory(tx.category);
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
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha(8),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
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
                  const SizedBox(height: 2),
                  Text(
                    tx.timeLabel,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 10,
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
                    fontFeatures: const [FontFeature.tabularFigures()],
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
  }
}
