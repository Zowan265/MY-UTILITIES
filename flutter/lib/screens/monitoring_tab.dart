import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import '../models/models.dart';
import '../services/api_service.dart';
import '../services/escom_sms_import_service.dart';
import '../utils/app_error.dart';
import '../utils/app_navigation.dart';
import '../utils/theme.dart';
import 'buy_token_screen.dart';
import '../widgets/error_states.dart';
import '../widgets/fintech_components.dart';

const Duration kLivePollInterval = Duration(seconds: 30);

class MonitoringTab extends StatefulWidget {
  /// When opened from a scan notification or `myutilities://monitoring/scan`.
  final String? focusMeterNumber;
  final String? focusProviderCode;
  final bool openScan;

  const MonitoringTab({
    super.key,
    this.focusMeterNumber,
    this.focusProviderCode,
    this.openScan = false,
  });

  @override
  State<MonitoringTab> createState() => _MonitoringTabState();
}

class _MeterOption {
  final String meterNumber;
  final String providerCode;
  final String label;

  const _MeterOption({
    required this.meterNumber,
    required this.providerCode,
    required this.label,
  });

  String get key => '${meterNumber}_$providerCode';
}

class _MonitoringTabState extends State<MonitoringTab> {
  Map<String, dynamic>? _dashboard;
  List<_MeterOption> _meterOptions = [];
  List<Provider> _providers = [];
  List<Transaction> _transactions = [];
  bool _loading = true;
  AppError? _error;
  bool _selectingMeter = false;
  Map<String, dynamic>? _selectedMeter;
  String? _selectedMeterKey;
  String _historyPeriod = 'week';
  Map<String, dynamic>? _meterHistory;

