import 'dart:convert';

import '../models/menu_item.dart';
import '../models/subscription_models.dart';
import '../models/wallet_models.dart';
import 'commerce_repositories.dart';

/// Transaction-safe local backend engine mirroring Postgres + Edge Functions.
/// Used when USE_MOCK_BACKEND=true and in deterministic automated tests.
class LocalCommerceEngine {
  LocalCommerceEngine({
    AppSettings settings = const AppSettings(),
    this.onSaveState,
    this.onLoadState,
  }) : _settings = settings;

  AppSettings _settings;
  final Future<void> Function(String json)? onSaveState;
  final Future<String?> Function()? onLoadState;

  bool _hydrated = false;
  int _seq = 1;

  final List<PaymentRecord> _payments = [];
  final List<WalletTransaction> _transactions = [];
  final List<MealSubscription> _subscriptions = [];
  final List<MealOrder> _orders = [];
  final List<AppNotificationItem> _notifications = [];
  final List<SupportTicket> _tickets = [];

  AppSettings get settings => _settings;

  void updateSettings(AppSettings next) {
    _settings = next;
  }

  Future<void> _ensureHydrated() async {
    if (_hydrated) return;
    _hydrated = true;
    if (onLoadState == null) return;
    final raw = await onLoadState!();
    if (raw == null || raw.isEmpty) return;

    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      _seq = (map['seq'] as num?)?.toInt() ?? 1;
      _payments
        ..clear()
        ..addAll(
          ((map['payments'] as List<dynamic>?) ?? const [])
              .map((e) => PaymentRecord.fromJson(e as Map<String, dynamic>)),
        );
      _transactions
        ..clear()
        ..addAll(
          ((map['transactions'] as List<dynamic>?) ?? const []).map(
            (e) => WalletTransaction.fromJson(e as Map<String, dynamic>),
          ),
        );
      _subscriptions
        ..clear()
        ..addAll(
          ((map['subscriptions'] as List<dynamic>?) ?? const []).map(
            (e) => MealSubscription.fromJson(e as Map<String, dynamic>),
          ),
        );
      _orders
        ..clear()
        ..addAll(
          ((map['orders'] as List<dynamic>?) ?? const [])
              .map((e) => MealOrder.fromJson(e as Map<String, dynamic>)),
        );
      _notifications
        ..clear()
        ..addAll(
          ((map['notifications'] as List<dynamic>?) ?? const []).map(
            (e) => AppNotificationItem.fromJson(e as Map<String, dynamic>),
          ),
        );
    } catch (_) {
      // Ignore corrupt local state
    }
  }

  Future<void> _persist() async {
    if (onSaveState == null) return;
    final payload = jsonEncode({
      'seq': _seq,
      'payments': _payments.map((e) => e.toJson()).toList(),
      'transactions': _transactions.map((e) => e.toJson()).toList(),
      'subscriptions': _subscriptions.map((e) => e.toJson()).toList(),
      'orders': _orders.map((e) => e.toJson()).toList(),
      'notifications': _notifications.map((e) => e.toJson()).toList(),
    });
    await onSaveState!(payload);
  }

  String _nextId(String prefix) => '$prefix-${_seq++}';

  DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  int _balanceFor(String userId) {
    return _transactions
        .where((t) => t.userId == userId)
        .fold<int>(0, (sum, t) => sum + t.amount);
  }

  int _reservedFor(String userId) {
    return _orders
        .where(
          (o) => o.userId == userId && o.status == MealOrderStatus.scheduled,
        )
        .fold<int>(0, (sum, o) => sum + o.total);
  }

  Future<WalletSummary> getWalletSummary(String userId) async {
    await _ensureHydrated();
    return WalletSummary(
      balance: _balanceFor(userId),
      reservedAmount: _reservedFor(userId),
      limits: _settings.topUpLimits,
    );
  }

  Future<List<WalletTransaction>> getTransactions(String userId) async {
    await _ensureHydrated();
    final list = _transactions.where((t) => t.userId == userId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  Future<List<PaymentRecord>> getPayments(String userId) async {
    await _ensureHydrated();
    final list = _payments.where((p) => p.userId == userId).toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return list;
  }

  Future<PaymentRecord> createRechargeOrder({
    required String userId,
    required int amount,
    required PaymentMethod method,
  }) async {
    await _ensureHydrated();
    final min = _settings.topUpLimits.min;
    final max = _settings.topUpLimits.max;
    if (amount < min || amount > max) {
      throw ArgumentError('Recharge amount must be between ₹$min and ₹$max.');
    }
    final record = PaymentRecord(
      id: _nextId('pay'),
      userId: userId,
      razorpayOrderId: 'order_local_${DateTime.now().millisecondsSinceEpoch}_$_seq',
      amount: amount,
      method: method,
      status: PaymentStatus.created,
      createdAt: DateTime.now(),
    );
    _payments.add(record);
    await _persist();
    return record;
  }

  Future<WalletSummary> verifyRechargePayment({
    required String userId,
    required String paymentId,
    required bool gatewaySuccess,
    String? razorpayPaymentId,
    String? failureReason,
  }) async {
    await _ensureHydrated();
    final idx = _payments.indexWhere((p) => p.id == paymentId);
    if (idx == -1) {
      throw StateError('Payment record not found.');
    }
    final payment = _payments[idx];
    if (payment.userId != userId) {
      throw StateError('Unauthorized access to payment record.');
    }

    // Idempotent: already paid cannot credit twice
    if (payment.status == PaymentStatus.paid) {
      return getWalletSummary(userId);
    }

    if (!gatewaySuccess) {
      _payments[idx] = payment.copyWith(
        status: PaymentStatus.failed,
        razorpayPaymentId: razorpayPaymentId,
        failureReason: failureReason ?? 'Payment failed or cancelled by user',
      );
      _notifications.insert(
        0,
        AppNotificationItem(
          id: _nextId('notif'),
          userId: userId,
          type: AppNotificationType.paymentFailed,
          title: 'Recharge Failed',
          body:
              'Your ₹${payment.amount} ${payment.method.displayName} payment failed. No money was credited.',
          createdAt: DateTime.now(),
        ),
      );
      await _persist();
      return getWalletSummary(userId);
    }

    final rzpPayId = razorpayPaymentId ??
        'pay_verified_${DateTime.now().millisecondsSinceEpoch}_$_seq';

    // Prevent duplicate credit for same gateway payment ID
    final duplicateGatewayId = _payments.any(
      (p) => p.id != paymentId && p.razorpayPaymentId == rzpPayId,
    );
    if (duplicateGatewayId) {
      throw StateError('Duplicate payment reference detected.');
    }

    _payments[idx] = payment.copyWith(
      status: PaymentStatus.paid,
      razorpayPaymentId: rzpPayId,
      verifiedAt: DateTime.now(),
    );

    final alreadyCredited = _transactions.any(
      (t) => t.type == WalletTransactionType.topup && t.paymentId == paymentId,
    );
    if (!alreadyCredited) {
      _transactions.insert(
        0,
        WalletTransaction(
          id: _nextId('tx'),
          userId: userId,
          amount: payment.amount,
          type: WalletTransactionType.topup,
          paymentId: paymentId,
          note: 'Wallet recharge (${payment.method.displayName})',
          createdAt: DateTime.now(),
        ),
      );
      final newBal = _balanceFor(userId);
      _notifications.insert(
        0,
        AppNotificationItem(
          id: _nextId('notif'),
          userId: userId,
          type: AppNotificationType.rechargeSuccess,
          title: 'Wallet Recharged',
          body: '₹${payment.amount} credited. Available balance: ₹$newBal.',
          createdAt: DateTime.now(),
        ),
      );
    }

    await _persist();
    return getWalletSummary(userId);
  }

  Future<List<MealSubscription>> getSubscriptions(String userId) async {
    await _ensureHydrated();
    return _subscriptions.where((s) => s.userId == userId).toList();
  }

  Future<MealSubscription> activateSubscription({
    required String userId,
    required MenuItem item,
    required DateTime startDate,
    DateTime? endDate,
  }) async {
    await _ensureHydrated();
    final start = _dayOnly(startDate);
    final end = endDate != null ? _dayOnly(endDate) : null;
    if (end != null && end.isBefore(start)) {
      throw ArgumentError('End date cannot be before start date.');
    }

    final existingIdx = _subscriptions.indexWhere(
      (s) => s.userId == userId && s.mealType == item.mealType,
    );

    final MealSubscription sub;
    if (existingIdx != -1) {
      sub = _subscriptions[existingIdx].copyWith(
        menuItemId: item.id,
        itemName: item.name,
        dailyPrice: item.price,
        status: SubscriptionStatus.active,
        startDate: start,
        endDate: end,
        clearEndDate: end == null,
      );
      _subscriptions[existingIdx] = sub;
    } else {
      sub = MealSubscription(
        id: _nextId('sub'),
        userId: userId,
        mealType: item.mealType,
        menuItemId: item.id,
        itemName: item.name,
        dailyPrice: item.price,
        status: SubscriptionStatus.active,
        startDate: start,
        endDate: end,
        createdAt: DateTime.now(),
      );
      _subscriptions.add(sub);
    }

    // Backend-driven order generation for start date (if today or earlier) & tomorrow preview
    final today = _dayOnly(DateTime.now());
    if (!start.isAfter(today)) {
      await _generateForDateInternal(userId: userId, targetDate: today);
    }
    await _ensureScheduledTomorrow(userId: userId, sub: sub, today: today);

    await _persist();
    return sub;
  }

  Future<MealSubscription> pauseSubscription({
    required String userId,
    required String subscriptionId,
  }) async {
    return _updateSubscriptionStatus(
      userId: userId,
      subscriptionId: subscriptionId,
      status: SubscriptionStatus.paused,
    );
  }

  Future<MealSubscription> resumeSubscription({
    required String userId,
    required String subscriptionId,
  }) async {
    final sub = await _updateSubscriptionStatus(
      userId: userId,
      subscriptionId: subscriptionId,
      status: SubscriptionStatus.active,
    );
    final today = _dayOnly(DateTime.now());
    await _ensureScheduledTomorrow(userId: userId, sub: sub, today: today);
    await _persist();
    return sub;
  }

  Future<MealSubscription> cancelSubscription({
    required String userId,
    required String subscriptionId,
  }) async {
    return _updateSubscriptionStatus(
      userId: userId,
      subscriptionId: subscriptionId,
      status: SubscriptionStatus.cancelled,
    );
  }

  Future<MealSubscription> _updateSubscriptionStatus({
    required String userId,
    required String subscriptionId,
    required SubscriptionStatus status,
  }) async {
    await _ensureHydrated();
    final idx = _subscriptions.indexWhere((s) => s.id == subscriptionId);
    if (idx == -1) {
      throw StateError('Subscription not found.');
    }
    final sub = _subscriptions[idx];
    if (sub.userId != userId) {
      throw StateError('Unauthorized access to subscription.');
    }
    final updated = sub.copyWith(status: status);
    _subscriptions[idx] = updated;
    await _persist();
    return updated;
  }

  Future<void> _ensureScheduledTomorrow({
    required String userId,
    required MealSubscription sub,
    required DateTime today,
  }) async {
    final tomorrow = today.add(const Duration(days: 1));
    if (!sub.isActiveOn(tomorrow)) return;

    final exists = _orders.any(
      (o) =>
          o.userId == userId &&
          o.mealType == sub.mealType &&
          _dayOnly(o.orderDate) == tomorrow,
    );
    if (!exists) {
      _orders.add(
        MealOrder(
          id: _nextId('ord'),
          userId: userId,
          subscriptionId: sub.id,
          menuItemId: sub.menuItemId,
          itemName: sub.itemName,
          isVeg: true,
          mealType: sub.mealType,
          unitPrice: sub.dailyPrice,
          total: sub.dailyPrice,
          orderDate: tomorrow,
          status: MealOrderStatus.scheduled,
          createdAt: DateTime.now(),
        ),
      );
    }
  }

  /// Backend-driven daily order generation & confirmation (mirrors SQL RPC).
  Future<int> generateDailyOrdersForDate({
    required String userId,
    required DateTime targetDate,
  }) async {
    await _ensureHydrated();
    final count = await _generateForDateInternal(
      userId: userId,
      targetDate: _dayOnly(targetDate),
    );
    await _persist();
    return count;
  }

  Future<int> _generateForDateInternal({
    required String userId,
    required DateTime targetDate,
  }) async {
    var processed = 0;
    final activeSubs = _subscriptions
        .where((s) => s.userId == userId && s.isActiveOn(targetDate))
        .toList();

    for (var sub in activeSubs) {
      var orderIdx = _orders.indexWhere(
        (o) =>
            o.userId == userId &&
            o.mealType == sub.mealType &&
            _dayOnly(o.orderDate) == targetDate,
      );

      if (orderIdx == -1) {
        _orders.add(
          MealOrder(
            id: _nextId('ord'),
            userId: userId,
            subscriptionId: sub.id,
            menuItemId: sub.menuItemId,
            itemName: sub.itemName,
            isVeg: true,
            mealType: sub.mealType,
            unitPrice: sub.dailyPrice,
            total: sub.dailyPrice,
            orderDate: targetDate,
            status: MealOrderStatus.scheduled,
            createdAt: DateTime.now(),
          ),
        );
        orderIdx = _orders.length - 1;
      }

      final order = _orders[orderIdx];
      // Do not regenerate/re-debit cancelled, confirmed, or delivered orders
      if (order.status != MealOrderStatus.scheduled &&
          order.status != MealOrderStatus.failed) {
        continue;
      }

      // If an earlier attempt failed for insufficient balance, allow retry once recharged
      final balance = _balanceFor(userId);
      final alreadyDebited = _transactions.any(
        (t) =>
            t.type == WalletTransactionType.debit && t.orderId == order.id,
      );

      if (alreadyDebited) {
        continue;
      }

      if (balance >= order.total) {
        _orders[orderIdx] = order.copyWith(
          status: MealOrderStatus.confirmed,
          confirmedAt: DateTime.now(),
          failureReason: null,
        );
        _notifications.insert(
          0,
          AppNotificationItem(
            id: _nextId('notif'),
            userId: userId,
            type: AppNotificationType.dailyDeduction,
            title: '${sub.mealType.displayName} Confirmed',
            body:
                '${order.itemName} confirmed. ₹${order.total} will be deducted when delivered.',
            createdAt: DateTime.now(),
          ),
        );
        processed++;
      } else if (order.status != MealOrderStatus.failed) {
        _orders[orderIdx] = order.copyWith(
          status: MealOrderStatus.failed,
          failureReason: 'Insufficient wallet balance',
        );
        _notifications.insert(
          0,
          AppNotificationItem(
            id: _nextId('notif'),
            userId: userId,
            type: AppNotificationType.insufficientBalance,
            title: '${sub.mealType.displayName} Not Confirmed',
            body:
                'Insufficient balance (₹$balance) for ₹${order.total} ${sub.mealType.displayName.toLowerCase()}. Recharge wallet to resume future meals.',
            createdAt: DateTime.now(),
          ),
        );
        processed++;
      }
    }

    return processed;
  }

  Future<List<MealOrder>> getOrders(String userId) async {
    await _ensureHydrated();
    final list = _orders.where((o) => o.userId == userId).toList()
      ..sort((a, b) => b.orderDate.compareTo(a.orderDate));
    return list;
  }

  /// Marks an order as delivered (by Admin or Delivery Boy) and deducts wallet once.
  Future<MealOrder> markOrderDelivered({required String orderId}) async {
    await _ensureHydrated();
    final idx = _orders.indexWhere((o) => o.id == orderId);
    if (idx < 0) throw Exception('Order not found');
    final order = _orders[idx];
    if (order.status == MealOrderStatus.cancelled) {
      throw Exception('Cancelled orders cannot be marked delivered');
    }

    final alreadyDebited = _transactions.any(
      (t) => t.type == WalletTransactionType.debit && t.orderId == order.id,
    );

    if (!alreadyDebited) {
      final balance = _balanceFor(order.userId);
      if (balance < order.total) {
        throw Exception(
          'Insufficient wallet balance (₹$balance) to mark ₹${order.total} order as delivered',
        );
      }

      _transactions.insert(
        0,
        WalletTransaction(
          id: _nextId('tx'),
          userId: order.userId,
          amount: -order.total,
          type: WalletTransactionType.debit,
          orderId: order.id,
          note: '${order.mealType.displayName} delivered (${order.itemName})',
          createdAt: DateTime.now(),
        ),
      );

      final newBalance = _balanceFor(order.userId);
      _notifications.insert(
        0,
        AppNotificationItem(
          id: _nextId('notif'),
          userId: order.userId,
          type: AppNotificationType.dailyDeduction,
          title: '${order.mealType.displayName} Delivered',
          body:
              '₹${order.total} deducted for ${order.itemName}. Balance: ₹$newBalance.',
          createdAt: DateTime.now(),
        ),
      );

      final dailyBurn = _subscriptions
          .where(
            (s) =>
                s.userId == order.userId &&
                s.status == SubscriptionStatus.active,
          )
          .fold<int>(0, (sum, s) => sum + s.dailyPrice);
      if (dailyBurn > 0 && newBalance < dailyBurn) {
        _notifications.insert(
          0,
          AppNotificationItem(
            id: _nextId('notif'),
            userId: order.userId,
            type: AppNotificationType.lowBalance,
            title: 'Low Wallet Balance',
            body:
                'Balance ₹$newBalance is below your daily meal total (₹$dailyBurn). Please recharge.',
            createdAt: DateTime.now(),
          ),
        );
      }
    }

    final delivered = order.copyWith(
      status: MealOrderStatus.delivered,
      confirmedAt: order.confirmedAt ?? DateTime.now(),
      deliveredAt: DateTime.now(),
      failureReason: null,
    );
    _orders[idx] = delivered;
    await _persist();
    return delivered;
  }

  Future<MealOrder> cancelOrder({
    required String userId,
    required String orderId,
    required String reason,
    DateTime? nowOverride,
  }) async {
    await _ensureHydrated();
    final idx = _orders.indexWhere((o) => o.id == orderId);
    if (idx == -1) {
      throw StateError('Order not found.');
    }
    final order = _orders[idx];
    if (order.userId != userId) {
      throw StateError('Unauthorized: cannot cancel another user\'s order.');
    }
    final now = nowOverride ?? DateTime.now();
    if (!order.canCancelAt(now, _settings)) {
      throw StateError(
        'Cancellation cutoff (${_settings.cutoffHours}h before slot) has passed or order cannot be cancelled.',
      );
    }

    final wasDebited = _transactions.any(
      (t) => t.type == WalletTransactionType.debit && t.orderId == order.id,
    );

    final updated = order.copyWith(
      status: MealOrderStatus.cancelled,
      cancelReason: reason,
      cancelledAt: now,
    );
    _orders[idx] = updated;

    if (wasDebited) {
      _transactions.insert(
        0,
        WalletTransaction(
          id: _nextId('tx'),
          userId: userId,
          amount: order.total,
          type: WalletTransactionType.refund,
          orderId: order.id,
          note: 'Refund for cancelled ${order.mealType.displayName}',
          createdAt: now,
        ),
      );
    }

    _notifications.insert(
      0,
      AppNotificationItem(
        id: _nextId('notif'),
        userId: userId,
        type: AppNotificationType.orderCancelled,
        title: '${order.mealType.displayName} Cancelled',
        body: wasDebited
            ? 'Cancelled ${order.itemName}. ₹${order.total} refunded to wallet.'
            : 'Cancelled ${order.itemName}. No wallet deduction was made.',
        createdAt: now,
      ),
    );

    await _persist();
    return updated;
  }

  Future<List<MealOrder>> cancelTomorrowMeals({
    required String userId,
    required List<MealType> mealTypes,
    required DateTime targetDate,
    required String reason,
    DateTime? nowOverride,
  }) async {
    await _ensureHydrated();
    final dayOnly = DateTime(targetDate.year, targetDate.month, targetDate.day);
    final now = nowOverride ?? DateTime.now();
    final cancelled = <MealOrder>[];

    for (final mealType in mealTypes) {
      var idx = _orders.indexWhere((o) {
        final d = DateTime(o.orderDate.year, o.orderDate.month, o.orderDate.day);
        return o.userId == userId &&
            o.mealType == mealType &&
            d == dayOnly &&
            (o.status == MealOrderStatus.scheduled ||
                o.status == MealOrderStatus.confirmed);
      });

      if (idx == -1) {
        // Ensure tomorrow's order exists if active subscription exists
        final subIdx = _subscriptions.indexWhere(
          (s) =>
              s.userId == userId &&
              s.mealType == mealType &&
              s.status == SubscriptionStatus.active,
        );
        if (subIdx == -1) continue;
        final sub = _subscriptions[subIdx];
        final created = MealOrder(
          id: _nextId('ord'),
          userId: userId,
          subscriptionId: sub.id,
          menuItemId: sub.menuItemId,
          itemName: sub.itemName,
          isVeg: true,
          mealType: mealType,
          unitPrice: sub.dailyPrice,
          orderDate: dayOnly,
          total: sub.dailyPrice,
          status: MealOrderStatus.scheduled,
          createdAt: now,
        );
        _orders.insert(0, created);
        idx = 0;
      }

      final order = _orders[idx];
      if (!order.canCancelAt(now, _settings)) {
        throw StateError(
          'Cancellation cutoff (${_settings.cutoffHours}h before slot) has passed.',
        );
      }

      final wasDebited = _transactions.any(
        (t) => t.type == WalletTransactionType.debit && t.orderId == order.id,
      );
      final updated = order.copyWith(
        status: MealOrderStatus.cancelled,
        cancelReason: reason,
        cancelledAt: now,
      );
      _orders[idx] = updated;
      cancelled.add(updated);

      if (wasDebited) {
        _transactions.insert(
          0,
          WalletTransaction(
            id: _nextId('tx'),
            userId: userId,
            amount: order.total,
            type: WalletTransactionType.refund,
            orderId: order.id,
            note: 'Refund for cancelled ${order.mealType.displayName}',
            createdAt: now,
          ),
        );
      }
      _notifications.insert(
        0,
        AppNotificationItem(
          id: _nextId('notif'),
          userId: userId,
          type: AppNotificationType.orderCancelled,
          title: '${order.mealType.displayName} Cancelled',
          body: wasDebited
              ? 'Cancelled ${order.itemName}. ₹${order.total} refunded to wallet.'
              : 'Cancelled ${order.itemName}. No wallet deduction was made.',
          createdAt: now,
        ),
      );
    }

    if (cancelled.isEmpty) {
      throw StateError('No active tomorrow meals found to cancel.');
    }

    await _persist();
    return cancelled;
  }

  Future<List<AppNotificationItem>> getNotifications(String userId) async {
    await _ensureHydrated();
    return _notifications.where((n) => n.userId == userId).toList();
  }

  Future<SupportTicket> createSupportTicket({
    required String userId,
    required String category,
    required String message,
  }) async {
    await _ensureHydrated();
    final trimmed = message.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Please describe your issue before submitting.');
    }
    final now = DateTime.now();
    final code = 'PG-${_seq.toString().padLeft(4, '0')}';
    final ticket = SupportTicket(
      id: _nextId('tkt'),
      ticketCode: code,
      userId: userId,
      category: category.trim().isEmpty ? 'Other' : category.trim(),
      message: trimmed,
      status: SupportTicketStatus.open,
      createdAt: now,
    );
    _tickets.insert(0, ticket);
    _notifications.insert(
      0,
      AppNotificationItem(
        id: _nextId('notif'),
        userId: userId,
        type: AppNotificationType.supportTicket,
        title: 'Ticket $code Submitted',
        body: '${ticket.category}: ${trimmed.length > 100 ? '${trimmed.substring(0, 100)}...' : trimmed}',
        createdAt: now,
      ),
    );
    await _persist();
    return ticket;
  }

  Future<List<SupportTicket>> getSupportTickets(String userId) async {
    await _ensureHydrated();
    return _tickets.where((t) => t.userId == userId).toList();
  }

  List<SupportTicket> get allTickets => List.unmodifiable(_tickets);

  Future<SupportTicket> updateSupportTicket({
    required String ticketId,
    required SupportTicketStatus status,
    String staffReply = '',
  }) async {
    await _ensureHydrated();
    final idx = _tickets.indexWhere((t) => t.id == ticketId);
    if (idx < 0) throw StateError('Support ticket not found.');
    final now = DateTime.now();
    final existing = _tickets[idx];
    final updated = existing.copyWith(
      status: status,
      staffReply: staffReply.trim().isNotEmpty ? staffReply.trim() : existing.staffReply,
      updatedAt: now,
      resolvedAt: status == SupportTicketStatus.resolved ? now : existing.resolvedAt,
    );
    _tickets[idx] = updated;
    await _persist();
    return updated;
  }

  Future<void> markAllNotificationsRead(String userId) async {
    await _ensureHydrated();
    for (var i = 0; i < _notifications.length; i++) {
      if (_notifications[i].userId == userId && !_notifications[i].isRead) {
        _notifications[i] = _notifications[i].copyWith(isRead: true);
      }
    }
    await _persist();
  }
}

