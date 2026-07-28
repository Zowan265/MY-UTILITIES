import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../theme/app_theme.dart';
import '../../services/payment_methods_service.dart';

class SavedPaymentMethodsScreen extends StatefulWidget {
  const SavedPaymentMethodsScreen({super.key});

  @override
  State<SavedPaymentMethodsScreen> createState() =>
      _SavedPaymentMethodsScreenState();
}

class _SavedPaymentMethodsScreenState extends State<SavedPaymentMethodsScreen> {
  List<SavedPaymentMethod> _methods = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    final methods = await PaymentMethodsService.instance.loadMethods();
    if (mounted) {
      setState(() {
        _methods = methods;
        _isLoading = false;
      });
    }
  }

  Future<void> _delete(String id) async {
    await PaymentMethodsService.instance.deleteMethod(id);
    await _load();
  }

  Future<void> _setDefault(String id) async {
    await PaymentMethodsService.instance.setDefault(id);
    await _load();
  }

  Future<void> _addMethod() async {
    final result = await showModalBottomSheet<SavedPaymentMethod>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => const _AddPaymentMethodSheet(),
    );
    if (result != null) {
      await PaymentMethodsService.instance.saveMethod(result);
      await _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.backgroundLight,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Saved Payment Methods',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF1A1A1A),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.add_rounded, color: Color(0xFF4F46E5)),
            onPressed: _addMethod,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _methods.isEmpty
          ? _buildEmpty()
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: _methods.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final m = _methods[index];
                return _MethodCard(
                  method: m,
                  onDelete: () => _delete(m.id),
                  onSetDefault: () => _setDefault(m.id),
                );
              },
            ),
      floatingActionButton: _methods.isNotEmpty
          ? FloatingActionButton.extended(
              onPressed: _addMethod,
              backgroundColor: AppTheme.primary,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add_rounded),
              label: Text(
                'Add Method',
                style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
              ),
            )
          : null,
    );
  }

  Widget _buildEmpty() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.credit_card_outlined,
              size: 36,
              color: Color(0xFF3B82F6),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No saved methods',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF1A1A1A),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Save meters, accounts & subscriptions for quick access',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: AppTheme.textMuted,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: _addMethod,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: Text(
              'Add Payment Method',
              style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primary,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MethodCard extends StatelessWidget {
  final SavedPaymentMethod method;
  final VoidCallback onDelete;
  final VoidCallback onSetDefault;

  const _MethodCard({
    required this.method,
    required this.onDelete,
    required this.onSetDefault,
  });

  IconData get _icon {
    switch (method.type) {
      case 'meter':
        return Icons.bolt_rounded;
      case 'account':
        return Icons.water_drop_rounded;
      case 'tv':
        return Icons.tv_rounded;
      default:
        return Icons.credit_card_outlined;
    }
  }

  Color get _color {
    switch (method.type) {
      case 'meter':
        return const Color(0xFFF59E0B);
      case 'account':
        return const Color(0xFF3B82F6);
      case 'tv':
        return const Color(0xFF8B5CF6);
      default:
        return const Color(0xFF4F46E5);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: method.isDefault
              ? const Color(0xFF4F46E5).withAlpha(77)
              : const Color(0xFFF0F0F0),
        ),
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
            decoration: BoxDecoration(
              color: _color.withAlpha(25),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(_icon, color: _color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        method.label,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF1A1A1A),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (method.isDefault)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF4F46E5).withAlpha(20),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Default',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10,
                            color: const Color(0xFF4F46E5),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  method.value,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: AppTheme.textMuted,
                  ),
                ),
                if (method.subLabel != null)
                  Text(
                    method.subLabel!,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      color: const Color(0xFFBDBDBD),
                    ),
                  ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(
              Icons.more_vert_rounded,
              color: Color(0xFF9E9E9E),
              size: 20,
            ),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            onSelected: (val) {
              if (val == 'default') onSetDefault();
              if (val == 'delete') onDelete();
            },
            itemBuilder: (_) => [
              if (!method.isDefault)
                PopupMenuItem(
                  value: 'default',
                  child: Row(
                    children: [
                      const Icon(
                        Icons.star_outline_rounded,
                        size: 18,
                        color: Color(0xFF4F46E5),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Set as default',
                        style: GoogleFonts.plusJakartaSans(fontSize: 13),
                      ),
                    ],
                  ),
                ),
              PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(
                      Icons.delete_outline_rounded,
                      size: 18,
                      color: AppTheme.error,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Remove',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        color: AppTheme.error,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _AddPaymentMethodSheet extends StatefulWidget {
  const _AddPaymentMethodSheet();

  @override
  State<_AddPaymentMethodSheet> createState() => _AddPaymentMethodSheetState();
}

class _AddPaymentMethodSheetState extends State<_AddPaymentMethodSheet> {
  String _selectedType = 'meter';
  final _labelCtrl = TextEditingController();
  final _valueCtrl = TextEditingController();
  final _subLabelCtrl = TextEditingController();

  final _types = [
    {
      'value': 'meter',
      'label': 'Electricity Meter',
      'icon': Icons.bolt_rounded,
    },
    {
      'value': 'account',
      'label': 'Water Account',
      'icon': Icons.water_drop_rounded,
    },
    {'value': 'tv', 'label': 'TV Subscription', 'icon': Icons.tv_rounded},
  ];

  String get _valuePlaceholder {
    switch (_selectedType) {
      case 'meter':
        return 'Meter number (e.g. 01234567890)';
      case 'account':
        return 'Account number';
      case 'tv':
        return 'Smart card / IUC number';
      default:
        return 'Account number';
    }
  }

  void _submit() {
    if (_labelCtrl.text.trim().isEmpty || _valueCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please fill in all required fields')),
      );
      return;
    }
    final method = SavedPaymentMethod(
      id: 'pm_${DateTime.now().millisecondsSinceEpoch}',
      type: _selectedType,
      label: _labelCtrl.text.trim(),
      value: _valueCtrl.text.trim(),
      subLabel: _subLabelCtrl.text.trim().isNotEmpty
          ? _subLabelCtrl.text.trim()
          : null,
    );
    Navigator.pop(context, method);
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        left: 20,
        right: 20,
        top: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: const Color(0xFFE0E0E0),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Add Payment Method',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF1A1A1A),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Type',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.textMuted,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: _types.map((t) {
              final isSelected = _selectedType == t['value'];
              return Expanded(
                child: GestureDetector(
                  onTap: () =>
                      setState(() => _selectedType = t['value'] as String),
                  child: Container(
                    margin: EdgeInsets.only(
                      right: _types.indexOf(t) < _types.length - 1 ? 8 : 0,
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF4F46E5)
                          : const Color(0xFFF5F5F5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Column(
                      children: [
                        Icon(
                          t['icon'] as IconData,
                          size: 18,
                          color: isSelected
                              ? Colors.white
                              : const Color(0xFF9E9E9E),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          (t['label'] as String).split(' ').first,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: isSelected
                                ? Colors.white
                                : const Color(0xFF9E9E9E),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _labelCtrl,
            decoration: InputDecoration(
              labelText: 'Nickname / Label *',
              hintText: 'e.g. Home Meter, Office Water',
              prefixIcon: const Icon(Icons.label_outline_rounded, size: 20),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _valueCtrl,
            decoration: InputDecoration(
              labelText: 'Account / Reference Number *',
              hintText: _valuePlaceholder,
              prefixIcon: const Icon(Icons.tag_rounded, size: 20),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            keyboardType: TextInputType.number,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _subLabelCtrl,
            decoration: InputDecoration(
              labelText: 'Additional Info (optional)',
              hintText: 'e.g. Provider name, package',
              prefixIcon: const Icon(Icons.info_outline_rounded, size: 20),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _submit,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                'Save Method',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
