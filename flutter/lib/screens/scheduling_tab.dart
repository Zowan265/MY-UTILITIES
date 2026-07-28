import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import '../services/api_service.dart';
import '../theme/app_theme.dart';

class SchedulingTab extends StatefulWidget {
  const SchedulingTab({super.key});

  @override
  State<SchedulingTab> createState() => _SchedulingTabState();
}

class _SchedulingTabState extends State<SchedulingTab> {
  List<Map<String, dynamic>> _scheduled = [];
  List<Map<String, dynamic>> _upcoming = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final scheduled = await ApiService.getScheduledPayments();
    final upcoming = await ApiService.getSchedulingUpcoming();
    if (mounted) {
      setState(() {
        _scheduled = scheduled;
        _upcoming = upcoming;
        _loading = false;
      });
    }
  }

  Future<void> _addSchedule() async {
    final providerCtrl = TextEditingController(text: 'ESCOM');
    final accountCtrl = TextEditingController();
    final amountCtrl = TextEditingController(text: '5000');
    final nicknameCtrl = TextEditingController();
    var frequency = 'monthly';

    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Schedule Payment'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(controller: nicknameCtrl, decoration: const InputDecoration(labelText: 'Nickname')),
                TextField(controller: providerCtrl, decoration: const InputDecoration(labelText: 'Provider code')),
                TextField(controller: accountCtrl, decoration: const InputDecoration(labelText: 'Account / meter number')),
                TextField(controller: amountCtrl, decoration: const InputDecoration(labelText: 'Amount (MWK)'), keyboardType: TextInputType.number),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  value: frequency,
                  decoration: const InputDecoration(labelText: 'Frequency'),
                  items: const [
                    DropdownMenuItem(value: 'once', child: Text('Once')),
                    DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                    DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                  ],
                  onChanged: (v) => setDialogState(() => frequency = v ?? 'monthly'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save')),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;

    final result = await ApiService.createScheduledPayment(
      providerCode: providerCtrl.text.trim(),
      accountNumber: accountCtrl.text.trim(),
      amount: double.tryParse(amountCtrl.text) ?? 0,
      frequency: frequency,
      startDate: DateTime.now().toIso8601String().split('T').first,
      nickname: nicknameCtrl.text.trim().isEmpty ? null : nicknameCtrl.text.trim(),
    );
    if (result['success'] == true || result['id'] != null) {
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
        title: Text('Schedules', style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700)),
        backgroundColor: AppTheme.backgroundLight,
        elevation: 0,
        actions: [
          IconButton(onPressed: _addSchedule, icon: const Icon(Icons.add_alarm_rounded)),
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
                  if (_upcoming.isNotEmpty) ...[
                    Text('Upcoming', style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 12),
                    ..._upcoming.map((u) => _scheduleCard(u, isUpcoming: true)),
                    const SizedBox(height: 24),
                  ],
                  Text('Scheduled Payments', style: GoogleFonts.plusJakartaSans(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  if (_scheduled.isEmpty)
                    _card(Text('No scheduled payments yet. Tap + to add one.', style: GoogleFonts.plusJakartaSans(color: AppTheme.textMuted)))
                  else
                    ..._scheduled.map((s) => _scheduleCard(s)),
                ],
              ),
            ),
    );
  }

  Widget _scheduleCard(Map<String, dynamic> s, {bool isUpcoming = false}) {
    final enabled = s['enabled'] != false && s['is_active'] != false;
    final id = s['id']?.toString() ?? '';

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _card(
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppTheme.primaryContainer.withAlpha(120),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(isUpcoming ? Icons.event_rounded : Icons.event_repeat_rounded, color: AppTheme.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    s['nickname']?.toString() ?? s['provider_code']?.toString() ?? 'Payment',
                    style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
                  ),
                  Text(
                    '${s['frequency'] ?? 'monthly'} · MWK ${NumberFormat('#,##0').format(s['amount'])}',
                    style: GoogleFonts.plusJakartaSans(fontSize: 12, color: AppTheme.textMuted),
                  ),
                  if (s['next_run'] != null)
                    Text('Next: ${s['next_run']}', style: GoogleFonts.plusJakartaSans(fontSize: 11, color: AppTheme.primary)),
                ],
              ),
            ),
            if (!isUpcoming && id.isNotEmpty)
              Switch(
                value: enabled,
                activeColor: AppTheme.primary,
                onChanged: (_) async {
                  await ApiService.toggleScheduledPayment(id);
                  _load();
                },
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
