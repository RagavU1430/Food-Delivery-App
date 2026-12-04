import 'menu_item.dart';
import 'wallet_models.dart';

enum SubscriptionStatus {
  active('Active'),
  paused('Paused'),
  cancelled('Cancelled');

  const SubscriptionStatus(this.displayName);
  final String displayName;

  static SubscriptionStatus fromString(String? value) {
    return SubscriptionStatus.values.firstWhere(
      (s) => s.name == value,
      orElse: () => SubscriptionStatus.active,
    );
  }
}

class MealSubscription {
  const MealSubscription({
    required this.id,
    required this.userId,
    required this.mealType,
    required this.menuItemId,
    required this.itemName,
    required this.dailyPrice,
    required this.status,
    required this.startDate,
    required this.createdAt,
    this.endDate,
    this.lastGeneratedDate,
  });

  final String id;
  final String userId;
  final MealType mealType;
  final String menuItemId;
  final String itemName;
  final int dailyPrice;
  final SubscriptionStatus status;
  final DateTime startDate;
  final DateTime? endDate;
  final DateTime? lastGeneratedDate;
  final DateTime createdAt;

  bool isActiveOn(DateTime date) {
    if (status != SubscriptionStatus.active) return false;
    final day = DateTime(date.year, date.month, date.day);
    final start = DateTime(startDate.year, startDate.month, startDate.day);
    if (day.isBefore(start)) return false;
    if (endDate != null) {
      final end = DateTime(endDate!.year, endDate!.month, endDate!.day);
      if (day.isAfter(end)) return false;
    }
    return true;
  }

  MealSubscription copyWith({
    String? menuItemId,
    String? itemName,
    int? dailyPrice,
    SubscriptionStatus? status,
    DateTime? startDate,
    DateTime? endDate,
    bool clearEndDate = false,
    DateTime? lastGeneratedDate,
  }) {
    return MealSubscription(
      id: id,
      userId: userId,
      mealType: mealType,
      menuItemId: menuItemId ?? this.menuItemId,
      itemName: itemName ?? this.itemName,
      dailyPrice: dailyPrice ?? this.dailyPrice,
      status: status ?? this.status,
      startDate: startDate ?? this.startDate,
      endDate: clearEndDate ? null : (endDate ?? this.endDate),
      lastGeneratedDate: lastGeneratedDate ?? this.lastGeneratedDate,
      createdAt: createdAt,
    );
  }

  factory MealSubscription.fromJson(Map<String, dynamic> json) {
    final menuObj = json['menu_items'] as Map<String, dynamic>?;
    return MealSubscription(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      mealType: MealType.fromString(json['meal_type'] as String?),
      menuItemId: json['menu_item_id'] as String,
      itemName: (json['item_name'] as String?) ??
          (menuObj?['name'] as String?) ??
          'Daily Meal',
      dailyPrice: (json['daily_price'] as num).toInt(),
      status: SubscriptionStatus.fromString(json['status'] as String?),
      startDate: DateTime.parse(json['start_date'] as String),
      endDate: json['end_date'] != null
          ? DateTime.tryParse(json['end_date'] as String)
          : null,
      lastGeneratedDate: json['last_generated_date'] != null
          ? DateTime.tryParse(json['last_generated_date'] as String)
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'meal_type': mealType.name,
      'menu_item_id': menuItemId,
      'item_name': itemName,
      'daily_price': dailyPrice,
      'status': status.name,
      'start_date': _dateOnly(startDate),
      if (endDate != null) 'end_date': _dateOnly(endDate!),
      if (lastGeneratedDate != null)
        'last_generated_date': _dateOnly(lastGeneratedDate!),
      'created_at': createdAt.toIso8601String(),
    };
  }
}

enum MealOrderStatus {
  scheduled('Scheduled'),
  confirmed('Confirmed'),
  dispatched('Dispatched'),
  delivered('Delivered'),
  cancelled('Cancelled'),
  failed('Failed');

  const MealOrderStatus(this.displayName);
  final String displayName;

