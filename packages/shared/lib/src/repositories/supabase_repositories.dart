import 'package:supabase/supabase.dart';

import '../models/address.dart';
import '../models/admin_models.dart';
import '../models/menu_item.dart';
import '../models/subscription_models.dart';
import '../models/user_profile.dart';
import '../models/wallet_models.dart';
import '../repositories/admin_repository.dart';
import '../utils/auth_security.dart';
import 'auth_repository.dart';
import 'commerce_repositories.dart';
import 'menu_repository.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client, this._sessionStore);

  final SupabaseClient _client;
  final SupabaseSessionStore _sessionStore;

  Future<AuthSessionState> _parseAuthResponse(dynamic data) async {
    final map = Map<String, dynamic>.from(data as Map);
    final token = map['token'] as String?;
    if (token != null && token.isNotEmpty) {
      await _sessionStore.setToken(token);
    }

    final profileRaw = map['profile'] as Map<String, dynamic>?;
    final profile =
        profileRaw != null ? UserProfile.fromJson(profileRaw) : null;
    final addrRaw = (map['addresses'] as List<dynamic>?) ?? const [];
    final addresses = addrRaw
        .map((r) => DeliveryAddress.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList();

    return AuthSessionState(
      isAuthenticated: true,
      userId: (map['user_id'] as String?) ?? profile?.id,
      phone: profile?.phone,
      profile: profile,
      addresses: addresses,
    );
  }

  @override
  Future<AuthSessionState> restoreSession() async {
    final token = await _sessionStore.getToken();
    if (token == null || token.isEmpty) {
      return const AuthSessionState(isAuthenticated: false);
    }
    try {
      final res = await _client.rpc(
        'mobile_restore_session',
        params: {'p_token': token},
      );
      return await _parseAuthResponse(res);
    } catch (_) {
      await _sessionStore.clear();
      return const AuthSessionState(isAuthenticated: false);
    }
  }

  @override
  Future<AuthSessionState> signInWithPhonePassword({
    required String phoneE164,
    required String password,
  }) async {
    final digest = AuthSecurity.hashLoginCredentials(
      phoneE164: phoneE164,
      password: password,
    );
    final res = await _client.rpc(
      'mobile_sign_in',
      params: {'p_phone': phoneE164, 'p_password': digest},
    );
    return _parseAuthResponse(res);
  }

  @override
  Future<AuthSessionState> signUpWithPhonePassword({
    required String phoneE164,
    required String password,
  }) async {
    final digest = AuthSecurity.hashLoginCredentials(
      phoneE164: phoneE164,
      password: password,
    );
    final res = await _client.rpc(
      'mobile_sign_up',
      params: {'p_phone': phoneE164, 'p_password': digest},
    );
    return _parseAuthResponse(res);
  }

  @override
  Future<AuthSessionState> completeRegistration({
    required String name,
    required String email,
    required String phoneE164,
    required DeliveryAddress address,
  }) async {
    final token = await _sessionStore.getToken();
    if (token == null || token.isEmpty) {
      throw const AuthException('Session expired. Please sign in again.');
    }

    final res = await _client.rpc(
      'mobile_complete_registration',
      params: {
        'p_token': token,
        'p_name': name.trim(),
        'p_label': address.label.displayName,
        'p_pg_name': address.pgName.trim(),
        'p_room_no': address.roomNo.trim(),
        'p_street': address.street.trim(),
        'p_area': address.area.trim(),
        'p_landmark': address.landmark?.trim(),
        'p_pincode': address.pincode.trim(),
        'p_lat': address.lat,
        'p_lng': address.lng,
      },
    );
    return _parseAuthResponse(res);
  }

  @override
  Future<void> saveAddress(DeliveryAddress address) async {
    final token = await _sessionStore.getToken();
    if (token == null || token.isEmpty) {
      throw const AuthException('Not authenticated');
    }
    await _client.rpc(
      'mobile_save_address',
      params: {
        'p_token': token,
        'p_id': address.id.isEmpty ? null : address.id,
        'p_label': address.label.displayName,
        'p_pg_name': address.pgName.trim(),
        'p_room_no': address.roomNo.trim(),
        'p_street': address.street.trim(),
        'p_area': address.area.trim(),
        'p_landmark': address.landmark?.trim(),
        'p_pincode': address.pincode.trim(),
        'p_lat': address.lat,
        'p_lng': address.lng,
        'p_is_default': address.isDefault,
      },
    );
  }

  @override
  Future<void> setDefaultAddress(String addressId) async {
    final token = await _sessionStore.getToken();
    if (token == null || token.isEmpty) return;
    await _client.rpc(
      'mobile_set_default_address',
      params: {'p_token': token, 'p_address_id': addressId},
    );
  }

  @override
  Future<void> signOut() async {
    final token = await _sessionStore.getToken();
    if (token != null && token.isNotEmpty) {
      try {
        await _client.rpc('mobile_sign_out', params: {'p_token': token});
      } catch (_) {
        // Always clear local token on sign out.
      }
    }
    await _sessionStore.clear();
  }

  @override
  Future<void> requestPasswordResetCode({
    required String phoneE164,
    required String email,
  }) async {
    final res = await _client.functions.invoke(
      'send-reset-code',
      body: {
        'phone': phoneE164,
        'email': email.trim().toLowerCase(),
      },
    );
    if (res.status >= 400) {
      final data = res.data;
      final msg = data is Map && data['error'] != null
          ? data['error'].toString()
          : 'Could not send verification code';
      throw Exception(msg);
    }
  }

  @override
  Future<void> verifyCodeAndChangePassword({
    required String phoneE164,
    required String code,
    required String newPassword,
  }) async {
    final codeHash = AuthSecurity.sha256Hex(code.trim());
    final digest = AuthSecurity.hashLoginCredentials(
      phoneE164: phoneE164,
      password: newPassword,
    );
    await _client.rpc(
      'mobile_verify_reset_code_and_change_password',
      params: {
        'p_phone': phoneE164,
        'p_code_hash': codeHash,
        'p_new_password': digest,
      },
    );
  }
}

