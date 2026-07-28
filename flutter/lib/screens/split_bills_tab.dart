import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class SplitBillsTab extends StatefulWidget {
  const SplitBillsTab({super.key});

  @override
  State<SplitBillsTab> createState() => _SplitBillsTabState();
}

class _SplitBillsTabState extends State<SplitBillsTab> {
  List<Map<String, dynamic>> _groups = [];
  List<Map<String, dynamic>> _pending = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final groups = await ApiService.getSplitBillGroups();
    final pending = await ApiService.getPendingSplitBills();
    if (mounted) {
      setState(() {
        _groups = groups;
        _pending = pending;
        _loading = false;
      });
    }
  }

  Future<void> _createGroup() async {
    final nameCtrl = TextEditingController();
    final phonesCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New Split Group'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(controller: nameCtrl, decoration: const InputDecoration(labelText: 'Group name')),
            TextField(
              controller: phonesCtrl,
              decoration: const InputDecoration(labelText: 'Member phones (comma separated)'),
              keyboardType: TextInputType.phone,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Create')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final phones = phonesCtrl.text.split(',').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    final result = await ApiService.createSplitBillGroup(name: nameCtrl.text.trim(), memberPhones: phones);
    if (result['success'] == true) {
      _load();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['error']?.toString() ?? 'Failed')));
    }
  }

  Future<void> _contribute(String billId, double amount) async {
    final result = await ApiService.contributeToSplitBill(billId, amount);
    if (!mounted) return;
    if (result['success'] == true) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Contribution recorded')));
      _load();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result['error']?.toString() ?? 'Failed')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        title: Text('Split Bills', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700)),
        backgroundColor: AppTheme.backgroundLight,
        elevation: 0,
        actions: [
          IconButton(onPressed: _createGroup, icon: const Icon(Icons.group_add_rounded)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(color: AppTheme.primary))
          : RefreshIndicator(
              onRefresh: _load,
              color: AppTheme.primary,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  if (_pending.isNotEmpty) ...[
                    Text('Your Share Due', style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 12),
                    ..._pending.map((b) => _billCard(b)),
                    const SizedBox(height: 24),
                  ],
                  Text('Groups', style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  if (_groups.isEmpty)
                    _card(Text('Create a group to split utility bills with friends or roommates', style: GoogleFonts.plusJakartaSans(color: AppTheme.textMuted)))
                  else
                    ..._groups.map((g) => Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _card(
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(g['name']?.toString() ?? 'Group', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700, fontSize: 15)),
                                Text('${(g['members'] as List?)?.length ?? 0} members', style: GoogleFonts.plusJakartaSans(fontSize: 12, color: AppTheme.textMuted)),
                              ],
                            ),
                          ),
                        )),
                ],
              ),
            ),
    );
  }

  Widget _billCard(Map<String, dynamic> bill) {
    final splits = bill['splits'] as Map<String, dynamic>? ?? {};
    final mySplit = splits[ApiService.currentUser?.id] as Map<String, dynamic>?;
    final owed = ((mySplit?['amount'] as num?) ?? 0) - ((mySplit?['paid'] as num?) ?? 0);
    final billId = bill['id']?.toString() ?? '';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _card(
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(bill['description']?.toString() ?? bill['provider_code']?.toString() ?? 'Bill', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700)),
            Text('Total MWK ${NumberFormat('#,##0').format(bill['total_amount'])}', style: GoogleFonts.plusJakartaSans(color: AppTheme.textMuted, fontSize: 12)),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text('Your share: MWK ${NumberFormat('#,##0').format(owed)}', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600, color: AppTheme.primary)),
                if (owed > 0 && billId.isNotEmpty)
                  FilledButton(
                    onPressed: () => _contribute(billId, owed.toDouble()),
                    style: FilledButton.styleFrom(backgroundColor: AppTheme.primary, padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8)),
                    child: const Text('Pay Share'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(Widget child) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [BoxShadow(color: Colors.black.withAlpha(13), blurRadius: 10, offset: const Offset(0, 2))],
      ),
      child: child,
    );
  }
}