  static MealOrderStatus fromString(String? value) {
    return MealOrderStatus.values.firstWhere(
      (s) => s.name == value,
      orElse: () => MealOrderStatus.scheduled,
    );
  }
}

class MealOrder {
  const MealOrder({
    required this.id,
    required this.userId,
    required this.menuItemId,
    required this.itemName,
    required this.isVeg,
    required this.mealType,
    required this.unitPrice,
    required this.total,
    required this.orderDate,
    required this.status,
    required this.createdAt,
    this.subscriptionId,
    this.addressId,
    this.quantity = 1,
    this.cancelReason,
    this.failureReason,
    this.confirmedAt,
    this.dispatchedAt,
    this.cancelledAt,
    this.deliveredAt,
  });

  final String id;
  final String userId;
  final String? subscriptionId;
  final String? addressId;
  final String menuItemId;
  final String itemName;
  final bool isVeg;
  final MealType mealType;
  final int quantity;
  final int unitPrice;
  final int total;
  final DateTime orderDate;
  final MealOrderStatus status;
  final String? cancelReason;
  final String? failureReason;
  final DateTime? confirmedAt;
  final DateTime? dispatchedAt;
  final DateTime? cancelledAt;
  final DateTime? deliveredAt;
  final DateTime createdAt;

  bool canCancelAt(DateTime now, AppSettings settings) {
    if (status != MealOrderStatus.scheduled &&
        status != MealOrderStatus.confirmed) {
      return false;
    }
    final slotStart = settings.slotStartFor(orderDate, mealType);
    final cutoff = slotStart.subtract(Duration(hours: settings.cutoffHours));
    return now.isBefore(cutoff);
  }

  MealOrder copyWith({
    MealOrderStatus? status,
    String? cancelReason,
    String? failureReason,
    DateTime? confirmedAt,
    DateTime? dispatchedAt,
    DateTime? cancelledAt,
    DateTime? deliveredAt,
  }) {
    return MealOrder(
      id: id,
      userId: userId,
      subscriptionId: subscriptionId,
      addressId: addressId,
      menuItemId: menuItemId,
      itemName: itemName,
      isVeg: isVeg,
      mealType: mealType,
      quantity: quantity,
      unitPrice: unitPrice,
      total: total,
      orderDate: orderDate,
      status: status ?? this.status,
      cancelReason: cancelReason ?? this.cancelReason,
      failureReason: failureReason ?? this.failureReason,
      confirmedAt: confirmedAt ?? this.confirmedAt,
      dispatchedAt: dispatchedAt ?? this.dispatchedAt,
      cancelledAt: cancelledAt ?? this.cancelledAt,
      deliveredAt: deliveredAt ?? this.deliveredAt,
      createdAt: createdAt,
    );
  }

  factory MealOrder.fromJson(Map<String, dynamic> json) {
    final menuObj = json['menu_items'] as Map<String, dynamic>?;
    return MealOrder(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      subscriptionId: json['subscription_id'] as String?,
      addressId: json['address_id'] as String?,
      menuItemId: json['menu_item_id'] as String,
      itemName: (json['item_name'] as String?) ??
          (menuObj?['name'] as String?) ??
          'Meal',
      isVeg: (json['is_veg'] as bool?) ?? (menuObj?['is_veg'] as bool?) ?? true,
      mealType: MealType.fromString(json['meal_type'] as String?),
      quantity: (json['quantity'] as num?)?.toInt() ?? 1,
      unitPrice: (json['unit_price'] as num).toInt(),
      total: (json['total'] as num).toInt(),
      orderDate: DateTime.parse(json['order_date'] as String),
      status: MealOrderStatus.fromString(json['status'] as String?),
      cancelReason: json['cancel_reason'] as String?,
      failureReason: json['failure_reason'] as String?,
      confirmedAt: json['confirmed_at'] != null
          ? DateTime.tryParse(json['confirmed_at'] as String)
          : null,
      dispatchedAt: json['dispatched_at'] != null
          ? DateTime.tryParse(json['dispatched_at'] as String)
          : null,
      cancelledAt: json['cancelled_at'] != null
          ? DateTime.tryParse(json['cancelled_at'] as String)
          : null,
      deliveredAt: json['delivered_at'] != null
          ? DateTime.tryParse(json['delivered_at'] as String)
          : null,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      if (subscriptionId != null) 'subscription_id': subscriptionId,
      if (addressId != null) 'address_id': addressId,
      'menu_item_id': menuItemId,
      'item_name': itemName,
      'is_veg': isVeg,
      'meal_type': mealType.name,
      'quantity': quantity,
      'unit_price': unitPrice,
      'total': total,
      'order_date': _dateOnly(orderDate),
      'status': status.name,
      if (cancelReason != null) 'cancel_reason': cancelReason,
      if (failureReason != null) 'failure_reason': failureReason,
      if (confirmedAt != null) 'confirmed_at': confirmedAt!.toIso8601String(),
      if (cancelledAt != null) 'cancelled_at': cancelledAt!.toIso8601String(),
      if (deliveredAt != null) 'delivered_at': deliveredAt!.toIso8601String(),
      'created_at': createdAt.toIso8601String(),
    };
  }
}