class SupabaseMenuRepository implements MenuRepository {
  SupabaseMenuRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<MenuItem>> fetchMenuItems() async {
    final rows = await _client
        .from('menu_items')
        .select()
        .order('sort_order', ascending: true);

    return (rows as List<dynamic>)
        .map((row) => MenuItem.fromJson(row as Map<String, dynamic>))
        .toList();
  }
}

class SupabaseWalletRepository implements WalletRepository {
  SupabaseWalletRepository(this._client, this._sessionStore);

  final SupabaseClient _client;
  final SupabaseSessionStore _sessionStore;

  Future<String> _requireToken() async {
    final token = await _sessionStore.getToken();
    if (token == null || token.isEmpty) {
      throw Exception('Session expired. Please sign in again.');
    }
    return token;
  }

  @override
  Future<WalletSummary> fetchWalletSummary({required String userId}) async {
    final token = await _requireToken();
    final res = await _client.rpc(
      'app_fetch_wallet_summary',
      params: {'p_token': token},
    );
    final map = Map<String, dynamic>.from(res as Map);
    final limitsRaw = map['limits'];
    return WalletSummary(
      balance: (map['balance'] as num?)?.toInt() ?? 0,
      reservedAmount: (map['reserved'] as num?)?.toInt() ?? 0,
      limits: limitsRaw is Map<String, dynamic>
          ? TopUpLimits.fromJson(limitsRaw)
          : const TopUpLimits(),
    );
  }