class LocalWalletRepository implements WalletRepository {
  LocalWalletRepository(this._engine);
  final LocalCommerceEngine _engine;

  @override
  Future<WalletSummary> fetchWalletSummary({required String userId}) =>
      _engine.getWalletSummary(userId);

  @override
  Future<List<WalletTransaction>> fetchTransactions({required String userId}) =>
      _engine.getTransactions(userId);

  @override
  Future<List<PaymentRecord>> fetchPayments({required String userId}) =>
      _engine.getPayments(userId);

  @override
  Future<PaymentRecord> createRechargeOrder({
    required String userId,
    required int amount,
    required PaymentMethod method,
  }) =>
      _engine.createRechargeOrder(
        userId: userId,
        amount: amount,
        method: method,
      );

  @override
  Future<WalletSummary> verifyRechargePayment({
    required String userId,
    required String paymentId,
    required bool gatewaySuccess,
    String? razorpayPaymentId,
    String? failureReason,
  }) =>
      _engine.verifyRechargePayment(
        userId: userId,
        paymentId: paymentId,
        gatewaySuccess: gatewaySuccess,
        razorpayPaymentId: razorpayPaymentId,
        failureReason: failureReason,
      );

  @override
  Future<List<AppNotificationItem>> fetchNotifications({
    required String userId,
  }) =>
      _engine.getNotifications(userId);

