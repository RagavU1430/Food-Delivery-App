import 'menu_item.dart';
import 'subscription_models.dart';
import 'user_profile.dart';
import 'wallet_models.dart';

class AdminAllowlistEntry {
  const AdminAllowlistEntry({
    required this.phone,
    required this.note,
    required this.isRoot,
    required this.createdAt,
  });

  final String phone;
  final String note;
  final bool isRoot;
  final DateTime createdAt;

  factory AdminAllowlistEntry.fromJson(Map<String, dynamic> json) {
    return AdminAllowlistEntry(
      phone: (json['phone'] as String?) ?? '',
      note: (json['note'] as String?) ?? '',
      isRoot: (json['is_root'] as bool?) ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
    );
  }
}

class AdminUserSummary {
  const AdminUserSummary({
    required this.id,
    required this.name,
    required this.phone,
    required this.email,
    required this.role,
    required this.isActive,
    required this.balance,
    required this.activeSubscriptions,
    required this.isRootAdmin,
    required this.createdAt,
  });

  final String id;
  final String name;
  final String phone;
  final String email;
  final UserRole role;
  final bool isActive;
  final int balance;
  final int activeSubscriptions;
  final bool isRootAdmin;
  final DateTime createdAt;

  factory AdminUserSummary.fromJson(Map<String, dynamic> json) {
    return AdminUserSummary(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? 'User',
      phone: (json['phone'] as String?) ?? '',
      email: (json['email'] as String?) ?? '',
      role: UserRole.fromString(json['role'] as String?),
      isActive: (json['is_active'] as bool?) ?? true,
      balance: (json['balance'] as num?)?.toInt() ?? 0,
      activeSubscriptions: (json['active_subscriptions'] as num?)?.toInt() ?? 0,
      isRootAdmin: (json['is_root_admin'] as bool?) ?? false,
      createdAt: json['created_at'] != null
          ? DateTime.parse(json['created_at'] as String)
          : DateTime.now(),
    );
  }
}

class AdminSubscriptionView {
  const AdminSubscriptionView({
    required this.subscription,
    required this.userName,
    required this.userPhone,
  });

  final MealSubscription subscription;
  final String userName;
  final String userPhone;

  factory AdminSubscriptionView.fromJson(Map<String, dynamic> json) {
    final profile = json['profiles'] as Map<String, dynamic>?;
    return AdminSubscriptionView(
      subscription: MealSubscription.fromJson(json),
      userName: (profile?['name'] as String?) ?? 'Student',
      userPhone: (profile?['phone'] as String?) ?? '',
    );
  }
}

class AdminOrderView {
  const AdminOrderView({
    required this.order,
    required this.userName,
    required this.userPhone,
    this.addressSummary,
  });

  final MealOrder order;
  final String userName;
  final String userPhone;
  final String? addressSummary;

  factory AdminOrderView.fromJson(Map<String, dynamic> json) {
    final profile = json['profiles'] as Map<String, dynamic>?;
    final addr = json['addresses'] as Map<String, dynamic>?;
    String? addrStr;
    if (addr != null) {
      final pg = (addr['pg_name'] as String?) ?? '';
      final room = (addr['room_no'] as String?) ?? '';
      final combined = [pg, if (room.isNotEmpty) 'Room $room']
          .where((s) => s.isNotEmpty)
          .join(', ');
      if (combined.isNotEmpty) addrStr = combined;
    }

    return AdminOrderView(
      order: MealOrder.fromJson(json),
      userName: (profile?['name'] as String?) ?? 'Student',
      userPhone: (profile?['phone'] as String?) ?? '',
      addressSummary: addrStr,
    );
  }
}

class AdminPaymentView {
  const AdminPaymentView({
    required this.payment,
    required this.userName,
    required this.userPhone,
  });

  final PaymentRecord payment;
  final String userName;
  final String userPhone;

  factory AdminPaymentView.fromJson(Map<String, dynamic> json) {
    final profile = json['profiles'] as Map<String, dynamic>?;
    return AdminPaymentView(
      payment: PaymentRecord.fromJson(json),
      userName: (profile?['name'] as String?) ?? 'Student',
      userPhone: (profile?['phone'] as String?) ?? '',
    );
  }
}

class AdminDashboardSnapshot {
  const AdminDashboardSnapshot({
    this.users = const [],
    this.allowlist = const [],
    this.menuItems = const [],
    this.subscriptions = const [],
    this.orders = const [],
    this.payments = const [],
    this.settings = const AppSettings(),
    this.supportPhone = '+919000000000',
  });

  final List<AdminUserSummary> users;
  final List<AdminAllowlistEntry> allowlist;
  final List<MenuItem> menuItems;
  final List<AdminSubscriptionView> subscriptions;
  final List<AdminOrderView> orders;
  final List<AdminPaymentView> payments;
  final AppSettings settings;
  final String supportPhone;

  AdminDashboardSnapshot copyWith({
    List<AdminUserSummary>? users,
    List<AdminAllowlistEntry>? allowlist,
    List<MenuItem>? menuItems,
    List<AdminSubscriptionView>? subscriptions,
    List<AdminOrderView>? orders,
    List<AdminPaymentView>? payments,
    AppSettings? settings,
    String? supportPhone,
  }) {
    return AdminDashboardSnapshot(
      users: users ?? this.users,
      allowlist: allowlist ?? this.allowlist,
      menuItems: menuItems ?? this.menuItems,
      subscriptions: subscriptions ?? this.subscriptions,
      orders: orders ?? this.orders,
      payments: payments ?? this.payments,
      settings: settings ?? this.settings,
      supportPhone: supportPhone ?? this.supportPhone,
    );
  }
}
