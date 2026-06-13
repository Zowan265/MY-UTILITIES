class User {
  final String id;
  final String phone;
  final String? email;
  final String fullName;
  final bool isAdmin;
  final bool isVerified;
  final String? language;
  final String? theme;

  User({
    required this.id,
    required this.phone,
    this.email,
    required this.fullName,
    this.isAdmin = false,
    this.isVerified = false,
    this.language,
    this.theme,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id']?.toString() ?? '',
      phone: json['phone']?.toString() ?? '',
      email: json['email']?.toString(),
      fullName: json['full_name'] ?? json['fullName'] ?? '',
      isAdmin: _asBool(json['is_admin']),
      isVerified: _asBool(json['is_verified']),
      language: json['language']?.toString(),
      theme: json['theme']?.toString(),
    );
  }

  static bool _asBool(dynamic value) {
    if (value is bool) return value;
    if (value is int) return value != 0;
    if (value is String) {
      final normalized = value.toLowerCase();
      return normalized == 'true' || normalized == '1';
    }
    return false;
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'phone': phone,
      'email': email,
      'full_name': fullName,
      'is_admin': isAdmin,
      'is_verified': isVerified,
      'language': language,
      'theme': theme,
    };
  }
}

class Provider {
  final String code;
  final String name;
  final String type;
  final String? icon;
  final String? color;
  final String? accountLabel;
  final bool isActive;

  Provider({
    required this.code,
    required this.name,
    required this.type,
    this.icon,
    this.color,
    this.accountLabel,
    this.isActive = true,
  });

  factory Provider.fromJson(Map<String, dynamic> json) {
    return Provider(
      code: json['code'] ?? '',
      name: json['name'] ?? '',
      type: json['type'] ?? '',
      icon: json['icon'],
      color: json['color'],
      accountLabel: json['account_label'],
      isActive: json['is_active'] ?? true,
    );
  }
}

class Transaction {
  final String id;
  final String userId;
  final String providerCode;
  final String accountNumber;
  final double amount;
  final double? fee;
  final double? total;
  final double? creditRepayment;
  final String status;
  final String? reference;
  final String? token;
  final String? packageName;
  final String? customerName;
  final DateTime createdAt;
  final DateTime? expiresAt;

  Transaction({
    required this.id,
    required this.userId,
    required this.providerCode,
    required this.accountNumber,
    required this.amount,
    this.fee,
    this.total,
    this.creditRepayment,
    required this.status,
    this.reference,
    this.token,
    this.packageName,
    this.customerName,
    required this.createdAt,
    this.expiresAt,
  });

  factory Transaction.fromJson(Map<String, dynamic> json) {
    return Transaction(
      id: json['id'] ?? '',
      userId: json['user_id'] ?? '',
      providerCode: json['provider_code'] ?? '',
      accountNumber: json['account_number'] ?? '',
      amount: (json['amount'] ?? 0).toDouble(),
      fee: json['fee'] != null ? (json['fee'] as num).toDouble() : null,
      total: json['total'] != null ? (json['total'] as num).toDouble() : null,
      creditRepayment: json['credit_repayment'] != null
          ? (json['credit_repayment'] as num).toDouble()
          : null,
      status: json['status'] ?? 'pending',
      reference: json['reference'],
      token: json['token'],
      packageName: json['package_name'],
      customerName: json['customer_name'],
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'])
          : DateTime.now(),
      expiresAt: json['expires_at'] != null
          ? DateTime.parse(json['expires_at'])
          : null,
    );
  }

  double get checkoutTotal =>
      total ?? (amount + (fee ?? amount * 0.04));
}

class SavedAccount {
  final String id;
  final String userId;
  final String providerCode;
  final String accountNumber;
  final String? customerName;
  final String? nickname;

  SavedAccount({
    required this.id,
    required this.userId,
    required this.providerCode,
    required this.accountNumber,
    this.customerName,
    this.nickname,
  });

  factory SavedAccount.fromJson(Map<String, dynamic> json) {
    return SavedAccount(
      id: json['id'] ?? '',
      userId: json['user_id'] ?? '',
      providerCode: json['provider_code'] ?? json['provider'] ?? '',
      accountNumber: json['account_number'] ?? '',
      customerName: json['customer_name'],
      nickname: json['nickname'],
    );
  }
}

class TvPackage {
  final String id;
  final String providerCode;
  final String name;
  final double price;
  final int? channels;
  final String? description;

  TvPackage({
    required this.id,
    required this.providerCode,
    required this.name,
    required this.price,
    this.channels,
    this.description,
  });

  factory TvPackage.fromJson(Map<String, dynamic> json) {
    return TvPackage(
      id: json['id'] ?? '',
      providerCode: json['provider_code'] ?? '',
      name: json['name'] ?? '',
      price: (json['price'] ?? 0).toDouble(),
      channels: json['channels'],
      description: json['description'],
    );
  }
}

class Subscription {
  final String id;
  final String userId;
  final String providerCode;
  final String accountNumber;
  final String? packageName;
  final double? amount;
  final String status;
  final DateTime? expiresAt;

  Subscription({
    required this.id,
    required this.userId,
    required this.providerCode,
    required this.accountNumber,
    this.packageName,
    this.amount,
    required this.status,
    this.expiresAt,
  });

  factory Subscription.fromJson(Map<String, dynamic> json) {
    return Subscription(
      id: json['id'] ?? '',
      userId: json['user_id'] ?? '',
      providerCode: json['provider_code'] ?? '',
      accountNumber: json['account_number'] ?? '',
      packageName: json['package_name'],
      amount: json['amount']?.toDouble(),
      status: json['status'] ?? 'active',
      expiresAt: json['expires_at'] != null
          ? DateTime.parse(json['expires_at'])
          : null,
    );
  }
}