enum AppNotificationType {
  rechargeSuccess('recharge_success'),
  paymentFailed('payment_failed'),
  orderConfirmed('order_confirmed'),
  dailyDeduction('daily_deduction'),
  lowBalance('low_balance'),
  insufficientBalance('insufficient_balance'),
  orderCancelled('order_cancelled'),
  supportTicket('support_ticket');

  const AppNotificationType(this.dbValue);
  final String dbValue;

  static AppNotificationType fromString(String? value) {
    return AppNotificationType.values.firstWhere(
      (t) => t.dbValue == value || t.name == value,
      orElse: () => AppNotificationType.orderConfirmed,
    );
  }
}

class AppNotificationItem {
  const AppNotificationItem({
    required this.id,
    required this.userId,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    this.isRead = false,
  });

  final String id;
  final String userId;
  final AppNotificationType type;
  final String title;
  final String body;
  final bool isRead;
  final DateTime createdAt;

  AppNotificationItem copyWith({bool? isRead}) {
    return AppNotificationItem(
      id: id,
      userId: userId,
      type: type,
      title: title,
      body: body,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
    );
  }

  factory AppNotificationItem.fromJson(Map<String, dynamic> json) {
    return AppNotificationItem(
      id: json['id'] as String,
      userId: json['user_id'] as String,
      type: AppNotificationType.fromString(json['type'] as String?),
      title: (json['title'] as String?) ?? '',
      body: (json['body'] as String?) ?? '',
      isRead: (json['is_read'] as bool?) ?? false,
      createdAt: DateTime.parse(json['created_at'] as String),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'user_id': userId,
      'type': type.dbValue,
      'title': title,
      'body': body,
      'is_read': isRead,
      'created_at': createdAt.toIso8601String(),
    };
  }
}

class AppSettings {
  const AppSettings({
    this.cutoffHours = 2,
    this.topUpLimits = const TopUpLimits(min: 50, max: 10000),
    this.breakfastStart = '08:00',
    this.lunchStart = '13:00',
    this.dinnerStart = '20:00',
    this.supportPhone = '+919000000000',
  });

  final int cutoffHours;
  final TopUpLimits topUpLimits;
  final String breakfastStart;
  final String lunchStart;
  final String dinnerStart;
  final String supportPhone;

  AppSettings copyWith({
    int? cutoffHours,
    TopUpLimits? topUpLimits,
    String? breakfastStart,
    String? lunchStart,
    String? dinnerStart,
    String? supportPhone,
  }) {
    return AppSettings(
      cutoffHours: cutoffHours ?? this.cutoffHours,
      topUpLimits: topUpLimits ?? this.topUpLimits,
      breakfastStart: breakfastStart ?? this.breakfastStart,
      lunchStart: lunchStart ?? this.lunchStart,
      dinnerStart: dinnerStart ?? this.dinnerStart,
      supportPhone: supportPhone ?? this.supportPhone,
    );
  }