  Timer? _livePollTimer;
  Timer? _tickTimer;
  Map<String, dynamic>? _liveSummary;
  final Map<String, Map<String, dynamic>> _liveMeters = {};
  bool _scanning = false;
  bool _scanLinkConsumed = false;
  bool _smsOptIn = false;
  bool _importingSms = false;
  final ImagePicker _imagePicker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _loadInitialData();
    _loadSmsOptIn();
    _fetchLiveMeters();
    _livePollTimer = Timer.periodic(kLivePollInterval, (_) => _fetchLiveMeters());
    // Re-render every second so the projected balance visibly decays
    _tickTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && _selectedMeter != null) setState(() {});
    });
  }

  @override
  void dispose() {
    _livePollTimer?.cancel();
    _tickTimer?.cancel();
    super.dispose();
  }

  Future<void> _fetchLiveMeters() async {
    // Background poll — a transient failure here shouldn't interrupt the
    // page; the last-known values from `_loadInitialData` stay on screen.
    try {
      final live = await ApiService.getLiveMeters();
      if (!mounted) return;
      setState(() {
        _liveSummary = live['summary'] as Map<String, dynamic>?;
        for (final m in List<Map<String, dynamic>>.from(live['meters'] ?? [])) {
          final key = '${m['meter_number']}_${m['provider_code']}';
          _liveMeters[key] = m;
          if (key == _selectedMeterKey && _selectedMeter != null) {
            _selectedMeter = {..._selectedMeter!, ...m};
          }
        }
      });
    } catch (_) {
      // Ignored — live balance simply stops ticking until the next poll succeeds.
    }
  }

  bool _isProjecting(Map<String, dynamic>? meter) {
    if (meter == null) return false;
    final active = meter['projection_active'];
    if (active == false) return false;
    final perHour = ((meter['usage_per_hour'] as num?) ?? 0).toDouble();
    return active == true || (active == null && perHour > 0);
  }

  /// Decay the server projection locally so the balance ticks between polls.
  /// A held reading (no rate yet, postpaid, or older than 30 days) stays still.
  double? _tickedBalance(Map<String, dynamic>? meter) {
    if (meter == null) return null;
    final base = ((meter['projected_balance_units'] ?? meter['balance_units']) as num?)?.toDouble();
    if (base == null) return null;
    if (!_isProjecting(meter)) return base;
    final perHour = ((meter['usage_per_hour'] as num?) ?? 0).toDouble();
    final projectedAt = DateTime.tryParse(meter['projection_at']?.toString() ?? '');
    if (projectedAt == null || perHour <= 0) return base;
    final hours = DateTime.now().toUtc().difference(projectedAt.toUtc()).inSeconds / 3600;
    final ticked = base - perHour * (hours < 0 ? 0 : hours);
    return ticked < 0 ? 0 : ticked;
  }

  String _balanceLabel(Map<String, dynamic>? meter) {
    if (meter?['meter_mode'] == 'postpaid') {
      final reading = (meter?['current_reading'] as num?)?.toDouble();
      if (reading == null || reading == 0) return 'No reading yet';
      return 'Last reading ${reading.toStringAsFixed(2)}';
    }
    final value = _tickedBalance(meter);
    if (value == null) return 'No reading yet';
    final hasFreshness = (meter?['estimate_label']?.toString() ?? '').isNotEmpty;
    final prefix = (!hasFreshness && _isProjecting(meter)) ? 'Est. ' : '';
    return '$prefix${value.toStringAsFixed(2)} units';
  }

  String? _estimateLabel(Map<String, dynamic>? meter) {
    final label = meter?['estimate_label']?.toString();
    if (label != null && label.isNotEmpty) return label;
    if (_isProjecting(meter)) return 'Estimated';
    return null;
  }

  String? _confirmedLabel(Map<String, dynamic>? meter) {
    final raw = meter?['last_confirmed_at'] ?? meter?['reading_date'];
    final parsed = DateTime.tryParse(raw?.toString() ?? '');
    if (parsed == null) return null;
    final local = parsed.toLocal();
    final stamp = '${local.day.toString().padLeft(2, '0')}/'
        '${local.month.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    if (meter?['is_stale'] == true) return 'Confirmed $stamp · held';
    return 'Confirmed $stamp';
  }

  bool _isLowBalanceWarning(Map<String, dynamic>? meter) {
    if (meter == null) return false;
    final balance = _tickedBalance(meter);
    final alerts = (_dashboard?['alerts'] as List? ?? const [])
        .where((alert) =>
            alert['alert_type'] == 'low_balance' &&
            alert['meter_number'] == meter['meter_number']);
    for (final alert in alerts) {
      final threshold = (alert['threshold'] as num?)?.toDouble();
      if (balance != null && threshold != null && balance < threshold) return true;
    }
    if (balance != null && balance < 50) return true;
    if (meter['meter_mode'] == 'postpaid' || meter['buy_label'] == 'Pay bill') return false;
    final days = (meter['projected_days_remaining'] as num?)?.toDouble();
    return days != null && days < 7;
  }

  String _buyLabel(Map<String, dynamic>? meter) {
    final label = meter?['buy_label']?.toString();
    if (label != null && label.isNotEmpty) return label;
    if (meter?['meter_mode'] == 'postpaid') return 'Pay bill';
    return 'Buy units';
  }

  void _openBuy(Map<String, dynamic>? meter) {
    if (meter == null) return;
    final code = meter['provider_code']?.toString() ?? '';
    Provider? provider;
    for (final candidate in _providers) {
      if (candidate.code == code) {
        provider = candidate;
        break;
      }
    }
    final selected = provider;
    if (selected == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This provider is not available for purchase')),
      );
      return;
    }
    final postpaid = meter['meter_mode'] == 'postpaid' || meter['buy_label'] == 'Pay bill';
    final rawAmount = (meter['suggested_amount'] as num?)?.toDouble();
    AppNavigation.push(
      context,
      BuyTokenScreen(
        provider: selected,
        prefilledAccount: meter['meter_number']?.toString(),
        prefilledAmount: postpaid || rawAmount == null || rawAmount <= 0 ? null : rawAmount,
      ),
    );
  }

  String? _depletionLabel(Map<String, dynamic>? meter) {
    if (!_isProjecting(meter)) return null;
    final days = (meter?['projected_days_remaining'] as num?)?.toDouble();
    if (days == null) return null;
    if (days < 1) return 'less than a day left';
    if (days < 2) return '~1 day left';
    return '~${days.round()} days left';
  }

  Future<String?> _extractTextFromImage(String path) async {
    if (kIsWeb) return null;
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final recognized = await recognizer.processImage(InputImage.fromFilePath(path));
      return recognized.text;
    } finally {
      await recognizer.close();
    }
  }

  Future<void> _loadSmsOptIn() async {
    if (!EscomSmsImportService.isAndroidDevice) return;
    final opted = await EscomSmsImportService.isOptedIn();
    if (!mounted) return;
    if (!opted) {
      setState(() => _smsOptIn = false);
      return;
    }
    final granted = await EscomSmsInbox.hasReadPermission();
    if (!mounted) return;
    if (!granted) {
      await EscomSmsImportService.setOptIn(false);
      if (!mounted) return;
      setState(() => _smsOptIn = false);
      return;
    }
    setState(() => _smsOptIn = true);
    await _importDeviceSms(quiet: true);
  }

  Future<void> _setSmsOptIn(bool value) async {
    setState(() => _importingSms = true);
    final enabled = await EscomSmsImportService.setOptIn(value);
    if (!mounted) return;
    setState(() {
      _smsOptIn = enabled;
      _importingSms = false;
    });
    if (value && !enabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('SMS access stays off until you allow it')),
      );
      return;
    }
    if (enabled) {
      await _importDeviceSms(quiet: false);
    }
  }

  Future<void> _refreshAfterSmsImport(String? meterNumber) async {
    await _fetchLiveMeters();
    try {
      final dashboard = await ApiService.getMonitoringDashboard();
      if (!mounted) return;
      setState(() => _dashboard = dashboard);
      final digits = (meterNumber ?? '').replaceAll(RegExp(r'\D'), '');
      if (digits.isEmpty) return;
      final meters = List<Map<String, dynamic>>.from(dashboard['meters'] ?? []);
      Map<String, dynamic>? match;
      for (final meter in meters) {
        final number = (meter['meter_number'] ?? '').toString().replaceAll(RegExp(r'\D'), '');
        if (number == digits) {
          match = meter;
          break;
        }
      }
      final chosen = match;
      if (chosen != null) {
        setState(() {
          _selectedMeter = chosen;
          _selectedMeterKey = '${chosen['meter_number']}_${chosen['provider_code']}';
        });
        await _loadMeterHistory();
      }
    } catch (_) {}
  }

  String _smsImportSummary(Map<String, dynamic> result) {
    if (result['success'] == false && result['error'] != null) {
      return result['error'].toString();
    }
    if (result.containsKey('parsed')) {
      final parsed = Map<String, dynamic>.from(result['parsed'] as Map? ?? {});
      final meter = parsed['meter_number'] ?? '';
      if (result['duplicate'] == true) {
        return 'That token for meter $meter was already imported';
      }
      return 'Added ${parsed['units_kwh']} kWh to meter $meter';
    }
    final imported = result['imported'] ?? 0;
    final duplicates = result['duplicates'] ?? 0;
    final failed = result['failed'] ?? 0;
    return 'Imported $imported, already saved $duplicates, could not read $failed';
  }

  Future<void> _pasteTokenSms() async {
    final controller = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Paste token SMS'),
        content: TextField(
          controller: controller,
          minLines: 5,
          maxLines: 10,
          decoration: const InputDecoration(
            hintText: 'ESCOM Prepaid…',
            alignLabelWithHint: true,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Import token')),
        ],
      ),
    );
    final text = controller.text.trim();
    controller.dispose();
    if (confirmed != true || text.isEmpty) return;

    setState(() => _importingSms = true);
    final result = await ApiService.importEscomTokenSms(text);
    if (!mounted) return;
    setState(() => _importingSms = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(_smsImportSummary(result))),
    );
    if (result['success'] == true) {
      final parsed = result['parsed'];
      final meter = parsed is Map ? parsed['meter_number']?.toString() : null;
      await _refreshAfterSmsImport(meter);
    }
  }

  Future<void> _importDeviceSms({required bool quiet}) async {
    final bodies = await EscomSmsImportService.readEscomMessages();
    if (!mounted) return;
    if (bodies.isEmpty) {
      if (!quiet) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No ESCOM token texts found')),
        );
      }
      return;
    }
    setState(() => _importingSms = true);
    final result = await ApiService.importEscomTokenSmsBatch(bodies);
    if (!mounted) return;
    setState(() => _importingSms = false);
    final imported = result['imported'] as int? ?? 0;
    if (!quiet || imported > 0 || result['success'] == false) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_smsImportSummary(result))),
      );
    }
    if (imported > 0) {
      await _refreshAfterSmsImport(null);
    }
  }

  Widget _buildTokenSmsActions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: _importingSms ? null : _pasteTokenSms,
          icon: const Icon(Icons.content_paste_outlined, size: 18),
          label: Text(_importingSms ? 'Importing…' : 'Paste token SMS'),
        ),
        if (EscomSmsImportService.isAndroidDevice) ...[
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Import ESCOM token SMS'),
            subtitle: const Text(
              'Off until you turn this on. Only texts from ESCOM senders are read, and only after you allow SMS access.',
            ),
            value: _smsOptIn,
            onChanged: _importingSms ? null : _setSmsOptIn,
          ),
          if (_smsOptIn)
            OutlinedButton.icon(
              onPressed: _importingSms ? null : () => _importDeviceSms(quiet: false),
              icon: const Icon(Icons.sms_outlined, size: 18),
              label: const Text('Check ESCOM SMS'),
            ),
        ],
      ],
    );
  }

  Future<void> _scanMeterPhoto() async {
    if (_selectedMeter == null) return;

    final photo = await _imagePicker.pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
      // Keep uploads under the 3.5 MB API/nginx limit.
      maxWidth: 1600,
    );
    if (photo == null || !mounted) return;

    setState(() => _scanning = true);
    late Map<String, dynamic> result;
    try {
      final extracted = await _extractTextFromImage(photo.path)
          // ML Kit can hang on very large/odd photos on some devices — bound
          // it so the button never spins forever waiting on-device.
          .timeout(const Duration(seconds: 15), onTimeout: () => null);
      result = await ApiService.scanMeterPhoto(
        meterNumber: _selectedMeter!['meter_number'],
        providerCode: _selectedMeter!['provider_code'],
        imagePath: photo.path,
        extractedText: extracted,
      );
    } catch (e) {
      result = {'success': false, 'error': e.toString()};
    } finally {
      // Clear the "Scanning…" state as soon as the OCR call itself
      // finishes — it must not stay true while the confirm dialog is open,
      // otherwise the button looks stuck scanning long after OCR is done.
      if (mounted) setState(() => _scanning = false);
    }

    if (!mounted) return;
    if (result['success'] != true && result['detected'] == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result['error']?.toString() ?? 'Could not read meter photo')),
      );
      return;
    }
    final ocrMessage = result['ocr_message']?.toString();
    if (ocrMessage != null && ocrMessage.isNotEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(ocrMessage)));
    }
    await _showOcrConfirmDialog(result);
  }

  Future<void> _showOcrConfirmDialog(Map<String, dynamic> result) async {
    if (_selectedMeter == null) return;
    final meterNumber = _selectedMeter!['meter_number']?.toString() ?? '';
    final providerCode = _selectedMeter!['provider_code']?.toString() ?? '';
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => _OcrConfirmDialog(
        result: result,
        onSave: ({
          required double? currentReading,
          required double? balanceUnits,
          required bool acknowledgeAnomaly,
        }) {
          return ApiService.confirmMeterReading(
            meterNumber: meterNumber,
            providerCode: providerCode,
            currentReading: currentReading,
            balanceUnits: balanceUnits,
            acknowledgeAnomaly: acknowledgeAnomaly,
          );
        },
      ),
    );

    if (saved != true || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Meter reading saved')),
    );
    await _fetchLiveMeters();
    try {
      final dashboard = await ApiService.getMonitoringDashboard();
      if (!mounted) return;
      setState(() => _dashboard = dashboard);
      await _loadMeterHistory();
    } catch (e) {
      if (!mounted) return;
      final err = e is ApiException ? e.error : AppError.fromException(e);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Reading saved, but the dashboard could not refresh: ${err.message}')),
      );
    }
  }

  Future<void> _loadInitialData() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final results = await Future.wait([
        ApiService.getMonitoringDashboard(),
        ApiService.getSavedAccounts(),
        ApiService.getProviders(),
        ApiService.getTransactions(),
      ]);

      if (!mounted) return;

      final dashboard = results[0] as Map<String, dynamic>;
      final accounts = results[1] as List<SavedAccount>;
      final providers = results[2] as List<Provider>;
      final transactions = results[3] as List<Transaction>;

      setState(() {
        _dashboard = dashboard;
        _providers = providers;
        _transactions = transactions;
        _meterOptions = _buildMeterOptions(
          accounts,
          providers,
          transactions,
          List<Map<String, dynamic>>.from(dashboard['meters'] ?? []),
        );
        _loading = false;
      });
      await _consumeScanLink();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e is ApiException ? e.error : AppError.fromException(e);
        _loading = false;
      });
    }
  }

  Future<void> _consumeScanLink() async {
    final meterNumber = widget.focusMeterNumber;
    if (_scanLinkConsumed || meterNumber == null || meterNumber.isEmpty) return;
    _scanLinkConsumed = true;

    final provider = (widget.focusProviderCode ?? '').toUpperCase();
    _MeterOption? match;
    for (final option in _meterOptions) {
      if (option.meterNumber != meterNumber) continue;
      final code = option.providerCode.toUpperCase();
      if (provider.isEmpty || code == provider || code.contains(provider) || provider.contains(code)) {
        match = option;
        break;
      }
    }
    final focusProvider = widget.focusProviderCode;
    if (match == null && focusProvider != null && focusProvider.isNotEmpty) {
      match = _MeterOption(
        meterNumber: meterNumber,
        providerCode: focusProvider,
        label: meterNumber,
      );
      setState(() => _meterOptions = [..._meterOptions, match!]);
    }
    if (match != null) {
      await _onMeterSelected(match.key);
    }
    if (widget.openScan && mounted && _selectedMeter != null) {
      await _scanMeterPhoto();
    }
  }

  List<_MeterOption> _buildMeterOptions(
    List<SavedAccount> accounts,
    List<Provider> providers,
    List<Transaction> transactions,
    List<Map<String, dynamic>> monitoredMeters,
  ) {
    final options = <String, _MeterOption>{};

    void add(String meterNumber, String providerCode, String label) {
      final normalized = _resolveProviderCode(providerCode, providers);
      if (meterNumber.isEmpty || normalized == null) return;
      if (!_isMonitorableProvider(normalized, providers)) return;
      final key = '${meterNumber}_$normalized';
      options[key] = _MeterOption(
        meterNumber: meterNumber,
        providerCode: normalized,
        label: label,
      );
    }

    for (final account in accounts) {
      add(
        account.accountNumber,
        account.providerCode,
        account.nickname ?? account.customerName ?? account.accountNumber,
      );
    }

    for (final txn in transactions) {
      if (txn.status != 'success' && txn.status != 'completed') continue;
      add(
        txn.accountNumber,
        txn.providerCode,
        txn.customerName ?? txn.accountNumber,
      );
    }

    for (final meter in monitoredMeters) {
      add(
        meter['meter_number']?.toString() ?? '',
        meter['provider_code']?.toString() ?? '',
        meter['meter_number']?.toString() ?? '',
      );
    }

    final list = options.values.toList()
      ..sort((a, b) => a.label.compareTo(b.label));
    return list;
  }

  String? _resolveProviderCode(String raw, List<Provider> providers) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final upper = trimmed.toUpperCase();

    for (final provider in providers) {
      if (provider.code.toUpperCase() == upper) return provider.code;
    }

    const aliases = {
      'LLWB': 'LWB',
      'NRW': 'NRWB',
      'ESCOM_PREPAID': 'ESCOM',
      'ESCOM_POSTPAID': 'ESCOM',
    };
    final mapped = aliases[upper];
    if (mapped != null && providers.any((p) => p.code.toUpperCase() == mapped)) {
      return providers.firstWhere((p) => p.code.toUpperCase() == mapped).code;
    }

    for (final provider in providers) {
      final code = provider.code.toUpperCase();
      if (upper.contains(code) || code.contains(upper)) {
        return provider.code;
      }
    }

    if (upper.contains('ESCOM')) {
      for (final provider in providers) {
        if (provider.type == 'electricity') return provider.code;
      }
      return 'ESCOM';
    }

    if (upper.contains('WB') || upper.contains('WATER')) {
      final water = providers.where((p) => p.type == 'water').toList();
      if (water.isNotEmpty) return water.first.code;
    }

    return trimmed;
  }

  bool _isMonitorableProvider(String providerCode, List<Provider> providers) {
    for (final provider in providers) {
      if (provider.code == providerCode) {
        return provider.type == 'electricity' || provider.type == 'water';
      }
    }
    final upper = providerCode.toUpperCase();
    return upper.contains('ESCOM') ||
        upper.contains('WB') ||
        upper.contains('WATER') ||
        upper.contains('LWB') ||
        upper.contains('BWB') ||
        upper.contains('NRWB');
  }

  String? get _selectedMeterLabel {
    if (_selectedMeterKey == null) return null;
    for (final meter in _meterOptions) {
      if (meter.key == _selectedMeterKey) {
        return '${meter.label} (${meter.providerCode})';
      }
    }
    return null;
  }

  Future<void> _showMeterPicker() async {
    if (_selectingMeter) return;

    if (_meterOptions.isEmpty) {
      await _showAddMeterDialog();
      return;
    }

    final picked = await showModalBottomSheet<_MeterOption>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
              child: Text(
                'Select a meter',
                style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: _meterOptions.length,
                separatorBuilder: (_, __) => const Divider(height: 1, indent: 20, endIndent: 20),
                itemBuilder: (ctx, index) {
                  final meter = _meterOptions[index];
                  final isElectricity = meter.providerCode.toUpperCase().contains('ESCOM');
                  return ListTile(
                    leading: Icon(
                      isElectricity ? Icons.bolt : Icons.water_drop,
                      color: isElectricity ? AppColors.electricity : AppColors.water,
                    ),
                    title: Text(meter.label),
                    subtitle: Text('${meter.providerCode} · ${meter.meterNumber}'),
                    onTap: () => Navigator.pop(ctx, meter),
                  );
                },
              ),
            ),
            ListTile(
              leading: const Icon(Icons.add_circle_outline, color: AppColors.primary),
              title: const Text('Add meter manually'),
              onTap: () {
                Navigator.pop(ctx);
                _showAddMeterDialog();
              },
            ),
          ],
        ),
      ),
    );

    if (picked != null) {
      await _onMeterSelected(picked.key);
    }
  }

  Future<void> _showAddMeterDialog() async {
    final meterController = TextEditingController();
    final utilityProviders =
        _providers.where((p) => p.type == 'electricity' || p.type == 'water').toList();
    String? providerCode =
        utilityProviders.isNotEmpty ? utilityProviders.first.code : null;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final utilityProviders =
              _providers.where((p) => p.type == 'electricity' || p.type == 'water').toList();
          return AlertDialog(
            title: const Text('Add meter'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: meterController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Meter / account number',
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: providerCode,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Provider'),
                  items: utilityProviders
                      .map(
                        (p) => DropdownMenuItem(
                          value: p.code,
                          child: Text(p.name),
                        ),
                      )
                      .toList(),
                  onChanged: (value) => setDialogState(() => providerCode = value),
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
              ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Add')),
            ],
          );
        },
      ),
    );

    final meterNumber = meterController.text.trim();
    meterController.dispose();

    if (confirmed != true || meterNumber.isEmpty || providerCode == null) return;

    final key = '${meterNumber}_$providerCode';
    if (!_meterOptions.any((m) => m.key == key)) {
      setState(() {
        _meterOptions = [
          ..._meterOptions,
          _MeterOption(
            meterNumber: meterNumber,
            providerCode: providerCode!,
            label: meterNumber,
          ),
        ]..sort((a, b) => a.label.compareTo(b.label));
      });
    }

    await _onMeterSelected(key);
  }

  Map<String, dynamic> _computeStatistics(Map<String, dynamic>? historyData) {
    final readings = List<Map<String, dynamic>>.from(historyData?['history'] ?? []);
    final totalUnits = readings.fold<double>(
      0,
      (sum, r) => sum + ((r['units_used'] as num?)?.toDouble() ?? 0),
    );
    final days = _historyPeriod == 'week'
        ? 7
        : _historyPeriod == 'month'
            ? 30
            : 365;
    return {
      'total_units_consumed': totalUnits,
      'average_daily_usage': days > 0 ? totalUnits / days : 0,
      'reading_count': readings.length,
    };
  }

  Future<void> _loadMeterHistory() async {
    if (_selectedMeter == null) return;
    try {
      final history = await ApiService.getMeterHistory(
        _selectedMeter!['meter_number'],
        _selectedMeter!['provider_code'],
        _historyPeriod,
      );
      if (mounted) {
        setState(() {
          _meterHistory = {
            ...history,
            'statistics': _computeStatistics(history),
          };
        });
      }
    } catch (e) {
      if (!mounted) return;
      final err = e is ApiException ? e.error : AppError.fromException(e);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not load usage history: ${err.message}')),
      );
    }
  }

  Future<void> _onMeterSelected(String? key) async {
    if (key == null || key.isEmpty) {
      setState(() {
        _selectedMeterKey = null;
        _selectedMeter = null;
        _meterHistory = null;
      });
      return;
    }

    final option = _meterOptions.firstWhere((m) => m.key == key);
    setState(() {
      _selectingMeter = true;
      _selectedMeterKey = key;
    });

    try {
      final monitored = List<Map<String, dynamic>>.from(_dashboard?['meters'] ?? []);
      final alreadyMonitored = monitored.any(
        (m) =>
            m['meter_number'] == option.meterNumber &&
            m['provider_code'] == option.providerCode,
      );

      Map<String, dynamic> dashboard = _dashboard ?? {};
      if (!alreadyMonitored) {
        await ApiService.addMeterForMonitoring(
          option.meterNumber,
          option.providerCode,
        );
        dashboard = await ApiService.getMonitoringDashboard();
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Meter added for monitoring')),
          );
        }
      }

      Map<String, dynamic>? meter;
      for (final m in List<Map<String, dynamic>>.from(dashboard['meters'] ?? [])) {
        if (m['meter_number'] == option.meterNumber &&
            m['provider_code'] == option.providerCode) {
          meter = m;
          break;
        }
      }
      meter ??= {
        'meter_number': option.meterNumber,
        'provider_code': option.providerCode,
      };

      final accounts = await ApiService.getSavedAccounts();
      final providers = await ApiService.getProviders();

      if (!mounted) return;
      setState(() {
        _dashboard = dashboard;
        _selectedMeter = meter;
        _meterOptions = _buildMeterOptions(
          accounts,
          providers,
          _transactions,
          List<Map<String, dynamic>>.from(dashboard['meters'] ?? []),
        );
      });
      await _loadMeterHistory();
    } catch (e) {
      if (mounted) {
        final err = e is ApiException ? e.error : AppError.fromException(e);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not start monitoring this meter: ${err.message}')),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _selectingMeter = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (_loading) {
      return const Scaffold(
        backgroundColor: Colors.transparent,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null) {
      return Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(title: const Text('Real-Time Monitoring')),
        body: AppErrorView(error: _error!, onRetry: _loadInitialData),
      );
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('Real-Time Monitoring'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 16),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'LIVE',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadInitialData,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Choose a meter to track usage, balance, and alerts',
                style: TextStyle(
                  fontSize: 14,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
              const SizedBox(height: 16),
              _buildMeterSelector(isDark),
              const SizedBox(height: 24),
              _buildSummaryCards(isDark),
              const SizedBox(height: 24),
              if (_selectedMeter != null) ...[
                _buildSelectedMeterHeader(isDark),
                const SizedBox(height: 16),
                _buildUsageStats(isDark),
                const SizedBox(height: 24),
                _buildAlerts(isDark),
              ] else ...[
                _buildEmptySelection(isDark),
                const SizedBox(height: 16),
                _buildTokenSmsCard(isDark),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMeterSelector(bool isDark) {
    return FintechCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const FintechSectionLabel(title: 'Meter to monitor'),
          const SizedBox(height: 8),
          Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: _selectingMeter ? null : _showMeterPicker,
              borderRadius: BorderRadius.circular(12),
              child: InputDecorator(
                decoration: InputDecoration(
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                  suffixIcon: const Icon(Icons.arrow_drop_down),
                ),
                child: Text(
                  _selectedMeterLabel ??
                      (_meterOptions.isEmpty ? 'Tap to add a meter' : 'Select a meter…'),
                  style: TextStyle(
                    color: _selectedMeterLabel != null
                        ? Theme.of(context).colorScheme.onSurface
                        : Theme.of(context).hintColor,
                  ),
                ),
              ),
            ),
          ),
          if (_meterOptions.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Meters come from saved accounts and past electricity/water payments.',
                style: TextStyle(
                  fontSize: 12,
                  color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                ),
              ),
            ),
          if (_selectingMeter)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Row(
                children: [
                  const SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Setting up monitoring…',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildEmptySelection(bool isDark) {
    return FintechEmptyState(
      icon: Icons.speed_outlined,
      title: 'Select a meter',
      subtitle: 'Select a meter above to view usage and alerts',
    );
  }

  Widget _buildTokenSmsCard(bool isDark) {
    return FintechCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FintechSectionLabel(title: 'Token SMS'),
          const SizedBox(height: 8),
          Text(
            'Paste an ESCOM purchase text so units bought outside the app update the estimate.',
            style: TextStyle(
              fontSize: 12,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
          ),
          const SizedBox(height: 12),
          _buildTokenSmsActions(),
        ],
      ),
    );
  }

  Widget _buildSelectedMeterHeader(bool isDark) {
    final isElectricity =
        (_selectedMeter?['provider_code'] ?? '').toLowerCase().contains('escom');
    return FintechCard(
      accentColor: AppColors.primary,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: (isElectricity ? AppColors.electricity : AppColors.water).withAlpha(26),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isElectricity ? Icons.bolt : Icons.water_drop,
                  color: isElectricity ? AppColors.electricity : AppColors.water,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _selectedMeter?['meter_number'] ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
                    ),
                    Text(
                      _selectedMeter?['provider_code'] ?? '',
                      style: TextStyle(
                        fontSize: 12,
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
                    _balanceLabel(_selectedMeter),
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (_depletionLabel(_selectedMeter) != null)
                    Text(
                      _depletionLabel(_selectedMeter)!,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                      ),
                    ),
                  if (_estimateLabel(_selectedMeter) == null && _confirmedLabel(_selectedMeter) != null)
                    Text(
                      _confirmedLabel(_selectedMeter)!,
                      style: TextStyle(
                        fontSize: 11,
                        color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
                      ),
                    ),
                ],
              ),
            ],
          ),
          if (_estimateLabel(_selectedMeter) != null) ...[
            const SizedBox(height: 8),
            Text(
              _estimateLabel(_selectedMeter)!,
              style: TextStyle(
                fontSize: 12,
                color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
              ),
            ),
          ],
          if (_isLowBalanceWarning(_selectedMeter)) ...[
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.warning.withAlpha(26),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: AppColors.warning, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _selectedMeter?['meter_mode'] == 'postpaid'
                          ? 'Low balance — pay this bill before it lapses.'
                          : 'Low balance — top up before the units run out.',
                      style: const TextStyle(fontSize: 13),
                    ),
                  ),
                  TextButton(
                    onPressed: () => _openBuy(_selectedMeter),
                    child: Text(_buyLabel(_selectedMeter)),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _scanning ? null : _scanMeterPhoto,
            icon: _scanning
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.camera_alt_outlined, size: 18),
            label: Text(_scanning ? 'Scanning…' : 'Scan meter photo'),
          ),
          const SizedBox(height: 8),
          _buildTokenSmsActions(),
        ],
      ),
    );
  }

  Widget _buildSummaryCards(bool isDark) {
    final summary = _liveSummary ?? _dashboard?['summary'] ?? {};

    return Row(
      children: [
        Expanded(
          child: FintechMetricTile(
            label: 'Monitored',
            value: '${summary['total_meters'] ?? 0}',
            icon: Icons.speed,
            color: AppColors.primary,
            compact: true,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FintechMetricTile(
            label: 'Units Left',
            value: ((summary['total_balance_units'] as num?) ?? 0).toStringAsFixed(0),
            icon: Icons.battery_charging_full,
            color: AppColors.info,
            compact: true,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: FintechMetricTile(
            label: 'Low Balance',
            value: '${summary['low_balance_count'] ?? 0}',
            icon: Icons.warning_amber_rounded,
            color: AppColors.warning,
            compact: true,
          ),
        ),
      ],
    );
  }

  Widget _buildUsageStats(bool isDark) {
    final stats = _meterHistory?['statistics'] ?? {};

    return FintechCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const FintechSectionLabel(title: 'Usage Statistics'),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ['week', 'month', 'year'].map((period) {
              final isActive = _historyPeriod == period;
              return GestureDetector(
                onTap: () {
                  setState(() => _historyPeriod = period);
                  _loadMeterHistory();
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: isActive ? AppColors.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isActive
                          ? AppColors.primary
                          : (isDark ? AppColors.borderDark : AppColors.borderLight),
                    ),
                  ),
                  child: Text(
                    period[0].toUpperCase() + period.substring(1),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: isActive ? Colors.white : null,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: _buildUsageStat(
                  'Units Consumed',
                  '${(stats['total_units_consumed'] ?? 0).toStringAsFixed(1)}',
                  AppColors.primary,
                  isDark,
                ),
              ),
              Expanded(
                child: _buildUsageStat(
                  'Daily Average',
                  '${(stats['average_daily_usage'] ?? 0).toStringAsFixed(1)}',
                  AppColors.info,
                  isDark,
                ),
              ),
              Expanded(
                child: _buildUsageStat(
                  'Readings',
                  '${stats['reading_count'] ?? 0}',
                  AppColors.secondary,
                  isDark,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildUsageStat(String label, String value, Color color, bool isDark) {
    return Container(
      padding: const EdgeInsets.all(12),
      margin: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: color.withAlpha(13),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color),
          ),
          const SizedBox(height: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 10,
              color: isDark ? AppColors.textSecondaryDark : AppColors.textSecondaryLight,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildAlerts(bool isDark) {
    final alerts = (_dashboard?['alerts'] as List? ?? [])
        .where((a) => a['meter_number'] == _selectedMeter?['meter_number'])
        .toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const FintechSectionLabel(title: 'Alerts'),
            TextButton(
              onPressed: _showCreateAlertDialog,
              child: const Text('Add Alert'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (alerts.isEmpty)
          const FintechEmptyState(
            icon: Icons.notifications_none,
            title: 'No alerts configured',
            subtitle: 'No alerts configured for this meter',
          )
        else
          ...alerts.map<Widget>((alert) {
            final isLowBalance = alert['alert_type'] == 'low_balance';
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: FintechCard(
                accentColor: isLowBalance ? AppColors.warning : AppColors.error,
                child: Row(
                  children: [
                    Icon(
                      isLowBalance ? Icons.warning_amber_rounded : Icons.trending_up,
                      color: isLowBalance ? AppColors.warning : AppColors.error,
                      size: 20,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            isLowBalance ? 'Low Balance Alert' : 'High Usage Alert',
                            style: const TextStyle(fontWeight: FontWeight.w500),
                          ),
                          Text(
                            'Threshold: ${alert['threshold']}',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (isLowBalance)
                      TextButton(
                        onPressed: () => _openBuy(_selectedMeter),
                        child: Text(_buyLabel(_selectedMeter)),
                      ),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  void _showCreateAlertDialog() {
    if (_selectedMeter == null) return;

    String alertType = 'low_balance';
    double threshold = 50;

    showDialog(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Create Alert'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<String>(
                initialValue: alertType,
                decoration: const InputDecoration(labelText: 'Alert Type'),
                items: const [
                  DropdownMenuItem(value: 'low_balance', child: Text('Low Balance')),
                  DropdownMenuItem(value: 'high_usage', child: Text('High Usage')),
                ],
                onChanged: (value) => setDialogState(() => alertType = value!),
              ),
              const SizedBox(height: 16),
              TextFormField(
                initialValue: threshold.toString(),
                decoration: const InputDecoration(labelText: 'Threshold (units)'),
                keyboardType: TextInputType.number,
                onChanged: (value) => threshold = double.tryParse(value) ?? 50,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                final dialogContext = context;
                final navigator = Navigator.of(dialogContext);
                final messenger = ScaffoldMessenger.of(this.context);
                final result = await ApiService.createMeterAlert(
                  _selectedMeter!['meter_number'],
                  alertType,
                  threshold,
                );
                if (!dialogContext.mounted) return;
                navigator.pop();
                if (result['success'] == false) {
                  final err = AppError.fromApiResult(
                    result['error']?.toString(),
                    fallback: 'Failed to create alert',
                  );
                  messenger.showSnackBar(SnackBar(content: Text(err.message)));
                  return;
                }
                try {
                  final dashboard = await ApiService.getMonitoringDashboard();
                  if (!mounted) return;
                  setState(() => _dashboard = dashboard);
                  messenger.showSnackBar(
                    const SnackBar(content: Text('Alert created successfully')),
                  );
                } catch (e) {
                  final err = e is ApiException ? e.error : AppError.fromException(e);
                  messenger.showSnackBar(
                    SnackBar(content: Text('Alert created, but the dashboard could not refresh: ${err.message}')),
                  );
                }
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ScannedValue {
  final String title;
  final String subtitle;

  const _ScannedValue(this.title, this.subtitle);
}

_ScannedValue? _scannedValue(Map<String, dynamic> detected) {
  String? format(dynamic value) {
    final number = value is num ? value.toDouble() : double.tryParse('${value ?? ''}');
    if (number == null) return null;
    return number.toStringAsFixed(2);
  }

  final balance = format(detected['balance_units']);
  final reading = format(detected['current_reading']);
  if (balance == null && reading == null) return null;
  if (balance != null && (reading == null || balance == reading)) {
    return _ScannedValue('$balance units', 'Prepaid balance read from the meter');
  }
  if (reading != null && balance == null) {
    return _ScannedValue(reading, 'Cumulative reading');
  }
  return _ScannedValue('$balance units', 'Prepaid balance · register $reading');
}

class _OcrConfirmDialog extends StatefulWidget {
  final Map<String, dynamic> result;
  final Future<Map<String, dynamic>> Function({
    required double? currentReading,
    required double? balanceUnits,
    required bool acknowledgeAnomaly,
  }) onSave;

  const _OcrConfirmDialog({required this.result, required this.onSave});

  @override
  State<_OcrConfirmDialog> createState() => _OcrConfirmDialogState();
}

class _OcrConfirmDialogState extends State<_OcrConfirmDialog> {
  late final TextEditingController _readingController;
  late final TextEditingController _balanceController;
  late bool _editing;
  String? _error;
  bool _canOverride = false;
  bool _saving = false;

  Map<String, dynamic> get _detected => Map<String, dynamic>.from(widget.result['detected'] ?? {});

  @override
  void initState() {
    super.initState();
    _readingController = TextEditingController(text: _detected['current_reading']?.toString() ?? '');
    _balanceController = TextEditingController(text: _detected['balance_units']?.toString() ?? '');
    final parsed = widget.result['success'] == true ? _scannedValue(_detected) : null;
    _editing = parsed == null;
  }

  @override
  void dispose() {
    _readingController.dispose();
    _balanceController.dispose();
    super.dispose();
  }

  Future<void> _submit({required bool acknowledgeAnomaly}) async {
    double? reading;
    double? balance;
    if (_editing) {
      final readingText = _readingController.text.trim();
      final balanceText = _balanceController.text.trim();
      reading = readingText.isEmpty ? null : double.tryParse(readingText);
      balance = balanceText.isEmpty ? null : double.tryParse(balanceText);
      if ((readingText.isNotEmpty && reading == null) || (balanceText.isNotEmpty && balance == null)) {
        setState(() => _error = 'Enter a valid meter reading');
        return;
      }
      if (reading == null && balance == null) {
        setState(() => _error = 'Enter the cumulative reading, the prepaid balance, or both');
        return;
      }
    } else {
      double? parseNum(dynamic value) {
        if (value == null) return null;
        if (value is num) return value.toDouble();
        return double.tryParse(value.toString());
      }

      reading = parseNum(_detected['current_reading']);
      balance = parseNum(_detected['balance_units']);
    }

    setState(() {
      _saving = true;
      _error = null;
    });
    final save = await widget.onSave(
      currentReading: reading,
      balanceUnits: balance,
      acknowledgeAnomaly: acknowledgeAnomaly,
    );
    if (!mounted) return;
    if (save['success'] == true) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _saving = false;
      _editing = true;
      _canOverride = save['can_override'] == true;
      _error = save['error']?.toString() ?? 'Failed to save reading';
    });
  }

  @override
  Widget build(BuildContext context) {
    final summary = _scannedValue(_detected);
    return AlertDialog(
      title: const Text('Confirm meter reading'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!_editing && summary != null) ...[
              Text(
                summary.title,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                summary.subtitle,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13),
              ),
            ] else ...[
              Text(
                widget.result['success'] == true
                    ? 'Correct the number, then save.'
                    : 'We could not auto-read the display. Type the values from the meter, then save.',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _readingController,
                decoration: const InputDecoration(labelText: 'Cumulative reading (kWh)'),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _balanceController,
                decoration: const InputDecoration(labelText: 'Prepaid balance (units)'),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: Colors.red, fontSize: 13)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancel'),
        ),
        if (!_editing)
          TextButton(
            onPressed: _saving ? null : () => setState(() { _editing = true; _error = null; }),
            child: const Text("That's not right"),
          ),
        if (_canOverride)
          TextButton(
            onPressed: _saving ? null : () => _submit(acknowledgeAnomaly: true),
            child: const Text('Save anyway'),
          ),
        ElevatedButton(
          onPressed: _saving ? null : () => _submit(acknowledgeAnomaly: false),
          child: Text(_saving ? 'Saving…' : _editing ? 'Save' : 'Confirm'),
        ),
      ],
    );
  }
}
