import 'package:supabase/supabase.dart';

import '../models/address.dart';
import '../models/admin_models.dart';
import '../models/menu_item.dart';
import '../models/subscription_models.dart';
import '../models/user_profile.dart';
import '../models/wallet_models.dart';
import 'admin_repository.dart';
import 'auth_repository.dart';
import 'commerce_repositories.dart';
import 'menu_repository.dart';

class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<AuthSessionState> restoreSession() async {
    final user = _client.auth.currentUser;
    if (user == null) {
      return const AuthSessionState(isAuthenticated: false);
    }
    return _loadUserState(user.id, user.phone ?? '');
  }

  @override
  Future<void> sendOtp({required String phoneE164}) async {
    await _client.auth.signInWithOtp(phone: phoneE164);
  }

  @override
  Future<AuthSessionState> verifyOtp({
    required String phoneE164,
    required String otp,
  }) async {
    final response = await _client.auth.verifyOTP(
      phone: phoneE164,
      token: otp,
      type: OtpType.sms,
    );
    final user = response.user ?? _client.auth.currentUser;
    if (user == null) {
      throw const AuthException('Verification failed. Please try again.');
    }
    return _loadUserState(user.id, user.phone ?? phoneE164);
  }

  @override
  Future<AuthSessionState> completeRegistration({
    required String name,
    required String email,
    required String phoneE164,
    required DeliveryAddress address,
  }) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AuthException('Session expired. Please login again.');
    }

    final profilePayload = UserProfile(
      id: user.id,
      name: name.trim(),
      phone: phoneE164,
      email: email.trim(),
    ).toJson();

    await _client.from('profiles').upsert(profilePayload);

    final addressPayload = address
        .copyWith(userId: user.id, isDefault: true)
        .toJson(includeId: false);

    await _client.from('addresses').insert(addressPayload);

    return _loadUserState(user.id, phoneE164);
  }

  @override
  Future<void> saveAddress(DeliveryAddress address) async {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw const AuthException('Not authenticated');
    }
    if (address.isDefault) {
      await _client
          .from('addresses')
          .update({'is_default': false})
          .eq('user_id', user.id);
    }
    if (address.id.isEmpty) {
      await _client
          .from('addresses')
          .insert(address.copyWith(userId: user.id).toJson(includeId: false));
    } else {
      await _client
          .from('addresses')
          .update(address.copyWith(userId: user.id).toJson(includeId: false))
          .eq('id', address.id)
          .eq('user_id', user.id);
    }
  }

  @override
  Future<void> setDefaultAddress(String addressId) async {
    final user = _client.auth.currentUser;
    if (user == null) return;
    await _client
        .from('addresses')
        .update({'is_default': false})
        .eq('user_id', user.id);
    await _client
        .from('addresses')
        .update({'is_default': true})
        .eq('id', addressId)
        .eq('user_id', user.id);
  }

  @override
  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  Future<AuthSessionState> _loadUserState(String userId, String phone) async {
    Map<String, dynamic>? profileRow;
    try {
      final ensured = await _client.rpc('ensure_current_user_profile');
      if (ensured is Map<String, dynamic> && ensured['id'] != null) {
        profileRow = ensured;
      }
    } catch (_) {
      // Fallback to direct select if migration 003 RPC is not applied yet.
    }

    profileRow ??= await _client
        .from('profiles')
        .select()
        .eq('id', userId)
        .maybeSingle();

    final addressRows = await _client
        .from('addresses')
        .select()
        .eq('user_id', userId)
        .order('is_default', ascending: false);

    final profile =
        profileRow != null ? UserProfile.fromJson(profileRow) : null;
    final addresses = (addressRows as List<dynamic>)
        .map((row) => DeliveryAddress.fromJson(row as Map<String, dynamic>))
        .toList();

    return AuthSessionState(
      isAuthenticated: true,
      userId: userId,
      phone: profile?.phone.isNotEmpty == true ? profile!.phone : phone,
      profile: profile,
      addresses: addresses,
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
  SupabaseWalletRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<WalletSummary> fetchWalletSummary({required String userId}) async {
    final balanceRow = await _client
        .from('wallet_balances')
        .select('balance')
        .eq('user_id', userId)
        .maybeSingle();

    final scheduledRows = await _client
        .from('orders')
        .select('total')
        .eq('user_id', userId)
        .eq('status', 'scheduled');

    final limitRow = await _client
        .from('settings')
        .select('value')
        .eq('key', 'topup_limits')
        .maybeSingle();

    final balance = (balanceRow?['balance'] as num?)?.toInt() ?? 0;
    final reserved = (scheduledRows as List<dynamic>).fold<int>(
      0,
      (sum, row) => sum + ((row['total'] as num?)?.toInt() ?? 0),
    );
    final limits = limitRow != null && limitRow['value'] is Map<String, dynamic>
        ? TopUpLimits.fromJson(limitRow['value'] as Map<String, dynamic>)
        : const TopUpLimits();

    return WalletSummary(
      balance: balance,
      reservedAmount: reserved,
      limits: limits,
    );
  }

  @override
  Future<List<WalletTransaction>> fetchTransactions({
    required String userId,
  }) async {
    final rows = await _client
        .from('wallet_transactions')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false);

    return (rows as List<dynamic>)
        .map((r) => WalletTransaction.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<List<PaymentRecord>> fetchPayments({required String userId}) async {
    final rows = await _client
        .from('payments')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false);

    return (rows as List<dynamic>)
        .map((r) => PaymentRecord.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<PaymentRecord> createRechargeOrder({
    required String userId,
    required int amount,
    required PaymentMethod method,
  }) async {
    final res = await _client.functions.invoke(
      'create-razorpay-order',
      body: {
        'amount': amount,
        'payment_method': method.name,
      },
    );
    final data = res.data as Map<String, dynamic>;
    if (data['error'] != null) {
      throw Exception(data['error']);
    }
    return PaymentRecord.fromJson(data['payment'] as Map<String, dynamic>);
  }

  @override
  Future<WalletSummary> verifyRechargePayment({
    required String userId,
    required String paymentId,
    required bool gatewaySuccess,
    String? razorpayPaymentId,
    String? failureReason,
  }) async {
    // In production, Razorpay webhook updates payments & credits wallet_transactions;
    // client simply re-fetches verified balance from Postgres.
    return fetchWalletSummary(userId: userId);
  }

  @override
  Future<List<AppNotificationItem>> fetchNotifications({
    required String userId,
  }) async {
    final rows = await _client
        .from('notifications')
        .select()
        .eq('user_id', userId)
        .order('created_at', ascending: false)
        .limit(50);

    return (rows as List<dynamic>)
        .map((r) => AppNotificationItem.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<void> markAllNotificationsRead({required String userId}) async {
    await _client
        .from('notifications')
        .update({'is_read': true})
        .eq('user_id', userId)
        .eq('is_read', false);
  }
}

class SupabaseSubscriptionRepository implements SubscriptionRepository {
  SupabaseSubscriptionRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<List<MealSubscription>> fetchSubscriptions({
    required String userId,
  }) async {
    final rows = await _client
        .from('meal_subscriptions')
        .select('*, menu_items(name)')
        .eq('user_id', userId);

    return (rows as List<dynamic>)
        .map((r) => MealSubscription.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<MealSubscription> activateSubscription({
    required String userId,
    required MenuItem item,
    required DateTime startDate,
    DateTime? endDate,
  }) async {
    String dateStr(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    final row = await _client
        .from('meal_subscriptions')
        .upsert(
          {
            'user_id': userId,
            'meal_type': item.mealType.name,
            'menu_item_id': item.id,
            'daily_price': item.price,
            'status': 'active',
            'start_date': dateStr(startDate),
            'end_date': endDate != null ? dateStr(endDate) : null,
            'updated_at': DateTime.now().toIso8601String(),
          },
          onConflict: 'user_id,meal_type',
        )
        .select('*, menu_items(name)')
        .single();

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final startDay = DateTime(startDate.year, startDate.month, startDate.day);
    if (!startDay.isAfter(today)) {
      await _client.rpc(
        'generate_my_daily_order',
        params: {'p_target_date': dateStr(startDay)},
      );
    }

    return MealSubscription.fromJson(row);
  }

  @override
  Future<MealSubscription> pauseSubscription({
    required String userId,
    required String subscriptionId,
  }) =>
      _setStatus(userId: userId, subscriptionId: subscriptionId, status: 'paused');

  @override
  Future<MealSubscription> resumeSubscription({
    required String userId,
    required String subscriptionId,
  }) =>
      _setStatus(userId: userId, subscriptionId: subscriptionId, status: 'active');

  @override
  Future<MealSubscription> cancelSubscription({
    required String userId,
    required String subscriptionId,
  }) =>
      _setStatus(
        userId: userId,
        subscriptionId: subscriptionId,
        status: 'cancelled',
      );

  Future<MealSubscription> _setStatus({
    required String userId,
    required String subscriptionId,
    required String status,
  }) async {
    final row = await _client
        .from('meal_subscriptions')
        .update({
          'status': status,
          'updated_at': DateTime.now().toIso8601String(),
        })
        .eq('id', subscriptionId)
        .eq('user_id', userId)
        .select('*, menu_items(name)')
        .single();

    return MealSubscription.fromJson(row);
  }
}

class SupabaseOrderRepository implements OrderRepository {
  SupabaseOrderRepository(this._client);

  final SupabaseClient _client;

  @override
  Future<AppSettings> fetchSettings() async {
    final rows = await _client.from('settings').select();
    var cutoff = 2;
    var limits = const TopUpLimits();
    var breakfast = '08:00';
    var lunch = '13:00';
    var dinner = '20:00';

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
      }
    }

    return AppSettings(
      cutoffHours: cutoff,
      topUpLimits: limits,
      breakfastStart: breakfast,
      lunchStart: lunch,
      dinnerStart: dinner,
    );
  }

  @override
  Future<List<MealOrder>> fetchOrders({required String userId}) async {
    final rows = await _client
        .from('orders')
        .select('*, menu_items(name, is_veg)')
        .eq('user_id', userId)
        .order('order_date', ascending: false);

    return (rows as List<dynamic>)
        .map((r) => MealOrder.fromJson(r as Map<String, dynamic>))
        .toList();
  }

  @override
  Future<int> runDailyOrderGeneration({
    required String userId,
    required DateTime targetDate,
  }) async {
    final dateStr =
        '${targetDate.year.toString().padLeft(4, '0')}-${targetDate.month.toString().padLeft(2, '0')}-${targetDate.day.toString().padLeft(2, '0')}';
    final count = await _client.rpc(
      'generate_my_daily_order',
      params: {'p_target_date': dateStr},
    );
    return (count as num?)?.toInt() ?? 0;
  }

  @override
  Future<MealOrder> cancelOrder({
    required String userId,
    required String orderId,
    required String reason,
    DateTime? nowOverride,
  }) async {
    await _client.rpc(
      'cancel_meal_order',
      params: {'p_order_id': orderId, 'p_reason': reason},
    );

    final row = await _client
        .from('orders')
        .select('*, menu_items(name, is_veg)')
        .eq('id', orderId)
        .eq('user_id', userId)
        .single();

    return MealOrder.fromJson(row);
  }
}

class SupabaseAdminRepository implements AdminRepository {
  SupabaseAdminRepository(this._client);

  final SupabaseClient _client;

  String _dateStr(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  @override
  Future<AdminDashboardSnapshot> fetchDashboard() async {
    final results = await Future.wait<dynamic>([
      _client.rpc('admin_list_users_with_balances'),
      _client.from('admin_allowlist').select().order('created_at', ascending: true),
      _client.from('menu_items').select().order('sort_order', ascending: true),
      _client
          .from('meal_subscriptions')
          .select('*, menu_items(name), profiles(name, phone)')
          .order('updated_at', ascending: false),
      _client
          .from('orders')
          .select('*, menu_items(name, is_veg), profiles(name, phone), addresses(pg_name, room_no)')
          .order('order_date', ascending: false)
          .order('created_at', ascending: false)
          .limit(150),
      _client
          .from('payments')
          .select('*, profiles(name, phone)')
          .order('created_at', ascending: false)
          .limit(100),
      _client.from('settings').select(),
    ]);

    final users = (results[0] as List<dynamic>)
        .map((r) => AdminUserSummary.fromJson(r as Map<String, dynamic>))
        .toList();
    final allowlist = (results[1] as List<dynamic>)
        .map((r) => AdminAllowlistEntry.fromJson(r as Map<String, dynamic>))
        .toList();
    final menuItems = (results[2] as List<dynamic>)
        .map((r) => MenuItem.fromJson(r as Map<String, dynamic>))
        .toList();
    final subscriptions = (results[3] as List<dynamic>)
        .map((r) => AdminSubscriptionView.fromJson(r as Map<String, dynamic>))
        .toList();
    final orders = (results[4] as List<dynamic>)
        .map((r) => AdminOrderView.fromJson(r as Map<String, dynamic>))
        .toList();
    final payments = (results[5] as List<dynamic>)
        .map((r) => AdminPaymentView.fromJson(r as Map<String, dynamic>))
        .toList();

    var cutoff = 2;
    var limits = const TopUpLimits();
    var breakfast = '08:00';
    var lunch = '13:00';
    var dinner = '20:00';
    var supportPhone = '+919000000000';

    for (final row in results[6] as List<dynamic>) {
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
      } else if (key == 'support_phone' && val is String) {
        supportPhone = val;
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
    final payload = <String, dynamic>{
      'name': name.trim(),
      'meal_type': mealType.name,
      'is_veg': isVeg,
      'serving_qty': servingQty.trim(),
      'calories': calories,
      'protein_g': proteinG,
      'carbs_g': carbsG,
      'fat_g': fatG,
      'price': price,
      'image_url': (imageUrl?.trim().isEmpty ?? true) ? null : imageUrl!.trim(),
      'is_available': isAvailable,
      'sort_order': sortOrder,
    };

    final Map<String, dynamic> row;
    if (id == null || id.isEmpty) {
      row = await _client.from('menu_items').insert(payload).select().single();
    } else {
      row = await _client
          .from('menu_items')
          .update(payload)
          .eq('id', id)
          .select()
          .single();
    }
    return MenuItem.fromJson(row);
  }

  @override
  Future<void> toggleMenuAvailability({
    required String itemId,
    required bool isAvailable,
  }) async {
    await _client
        .from('menu_items')
        .update({'is_available': isAvailable})
        .eq('id', itemId);
  }

  @override
  Future<void> deleteMenuItem(String itemId) async {
    await _client.from('menu_items').delete().eq('id', itemId);
  }

  @override
  Future<int> generateDailyOrders({required DateTime targetDate}) async {
    final res = await _client.rpc(
      'admin_generate_daily_orders',
      params: {'p_target_date': _dateStr(targetDate)},
    );
    return (res as num?)?.toInt() ?? 0;
  }

  @override
  Future<void> updateOrderStatus({
    required String orderId,
    required MealOrderStatus status,
  }) async {
    await _client.rpc(
      'admin_update_order_status',
      params: {'p_order_id': orderId, 'p_status': status.name},
    );
  }

  @override
  Future<void> setSubscriptionStatus({
    required String subscriptionId,
    required SubscriptionStatus status,
  }) async {
    await _client.rpc(
      'admin_set_subscription_status',
      params: {'p_subscription_id': subscriptionId, 'p_status': status.name},
    );
  }

  @override
  Future<int> adjustUserWallet({
    required String userId,
    required int amount,
    required String note,
  }) async {
    final res = await _client.rpc(
      'admin_adjust_wallet',
      params: {
        'p_target_user_id': userId,
        'p_amount': amount,
        'p_note': note,
      },
    );
    return (res as num).toInt();
  }

  @override
  Future<void> approvePayment(String paymentId) async {
    await _client.rpc(
      'admin_approve_payment',
      params: {'p_payment_id': paymentId},
    );
  }

  @override
  Future<void> setUserRole({
    required String userId,
    required UserRole role,
  }) async {
    await _client.rpc(
      'admin_set_user_role',
      params: {'p_target_user_id': userId, 'p_role': role.name},
    );
  }

  @override
  Future<void> toggleUserActive({
    required String userId,
    required bool isActive,
  }) async {
    await _client.rpc(
      'admin_toggle_user_active',
      params: {'p_target_user_id': userId, 'p_is_active': isActive},
    );
  }

  @override
  Future<void> addAdminPhone({
    required String phone,
    String note = '',
  }) async {
    await _client.rpc(
      'admin_add_admin_phone',
      params: {'p_phone': phone, 'p_note': note},
    );
  }

  @override
  Future<void> removeAdminPhone(String phone) async {
    await _client.rpc(
      'admin_remove_admin_phone',
      params: {'p_phone': phone},
    );
  }

  @override
  Future<void> updateSettings({
    required int cutoffHours,
    required int minTopUp,
    required int maxTopUp,
    required String supportPhone,
  }) async {
    final nowIso = DateTime.now().toIso8601String();
    await _client.from('settings').upsert([
      {'key': 'cutoff_hours', 'value': cutoffHours, 'updated_at': nowIso},
      {
        'key': 'topup_limits',
        'value': {'min': minTopUp, 'max': maxTopUp},
        'updated_at': nowIso,
      },
      {'key': 'support_phone', 'value': supportPhone.trim(), 'updated_at': nowIso},
    ]);
  }
}