  DateTime slotStartFor(DateTime date, MealType mealType) {
    final hhmm = switch (mealType) {
      MealType.breakfast => breakfastStart,
      MealType.lunch => lunchStart,
      MealType.dinner => dinnerStart,
    };
    final parts = hhmm.split(':');
    final hour = int.tryParse(parts.first) ?? 8;
    final minute = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    return DateTime(date.year, date.month, date.day, hour, minute);
  }

  /// Meal start times are admin-configurable settings; this derives the
  /// customer ordering deadline without changing the server contract.
  DateTime orderCutoffFor(DateTime date, MealType mealType) {
    return slotStartFor(date, mealType)
        .subtract(Duration(hours: cutoffHours));
  }
}

String _dateOnly(DateTime d) {
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}

enum SupportTicketStatus {
  open('Open', 'open'),
  inProgress('In Progress', 'in_progress'),
  resolved('Resolved', 'resolved');

  const SupportTicketStatus(this.displayName, this.dbValue);
  final String displayName;
  final String dbValue;

  static SupportTicketStatus fromString(String? value) {
    return SupportTicketStatus.values.firstWhere(
      (s) => s.dbValue == value || s.name == value,
      orElse: () => SupportTicketStatus.open,
    );
  }
}

class SupportTicket {
  const SupportTicket({
    required this.id,
    required this.ticketCode,
    required this.userId,
    required this.category,
    required this.message,
    required this.status,
    required this.createdAt,
    this.userName = 'Student',
    this.userPhone = '',
    this.staffReply = '',
    this.handlerName = '',
    this.updatedAt,
    this.resolvedAt,
  });

  final String id;
  final String ticketCode;
  final String userId;
  final String category;
  final String message;
  final SupportTicketStatus status;
  final DateTime createdAt;
  final String userName;
  final String userPhone;
  final String staffReply;
  final String handlerName;
  final DateTime? updatedAt;
  final DateTime? resolvedAt;

  SupportTicket copyWith({
    SupportTicketStatus? status,
    String? staffReply,
    String? handlerName,
    DateTime? updatedAt,
    DateTime? resolvedAt,
  }) {
    return SupportTicket(
      id: id,
      ticketCode: ticketCode,
      userId: userId,
      category: category,
      message: message,
      status: status ?? this.status,
      createdAt: createdAt,
      userName: userName,
      userPhone: userPhone,
      staffReply: staffReply ?? this.staffReply,
      handlerName: handlerName ?? this.handlerName,
      updatedAt: updatedAt ?? this.updatedAt,
      resolvedAt: resolvedAt ?? this.resolvedAt,
    );
  }

  factory SupportTicket.fromJson(Map<String, dynamic> json) {
    return SupportTicket(
      id: json['id'] as String,
      ticketCode: (json['ticket_code'] as String?) ?? 'PG-TKT',
      userId: (json['user_id'] as String?) ?? '',
      category: (json['category'] as String?) ?? 'Other',
      message: (json['message'] as String?) ?? '',
      status: SupportTicketStatus.fromString(json['status'] as String?),
      createdAt: DateTime.parse(json['created_at'] as String),
      userName: (json['user_name'] as String?) ?? 'Student',
      userPhone: (json['user_phone'] as String?) ?? '',
      staffReply: (json['staff_reply'] as String?) ?? '',
      handlerName: (json['handler_name'] as String?) ?? '',
      updatedAt: json['updated_at'] != null
          ? DateTime.tryParse(json['updated_at'] as String)
          : null,
      resolvedAt: json['resolved_at'] != null
          ? DateTime.tryParse(json['resolved_at'] as String)
          : null,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'ticket_code': ticketCode,
      'user_id': userId,
      'category': category,
      'message': message,
      'status': status.dbValue,
      'created_at': createdAt.toIso8601String(),
      'user_name': userName,
      'user_phone': userPhone,
      'staff_reply': staffReply,
      'handler_name': handlerName,
      if (updatedAt != null) 'updated_at': updatedAt!.toIso8601String(),
      if (resolvedAt != null) 'resolved_at': resolvedAt!.toIso8601String(),
    };
  }
}
