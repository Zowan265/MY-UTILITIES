import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:share_plus/share_plus.dart';
import '../utils/platform_utils.dart';
import '../utils/theme.dart';
import '../widgets/fintech_components.dart';

class QRCodeTab extends StatefulWidget {
  const QRCodeTab({super.key});

  @override
  State<QRCodeTab> createState() => _QRCodeTabState();
}

class _QRCodeTabState extends State<QRCodeTab> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  final _meterController = TextEditingController();
  final _amountController = TextEditingController();
  String? _generatedQRData;
  String _selectedProvider = 'ESCOM';
  bool _isScanning = false;

  final List<Map<String, dynamic>> _providers = [
    {'code': 'ESCOM', 'name': 'ESCOM', 'icon': Icons.bolt, 'color': AppColors.electricity},
    {'code': 'LLWB', 'name': 'Lilongwe Water', 'icon': Icons.water_drop, 'color': AppColors.water},
    {'code': 'BWB', 'name': 'Blantyre Water', 'icon': Icons.water_drop, 'color': AppColors.info},
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  void _generatePaymentQR() {
    if (_meterController.text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter meter number')),
      );
      return;
    }

    final amount = double.tryParse(_amountController.text) ?? 0;
    
    setState(() {
      _generatedQRData = 'myutilities://pay?meter=${_meterController.text}&provider=$_selectedProvider&amount=$amount';
    });
  }

  void _shareQR() {
    if (_generatedQRData != null) {
      Share.share(
        'Pay my utility bill:\nMeter: ${_meterController.text}\nProvider: $_selectedProvider\nAmount: MWK ${_amountController.text}\n\nScan with My Utilities app or open: $_generatedQRData',
        subject: 'Utility Payment QR Code',
      );
    }
  }

  void _handleScannedCode(String code) async {
    setState(() => _isScanning = false);
    
    // Parse the QR code
    if (code.startsWith('myutilities://pay')) {
      final uri = Uri.parse(code);
      final meter = uri.queryParameters['meter'];
      final provider = uri.queryParameters['provider'];
      final amount = uri.queryParameters['amount'];
      
      _showPaymentConfirmation(meter, provider, amount);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Invalid QR code')),
      );
    }
  }

  void _showPaymentConfirmation(String? meter, String? provider, String? amount) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Theme.of(context).scaffoldBackgroundColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.qr_code_scanner, size: 48, color: AppColors.primary),
            const SizedBox(height: 16),
            Text(
              'Payment Request',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 20),
            _buildDetailRow('Provider', provider ?? 'Unknown'),
            _buildDetailRow('Meter', meter ?? 'Unknown'),
            if (amount != null && amount != '0')
              _buildDetailRow('Amount', 'MWK $amount', isMoney: true),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: () {
                      Navigator.pop(context);
                      // Navigate to payment screen with pre-filled data
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Proceeding to payment...')),
                      );
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                    ),
                    child: const Text('Pay Now'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {bool isMoney = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: Theme.of(context).textTheme.bodySmall),
          isMoney
              ? FintechMoneyText(
                  amount: value.replaceFirst('MWK ', ''),
                  fontSize: 14,
                )
              : Text(value, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontSize: 14)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('QR Codes'),
        centerTitle: true,
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.qr_code), text: 'Generate'),
            Tab(icon: Icon(Icons.qr_code_scanner), text: 'Scan'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: <Widget>[
          // Generate Tab
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const FintechSectionLabel(title: 'Select Provider'),
                const SizedBox(height: 12),
                Row(
                  children: _providers.map<Widget>((provider) {
                    final isSelected = _selectedProvider == provider['code'];
                    final color = provider['color'] as Color;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: FintechCard(
                          padding: const EdgeInsets.all(12),
                          onTap: () => setState(() => _selectedProvider = provider['code']),
                          accentColor: isSelected ? color : null,
                          interactive: isSelected,
                          child: Column(
                            children: [
                              Icon(provider['icon'], color: color, size: 24),
                              const SizedBox(height: 4),
                              Text(
                                provider['name'],
                                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                      color: isSelected ? color : null,
                                    ),
                                textAlign: TextAlign.center,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                
                const SizedBox(height: 20),
                
                // Meter Number
                TextField(
                  controller: _meterController,
                  decoration: InputDecoration(
                    labelText: 'Meter Number',
                    hintText: 'Enter meter number',
                    prefixIcon: const Icon(Icons.electric_meter),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                
                const SizedBox(height: 12),
                
                // Amount (optional)
                TextField(
                  controller: _amountController,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: 'Amount (Optional)',
                    hintText: 'Enter amount',
                    prefixIcon: const Icon(Icons.attach_money),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                
                const SizedBox(height: 20),
                
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _generatePaymentQR,
                    icon: const Icon(Icons.qr_code),
                    label: const Text('Generate QR Code'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                
                if (_generatedQRData != null) ...[
                  const SizedBox(height: 24),
                  Center(
                    child: FintechCard(
                      padding: const EdgeInsets.all(20),
                      child: QrImageView(
                        data: _generatedQRData!,
                        version: QrVersions.auto,
                        size: 200,
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Center(
                    child: TextButton.icon(
                      onPressed: _shareQR,
                      icon: const Icon(Icons.share),
                      label: const Text('Share QR Code'),
                    ),
                  ),
                ],
              ],
            ),
          ),
          
          // Scan Tab
          supportsQrScanner
              ? (_isScanning
                  ? MobileScanner(
                      onDetect: (capture) {
                        final List<Barcode> barcodes = capture.barcodes;
                        for (final barcode in barcodes) {
                          if (barcode.rawValue != null) {
                            _handleScannedCode(barcode.rawValue!);
                            break;
                          }
                        }
                      },
                    )
                  : Center(
                      child: FintechEmptyState(
                        icon: Icons.qr_code_scanner,
                        title: 'Scan QR Code',
                        subtitle: 'Scan a payment QR code to pay instantly',
                        action: ElevatedButton.icon(
                          onPressed: () => setState(() => _isScanning = true),
                          icon: const Icon(Icons.camera_alt),
                          label: const Text('Start Scanning'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 32,
                              vertical: 16,
                            ),
                          ),
                        ),
                      ),
                    ))
              : Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: FintechEmptyState(
                      icon: Icons.qr_code,
                      title: 'QR scanning unavailable',
                      subtitle:
                          'QR scanning is available on iOS and Android. '
                          'On macOS, use Generate to create a QR code or paste a payment link.',
                    ),
                  ),
                ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    _meterController.dispose();
    _amountController.dispose();
    super.dispose();
  }
}