  @override
  Future<void> markAllNotificationsRead({required String userId}) =>
      _engine.markAllNotificationsRead(userId);
}

class LocalSubscriptionRepository implements SubscriptionRepository {
  LocalSubscriptionRepository(this._engine);
  final LocalCommerceEngine _engine;

  @override
  Future<List<MealSubscription>> fetchSubscriptions({required String userId}) =>
      _engine.getSubscriptions(userId);

  @override
  Future<MealSubscription> activateSubscription({
    required String userId,
    required MenuItem item,
    required DateTime startDate,
    DateTime? endDate,
  }) =>
      _engine.activateSubscription(
        userId: userId,
        item: item,
        startDate: startDate,
        endDate: endDate,
      );

  @override
  Future<MealSubscription> pauseSubscription({
    required String userId,
    required String subscriptionId,
  }) =>
      _engine.pauseSubscription(
        userId: userId,
        subscriptionId: subscriptionId,
      );

  @override
  Future<MealSubscription> resumeSubscription({
    required String userId,
    required String subscriptionId,
  }) =>
      _engine.resumeSubscription(
        userId: userId,
        subscriptionId: subscriptionId,
      );

  @override
  Future<MealSubscription> cancelSubscription({
    required String userId,
    required String subscriptionId,
  }) =>
      _engine.cancelSubscription(
        userId: userId,
        subscriptionId: subscriptionId,
      );
}

