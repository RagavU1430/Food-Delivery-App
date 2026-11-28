enum WalletTransactionType {
  topup,
  debit,
  refund,
  adjustment;

  static WalletTransactionType fromString(String? value) {
    return WalletTransactionType.values.firstWhere(
      (t) => t.name == value,
      orElse: () => WalletTransactionType.adjustment,
    );
  }
}

enum PaymentStatus {
  created,
  paid,
  failed;

  static PaymentStatus fromString(String? value) {
    return PaymentStatus.values.firstWhere(
      (s) => s.name == value,
      orElse: () => PaymentStatus.created,
    );
  }
}

enum PaymentMethod {
  upi('UPI'),
  card('Card'),
  netbanking('Netbanking');

  const PaymentMethod(this.displayName);
  final String displayName;

  static PaymentMethod fromString(String? value) {
    return PaymentMethod.values.firstWhere(
      (m) => m.name.toLowerCase() == value?.toLowerCase(),
      orElse: () => PaymentMethod.upi,
    );
  }
}

class TopUpLimits {
  const TopUpLimits({this.min = 50, this.max = 10000});

  final int min;
  final int max;

  factory TopUpLimits.fromJson(Map<String, dynamic> json) {
    return TopUpLimits(
      min: (json['min'] as num?)?.toInt() ?? 50,
      max: (json['max'] as num?)?.toInt() ?? 10000,
    );
  }

  Map<String, dynamic> toJson() => {'min': min, 'max': max};
}

class WalletSummary {
  const WalletSummary({
    required this.balance,
    required this.reservedAmount,
    required this.limits,
  });

  final int balance;
  final int reservedAmount;
  final TopUpLimits limits;

  int get availableBalance => balance - reservedAmount;
}

class WalletTransaction {
  const WalletTransaction({
    required this.id,
    required this.userId,
    required this.amount,
    required this.type,
    required this.note,
    required this.createdAt,
    this.orderId,
    this.paymentId,
  });

  final String id;
  final String userId;
  final int amount;
  final WalletTransactionType type;
  final String note;
  final DateTime createdAt;
  final String? orderId;
  final String? paymentId;

  bool get isCredit => amount > 0;

  factory WalletTransaction.fromJson(Map<String, dynamic> json) {
    return WalletTransaction(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      amount: (json['amount'] as num).toInt(),
      type: WalletTransactionType.fromString(json['type'] as String?),
      note: (json['note'] as String?) ?? '',
      createdAt: DateTime.parse(json['created_at'] as String),
      orderId: json['order_id'] as String?,
      paymentId: json['payment_id'] as String?,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'amount': amount,
      'type': type.name,
      'note': note,
      'created_at': createdAt.toIso8601String(),
      if (orderId != null) 'order_id': orderId,
      if (paymentId != null) 'payment_id': paymentId,
    };
  }
}

class PaymentRecord {
  const PaymentRecord({
    required this.id,
    required this.userId,
    required this.razorpayOrderId,
    required this.amount,
    required this.method,
    required this.status,
    required this.createdAt,
    this.razorpayPaymentId,
    this.failureReason,
    this.verifiedAt,
  });

  final String id;
  final String userId;
  final String razorpayOrderId;
  final int amount;
  final PaymentMethod method;
  final PaymentStatus status;
  final DateTime createdAt;
  final String? razorpayPaymentId;
  final String? failureReason;
  final DateTime? verifiedAt;

  PaymentRecord copyWith({
    PaymentStatus? status,
    String? razorpayPaymentId,
    String? failureReason,
    DateTime? verifiedAt,
  }) {
    return PaymentRecord(
      id: id,
      userId: userId,
      razorpayOrderId: razorpayOrderId,
      amount: amount,
      method: method,
      status: status ?? this.status,
      createdAt: createdAt,
      razorpayPaymentId: razorpayPaymentId ?? this.razorpayPaymentId,
      failureReason: failureReason ?? this.failureReason,
      verifiedAt: verifiedAt ?? this.verifiedAt,
    );
  }

  factory PaymentRecord.fromJson(Map<String, dynamic> json) {
    return PaymentRecord(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      razorpayOrderId: (json['razorpay_order_id'] as String?) ?? '',
      amount: (json['amount'] as num).toInt(),
      method: PaymentMethod.fromString(json['payment_method'] as String?),
      status: PaymentStatus.fromString(json['status'] as String?),
      createdAt: DateTime.parse(json['created_at'] as String),
      razorpayPaymentId: json['razorpay_payment_id'] as String?,
      failureReason: json['failure_reason'] as String?,
      verifiedAt: json['verified_at'] != null
          ? DateTime.tryParse(json['verified_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'razorpay_order_id': razorpayOrderId,
      'amount': amount,
      'payment_method': method.name,
      'status': status.name,
      'created_at': createdAt.toIso8601String(),
      if (razorpayPaymentId != null) 'razorpay_payment_id': razorpayPaymentId,
      if (failureReason != null) 'failure_reason': failureReason,
      if (verifiedAt != null) 'verified_at': verifiedAt!.toIso8601String(),
    };
  }
}