  @override
  Future<List<WalletTransaction>> fetchTransactions({
    required String userId,
  }) async {
    final token = await _requireToken();
    final rows = await _client.rpc(
      'app_fetch_transactions',
      params: {'p_token': token},
    );
    return (rows as List<dynamic>)
        .map((r) => WalletTransaction.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList();
  }

  @override
  Future<List<PaymentRecord>> fetchPayments({required String userId}) async {
    final token = await _requireToken();
    final rows = await _client.rpc(
      'app_fetch_payments',
      params: {'p_token': token},
    );
    return (rows as List<dynamic>)
        .map((r) => PaymentRecord.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList();
  }

  @override
  Future<PaymentRecord> createRechargeOrder({
    required String userId,
    required int amount,
    required PaymentMethod method,
  }) async {
    final token = await _requireToken();
    final row = await _client.rpc(
      'app_create_recharge_request',
      params: {
        'p_token': token,
        'p_amount': amount,
        'p_method': method.name,
      },
    );
    return PaymentRecord.fromJson(Map<String, dynamic>.from(row as Map));
  }

  @override
  Future<WalletSummary> verifyRechargePayment({
    required String userId,
    required String paymentId,
    required bool gatewaySuccess,
    String? razorpayPaymentId,
    String? failureReason,
  }) async {
    // Wallet credits strictly via verified Razorpay webhook or Admin approval.
    return fetchWalletSummary(userId: userId);
  }

  @override
  Future<List<AppNotificationItem>> fetchNotifications({
    required String userId,
  }) async {
    final token = await _requireToken();
    final rows = await _client.rpc(
      'app_fetch_notifications',
      params: {'p_token': token},
    );
    return (rows as List<dynamic>)
        .map(
          (r) => AppNotificationItem.fromJson(Map<String, dynamic>.from(r as Map)),
        )
        .toList();
  }

  @override
  Future<void> markAllNotificationsRead({required String userId}) async {
    final token = await _requireToken();
    await _client.rpc(
      'app_mark_notifications_read',
      params: {'p_token': token},
    );
  }
}

class SupabaseSubscriptionRepository implements SubscriptionRepository {
  SupabaseSubscriptionRepository(this._client, this._sessionStore);

  final SupabaseClient _client;
  final SupabaseSessionStore _sessionStore;

  Future<String> _requireToken() async {
    final token = await _sessionStore.getToken();
    if (token == null || token.isEmpty) {
      throw Exception('Session expired. Please sign in again.');
    }
    return token;
  }

  String _dateStr(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Future<List<MealSubscription>> fetchSubscriptions({
    required String userId,
  }) async {
    final token = await _requireToken();
    final rows = await _client.rpc(
      'app_fetch_subscriptions',
      params: {'p_token': token},
    );
    return (rows as List<dynamic>)
        .map((r) => MealSubscription.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList();
  }

  @override
  Future<MealSubscription> activateSubscription({
    required String userId,
    required MenuItem item,
    required DateTime startDate,
    DateTime? endDate,
  }) async {
    final token = await _requireToken();
    final row = await _client.rpc(
      'app_activate_subscription',
      params: {
        'p_token': token,
        'p_menu_item_id': item.id,
        'p_start_date': _dateStr(startDate),
        'p_end_date': endDate != null ? _dateStr(endDate) : null,
      },
    );
    return MealSubscription.fromJson(Map<String, dynamic>.from(row as Map));
  }

  @override
  Future<MealSubscription> pauseSubscription({
    required String userId,
    required String subscriptionId,
  }) =>
      _setStatus(subscriptionId: subscriptionId, status: 'paused');

  @override
  Future<MealSubscription> resumeSubscription({
    required String userId,
    required String subscriptionId,
  }) =>
      _setStatus(subscriptionId: subscriptionId, status: 'active');

  @override
  Future<MealSubscription> cancelSubscription({
    required String userId,
    required String subscriptionId,
  }) =>
      _setStatus(subscriptionId: subscriptionId, status: 'cancelled');

  Future<MealSubscription> _setStatus({
    required String subscriptionId,
    required String status,
  }) async {
    final token = await _requireToken();
    final row = await _client.rpc(
      'app_set_subscription_status',
      params: {
        'p_token': token,
        'p_subscription_id': subscriptionId,
        'p_status': status,
      },
    );
    return MealSubscription.fromJson(Map<String, dynamic>.from(row as Map));
  }
}

class SupabaseOrderRepository implements OrderRepository {
  SupabaseOrderRepository(this._client, this._sessionStore);

  final SupabaseClient _client;
  final SupabaseSessionStore _sessionStore;

  Future<String> _requireToken() async {
    final token = await _sessionStore.getToken();
    if (token == null || token.isEmpty) {
      throw Exception('Session expired. Please sign in again.');
    }
    return token;
  }

  @override
  Future<AppSettings> fetchSettings() async {
    final rows = await _client.from('settings').select();
    var cutoff = 2;
    var limits = const TopUpLimits();
    var breakfast = '08:00';
    var lunch = '13:00';
    var dinner = '20:00';
    var supportPhone = '+919000000000';

    for (final row in rows as List<dynamic>) {
      final key = row['key'] as String?;
      final val = row['value'];
      if (key == 'cutoff_hours' && val is num) {
        cutoff = val.toInt();
      } else if (key == 'topup_limits' && val is Map<String, dynamic>) {
        limits = TopUpLimits.fromJson(val);
      } else if (key == 'slot_timings' && val is Map<String, dynamic>) {
        breakfast = (val['breakfast'] as String?) ?? breakfast;
        lunch = (val['lunch'] as String?) ?? lunch;
        dinner = (val['dinner'] as String?) ?? dinner;
      } else if (key == 'support_phone' && val != null) {
        final raw = val.toString().trim();
        if (raw.isNotEmpty) {
          supportPhone = raw;
        }
      }
    }

    return AppSettings(
      cutoffHours: cutoff,
      topUpLimits: limits,
      breakfastStart: breakfast,
      lunchStart: lunch,
      dinnerStart: dinner,
      supportPhone: supportPhone,
    );
  }

  @override
  Future<List<MealOrder>> fetchOrders({required String userId}) async {
    final token = await _requireToken();
    final rows = await _client.rpc(
      'app_fetch_orders',
      params: {'p_token': token},
    );
    return (rows as List<dynamic>)
        .map((r) => MealOrder.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList();
  }

  @override
  Future<int> runDailyOrderGeneration({
    required String userId,
    required DateTime targetDate,
  }) async {
    return 0;
  }

  @override
  Future<MealOrder> cancelOrder({
    required String userId,
    required String orderId,
    required String reason,
    DateTime? nowOverride,
  }) async {
    final token = await _requireToken();
    final row = await _client.rpc(
      'app_cancel_order',
      params: {
        'p_token': token,
        'p_order_id': orderId,
        'p_reason': reason,
      },
    );
    return MealOrder.fromJson(Map<String, dynamic>.from(row as Map));
  }

  @override
  Future<List<MealOrder>> cancelTomorrowMeals({
    required String userId,
    required List<MealType> mealTypes,
    required DateTime targetDate,
    required String reason,
    DateTime? nowOverride,
  }) async {
    final token = await _requireToken();
    final dateOnly = DateTime(targetDate.year, targetDate.month, targetDate.day)
        .toIso8601String()
        .split('T')
        .first;
    final rows = await _client.rpc(
      'app_cancel_tomorrow_meals',
      params: {
        'p_token': token,
        'p_meal_types': mealTypes.map((e) => e.name).toList(),
        'p_target_date': dateOnly,
        'p_reason': reason,
      },
    ) as List<dynamic>;
    return rows
        .map((e) => MealOrder.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<SupportTicket> createSupportTicket({
    required String userId,
    required String category,
    required String message,
  }) async {
    final token = await _requireToken();
    final row = await _client.rpc(
      'app_create_support_ticket',
      params: {
        'p_token': token,
        'p_category': category,
        'p_message': message,
      },
    );
    final ticket = SupportTicket.fromJson(Map<String, dynamic>.from(row as Map));
    try {
      await _client.functions.invoke(
        'send-support-ticket-email',
        body: {'ticket_id': ticket.id},
      );
    } catch (_) {
      // Ticket is already saved and Admin/Staff are notified in-app;
      // do not fail ticket submission if email delivery is unavailable.
    }
    return ticket;
  }

  @override
  Future<List<SupportTicket>> fetchMySupportTickets({
    required String userId,
  }) async {
    final token = await _requireToken();
    final rows = await _client.rpc(
      'app_fetch_my_support_tickets',
      params: {'p_token': token},
    );
    return (rows as List<dynamic>? ?? const [])
        .map((r) => SupportTicket.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList();
  }
}

class SupabaseAdminRepository implements AdminRepository {
  SupabaseAdminRepository(this._client, this._sessionStore);

  final SupabaseClient _client;
  final SupabaseSessionStore _sessionStore;

  Future<String> _requireToken() async {
    final token = await _sessionStore.getToken();
    if (token == null || token.isEmpty) {
      throw Exception('Session expired. Please sign in again.');
    }
    return token;
  }

  String _dateStr(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Future<List<AdminOrderView>> fetchDeliveryOrders() async {
    final token = await _requireToken();
    final res = await _client.rpc(
      'app_delivery_orders',
      params: {'p_token': token},
    );
    return (res as List<dynamic>? ?? const [])
        .map((e) => AdminOrderView.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  @override
  Future<AdminDashboardSnapshot> fetchDashboard() async {
    final token = await _requireToken();
    final res = await _client.rpc(
      'app_admin_fetch_dashboard',
      params: {'p_token': token},
    );
    final map = Map<String, dynamic>.from(res as Map);

    final users = ((map['users'] as List<dynamic>?) ?? const [])
        .map((r) => AdminUserSummary.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList();
    final allowlist = ((map['allowlist'] as List<dynamic>?) ?? const [])
        .map(
          (r) => AdminAllowlistEntry.fromJson(Map<String, dynamic>.from(r as Map)),
        )
        .toList();
    final menuItems = ((map['menu_items'] as List<dynamic>?) ?? const [])
        .map((r) => MenuItem.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList();
    final subscriptions = ((map['subscriptions'] as List<dynamic>?) ?? const [])
        .map(
          (r) =>
              AdminSubscriptionView.fromJson(Map<String, dynamic>.from(r as Map)),
        )
        .toList();
    final orders = ((map['orders'] as List<dynamic>?) ?? const [])
        .map((r) => AdminOrderView.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList();
    final payments = ((map['payments'] as List<dynamic>?) ?? const [])
        .map((r) => AdminPaymentView.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList();

    var cutoff = 2;
    var limits = const TopUpLimits();
    var breakfast = '08:00';
    var lunch = '13:00';
    var dinner = '20:00';
    var supportPhone = '+919000000000';

    for (final row in (map['settings'] as List<dynamic>?) ?? const []) {
      final r = Map<String, dynamic>.from(row as Map);
      final key = r['key'] as String?;
      final val = r['value'];
      if (key == 'cutoff_hours' && val is num) {
        cutoff = val.toInt();
      } else if (key == 'topup_limits' && val is Map<String, dynamic>) {
        limits = TopUpLimits.fromJson(val);
      } else if (key == 'slot_timings' && val is Map<String, dynamic>) {
        breakfast = (val['breakfast'] as String?) ?? breakfast;
        lunch = (val['lunch'] as String?) ?? lunch;
        dinner = (val['dinner'] as String?) ?? dinner;
      } else if (key == 'support_phone' && val != null) {
        final raw = val.toString().trim();
        if (raw.isNotEmpty) {
          supportPhone = raw;
        }
      }
    }

    return AdminDashboardSnapshot(
      users: users,
      allowlist: allowlist,
      menuItems: menuItems,
      subscriptions: subscriptions,
      orders: orders,
      payments: payments,
      settings: AppSettings(
        cutoffHours: cutoff,
        topUpLimits: limits,
        breakfastStart: breakfast,
        lunchStart: lunch,
        dinnerStart: dinner,
        supportPhone: supportPhone,
      ),
      supportPhone: supportPhone,
    );
  }

  @override
  Future<MenuItem> saveMenuItem({
    String? id,
    required String name,
    required MealType mealType,
    required bool isVeg,
    required String servingQty,
    required int calories,
    required int proteinG,
    required int carbsG,
    required int fatG,
    required int price,
    String? imageUrl,
    required bool isAvailable,
    required int sortOrder,
  }) async {
    final token = await _requireToken();
    final row = await _client.rpc(
      'app_admin_save_menu_item',
      params: {
        'p_token': token,
        'p_id': (id == null || id.isEmpty) ? null : id,
        'p_name': name.trim(),
        'p_meal_type': mealType.name,
        'p_is_veg': isVeg,
        'p_serving_qty': servingQty.trim(),
        'p_calories': calories,
        'p_protein_g': proteinG,
        'p_carbs_g': carbsG,
        'p_fat_g': fatG,
        'p_price': price,
        'p_image_url':
            (imageUrl?.trim().isEmpty ?? true) ? null : imageUrl!.trim(),
        'p_is_available': isAvailable,
        'p_sort_order': sortOrder,
      },
    );
    return MenuItem.fromJson(Map<String, dynamic>.from(row as Map));
  }

  @override
  Future<void> toggleMenuAvailability({
    required String itemId,
    required bool isAvailable,
  }) async {
    final token = await _requireToken();
    await _client.rpc(
      'app_admin_toggle_menu_availability',
      params: {
        'p_token': token,
        'p_item_id': itemId,
        'p_is_available': isAvailable,
      },
    );
  }

  @override
  Future<void> deleteMenuItem(String itemId) async {
    final token = await _requireToken();
    await _client.rpc(
      'app_admin_delete_menu_item',
      params: {'p_token': token, 'p_item_id': itemId},
    );
  }

  @override
  Future<int> generateDailyOrders({required DateTime targetDate}) async {
    final token = await _requireToken();
    final res = await _client.rpc(
      'app_admin_generate_daily_orders',
      params: {'p_token': token, 'p_target_date': _dateStr(targetDate)},
    );
    return (res as num?)?.toInt() ?? 0;
  }

  @override
  Future<void> updateOrderStatus({
    required String orderId,
    required MealOrderStatus status,
  }) async {
    final token = await _requireToken();
    await _client.rpc(
      'app_admin_update_order_status',
      params: {
        'p_token': token,
        'p_order_id': orderId,
        'p_status': status.name,
      },
    );
  }

  @override
  Future<void> setSubscriptionStatus({
    required String subscriptionId,
    required SubscriptionStatus status,
  }) async {
    final token = await _requireToken();
    await _client.rpc(
      'app_admin_set_subscription_status',
      params: {
        'p_token': token,
        'p_subscription_id': subscriptionId,
        'p_status': status.name,
      },
    );
  }

  @override
  Future<int> adjustUserWallet({
    required String userId,
    required int amount,
    required String note,
  }) async {
    final token = await _requireToken();
    final res = await _client.rpc(
      'app_admin_adjust_wallet',
      params: {
        'p_token': token,
        'p_target_user_id': userId,
        'p_amount': amount,
        'p_note': note,
      },
    );
    return (res as num).toInt();
  }

  @override
  Future<void> approvePayment(String paymentId) async {
    final token = await _requireToken();
    await _client.rpc(
      'app_admin_approve_payment',
      params: {'p_token': token, 'p_payment_id': paymentId},
    );
  }

  @override
  Future<void> setUserRole({
    required String userId,
    required UserRole role,
  }) async {
    final token = await _requireToken();
    await _client.rpc(
      'app_admin_set_user_role',
      params: {
        'p_token': token,
        'p_target_user_id': userId,
        'p_role': role.name,
      },
    );
  }

  @override
  Future<void> toggleUserActive({
    required String userId,
    required bool isActive,
  }) async {
    final token = await _requireToken();
    await _client.rpc(
      'app_admin_toggle_user_active',
      params: {
        'p_token': token,
        'p_target_user_id': userId,
        'p_is_active': isActive,
      },
    );
  }

  @override
  Future<void> addAdminPhone({
    required String phone,
    String note = '',
  }) async {
    final token = await _requireToken();
    await _client.rpc(
      'app_admin_add_admin_phone',
      params: {'p_token': token, 'p_phone': phone, 'p_note': note},
    );
  }

  @override
  Future<void> removeAdminPhone(String phone) async {
    final token = await _requireToken();
    await _client.rpc(
      'app_admin_remove_admin_phone',
      params: {'p_token': token, 'p_phone': phone},
    );
  }

  @override
  Future<void> updateSettings({
    required int cutoffHours,
    required int minTopUp,
    required int maxTopUp,
    required String supportPhone,
  }) async {
    final token = await _requireToken();
    await _client.rpc(
      'app_admin_update_settings',
      params: {
        'p_token': token,
        'p_cutoff_hours': cutoffHours,
        'p_min_topup': minTopUp,
        'p_max_topup': maxTopUp,
        'p_support_phone': supportPhone,
      },
    );
  }

  @override
  Future<List<SupportTicket>> fetchSupportTickets() async {
    final token = await _requireToken();
    final rows = await _client.rpc(
      'app_staff_fetch_support_tickets',
      params: {'p_token': token},
    );
    return (rows as List<dynamic>? ?? const [])
        .map((r) => SupportTicket.fromJson(Map<String, dynamic>.from(r as Map)))
        .toList();
  }

  @override
  Future<SupportTicket> updateSupportTicket({
    required String ticketId,
    required SupportTicketStatus status,
    String staffReply = '',
  }) async {
    final token = await _requireToken();
    final row = await _client.rpc(
      'app_staff_update_support_ticket',
      params: {
        'p_token': token,
        'p_ticket_id': ticketId,
        'p_status': status.dbValue,
        'p_staff_reply': staffReply,
      },
    );
    return SupportTicket.fromJson(Map<String, dynamic>.from(row as Map));
  }
}