class LocalOrderRepository implements OrderRepository {
  LocalOrderRepository(this._engine);
  final LocalCommerceEngine _engine;

  @override
  Future<AppSettings> fetchSettings() async => _engine.settings;

  @override
  Future<List<MealOrder>> fetchOrders({required String userId}) =>
      _engine.getOrders(userId);

  @override
  Future<int> runDailyOrderGeneration({
    required String userId,
    required DateTime targetDate,
  }) =>
      _engine.generateDailyOrdersForDate(
        userId: userId,
        targetDate: targetDate,
      );

  @override
  Future<MealOrder> cancelOrder({
    required String userId,
    required String orderId,
    required String reason,
    DateTime? nowOverride,
  }) =>
      _engine.cancelOrder(
        userId: userId,
        orderId: orderId,
        reason: reason,
        nowOverride: nowOverride,
      );

  @override
  Future<List<MealOrder>> cancelTomorrowMeals({
    required String userId,
    required List<MealType> mealTypes,
    required DateTime targetDate,
    required String reason,
    DateTime? nowOverride,
  }) =>
      _engine.cancelTomorrowMeals(
        userId: userId,
        mealTypes: mealTypes,
        targetDate: targetDate,
        reason: reason,
        nowOverride: nowOverride,
      );

  Future<MealOrder> markOrderDelivered({required String orderId}) =>
      _engine.markOrderDelivered(orderId: orderId);

  @override
  Future<SupportTicket> createSupportTicket({
    required String userId,
    required String category,
    required String message,
  }) =>
      _engine.createSupportTicket(
        userId: userId,
        category: category,
        message: message,
      );

  @override
  Future<List<SupportTicket>> fetchMySupportTickets({
    required String userId,
  }) =>
      _engine.getSupportTickets(userId);
}
