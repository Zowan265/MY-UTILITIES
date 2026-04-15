class Provider {
  final String code;
  final String name;
  final String type;

  Provider({required this.code, required this.name, required this.type});

  factory Provider.fromJson(Map<String, dynamic> json) {
    return Provider(
      code: json['code'] ?? '',
      name: json['name'] ?? '',
      type: json['type'] ?? '',
    );
  }
}

class Transaction {
  final String id;
  final String providerCode;
  final String accountNumber;
  final double amount;
  final String status;
  final String? reference;
  final String? token;
  final DateTime createdAt;

  Transaction({
    required this.id,
    required this.providerCode,
    required this.accountNumber,
    required this.amount,
    required this.status,
    this.reference,
    this.token,
    required this.createdAt,
  });

  factory Transaction.fromJson(Map<String, dynamic> json) {
    return Transaction(
      id: json['id'] ?? '',
      providerCode: json['provider_code'] ?? '',
      accountNumber: json['account_number'] ?? '',
      amount: (json['amount'] ?? 0).toDouble(),
      status: json['status'] ?? 'pending',
      reference: json['reference'],
      token: json['token'],
      createdAt: json['created_at'] != null 
          ? DateTime.parse(json['created_at']) 
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'provider_code': providerCode,
      'account_number': accountNumber,
      'amount': amount,
      'status': status,
      'reference': reference,
      'token': token,
      'created_at': createdAt.toIso8601String(),
    };
  }
}

class SavedAccount {
  final String id;
  final String provider;
  final String accountNumber;
  final String? nickname;

  SavedAccount({
    required this.id,
    required this.provider,
    required this.accountNumber,
    this.nickname,
  });

  factory SavedAccount.fromJson(Map<String, dynamic> json) {
    return SavedAccount(
      id: json['id'] ?? '',
      provider: json['provider'] ?? '',
      accountNumber: json['account_number'] ?? '',
      nickname: json['nickname'],
    );
  }
}

class User {
  final String id;
  final String phone;
  final String fullName;
  final String? email;
  final bool isAdmin;
  final bool isVerified;

  User({
    required this.id,
    required this.phone,
    required this.fullName,
    this.email,
    this.isAdmin = false,
    this.isVerified = false,
  });

  factory User.fromJson(Map<String, dynamic> json) {
    return User(
      id: json['id'] ?? '',
      phone: json['phone'] ?? '',
      fullName: json['full_name'] ?? '',
      email: json['email'],
      isAdmin: json['is_admin'] ?? false,
      isVerified: json['is_verified'] ?? false,
    );
  }
}
