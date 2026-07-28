import 'package:shared_preferences/shared_preferences.dart';
import 'dart:convert';

class SavedPaymentMethod {
  final String id;
  final String type; // 'meter', 'account', 'tv'
  final String label;
  final String value;
  final String? subLabel;
  final bool isDefault;

  SavedPaymentMethod({
    required this.id,
    required this.type,
    required this.label,
    required this.value,
    this.subLabel,
    this.isDefault = false,
  });

  factory SavedPaymentMethod.fromJson(Map<String, dynamic> json) {
    return SavedPaymentMethod(
      id: json['id'] as String,
      type: json['type'] as String,
      label: json['label'] as String,
      value: json['value'] as String,
      subLabel: json['subLabel'] as String?,
      isDefault: json['isDefault'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'label': label,
    'value': value,
    'subLabel': subLabel,
    'isDefault': isDefault,
  };

  SavedPaymentMethod copyWith({bool? isDefault}) {
    return SavedPaymentMethod(
      id: id,
      type: type,
      label: label,
      value: value,
      subLabel: subLabel,
      isDefault: isDefault ?? this.isDefault,
    );
  }
}

class PaymentMethodsService {
  static PaymentMethodsService? _instance;
  static PaymentMethodsService get instance =>
      _instance ??= PaymentMethodsService._();
  PaymentMethodsService._();

  static const String _storageKey = 'saved_payment_methods';

  Future<List<SavedPaymentMethod>> loadMethods({String? type}) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null) return [];
      final list = jsonDecode(raw) as List;
      final all = list
          .map((e) => SavedPaymentMethod.fromJson(e as Map<String, dynamic>))
          .toList();
      if (type != null) return all.where((m) => m.type == type).toList();
      return all;
    } catch (_) {
      return [];
    }
  }

  Future<void> saveMethod(SavedPaymentMethod method) async {
    final methods = await loadMethods();
    // Remove duplicate by value+type
    methods.removeWhere(
      (m) => m.value == method.value && m.type == method.type,
    );
    methods.insert(0, method);
    await _save(methods);
  }

  Future<void> deleteMethod(String id) async {
    final methods = await loadMethods();
    methods.removeWhere((m) => m.id == id);
    await _save(methods);
  }

  Future<void> setDefault(String id) async {
    final methods = await loadMethods();
    final updated = methods
        .map((m) => m.copyWith(isDefault: m.id == id))
        .toList();
    await _save(updated);
  }

  Future<SavedPaymentMethod?> getDefault(String type) async {
    final methods = await loadMethods(type: type);
    try {
      return methods.firstWhere((m) => m.isDefault);
    } catch (_) {
      return methods.isNotEmpty ? methods.first : null;
    }
  }

  Future<void> _save(List<SavedPaymentMethod> methods) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _storageKey,
      jsonEncode(methods.map((m) => m.toJson()).toList()),
    );
  }
}
