import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

import '../../../core/providers/app_providers.dart';
import '../../auth/providers/auth_controller.dart';

class CommerceState {
  const CommerceState({
    this.isLoading = true,
    this.isMutating = false,
    this.summary = const WalletSummary(
      balance: 0,
      reservedAmount: 0,
      limits: TopUpLimits(min: 50, max: 10000),
    ),
    this.transactions = const [],
    this.payments = const [],
    this.subscriptions = const [],
    this.orders = const [],
    this.notifications = const [],
    this.tickets = const [],
    this.settings = const AppSettings(),
    this.errorMessage,
  });

  final bool isLoading;
  final bool isMutating;
  final WalletSummary summary;
  final List<WalletTransaction> transactions;
  final List<PaymentRecord> payments;
  final List<MealSubscription> subscriptions;
  final List<MealOrder> orders;
  final List<AppNotificationItem> notifications;
  final List<SupportTicket> tickets;
  final AppSettings settings;
  final String? errorMessage;

  int get unreadNotificationsCount =>
      notifications.where((n) => !n.isRead).length;

  int get activeDailyBurn => subscriptions
      .where((s) => s.status == SubscriptionStatus.active)
      .fold<int>(0, (sum, s) => sum + s.dailyPrice);

  bool get hasInsufficientBalanceIssue {
    if (activeDailyBurn > 0 && summary.balance < activeDailyBurn) {
      return true;
    }
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return orders.any((o) {
      if (o.status != MealOrderStatus.failed) return false;
      final orderDay = DateTime(o.orderDate.year, o.orderDate.month, o.orderDate.day);
      return !orderDay.isBefore(today) && summary.balance < o.total;
    });
  }

  MealSubscription? subscriptionFor(MealType mealType) {
    for (final s in subscriptions) {
      if (s.mealType == mealType) return s;
    }
    return null;
  }

  MealOrder? tomorrowOrderFor(MealType mealType) {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day)
        .add(const Duration(days: 1));
    for (final o in orders) {
      final d = DateTime(o.orderDate.year, o.orderDate.month, o.orderDate.day);
      if (o.mealType == mealType &&
          d == tomorrow &&
          (o.status == MealOrderStatus.scheduled ||
              o.status == MealOrderStatus.confirmed)) {
        return o;
      }
    }
    return null;
  }

  MealOrder? tomorrowCancelledFor(MealType mealType) {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day)
        .add(const Duration(days: 1));
    for (final o in orders) {
      final d = DateTime(o.orderDate.year, o.orderDate.month, o.orderDate.day);
      if (o.mealType == mealType &&
          d == tomorrow &&
          o.status == MealOrderStatus.cancelled) {
        return o;
      }
    }
    return null;
  }

  List<MealSubscription> get activeTomorrowSubscriptions {
    final now = DateTime.now();
    final tomorrow = DateTime(now.year, now.month, now.day)
        .add(const Duration(days: 1));
    return subscriptions.where((s) {
      if (s.status != SubscriptionStatus.active) return false;
      final alreadyCancelled = tomorrowCancelledFor(s.mealType) != null;
      return !alreadyCancelled && s.isActiveOn(tomorrow);
    }).toList();
  }

  CommerceState copyWith({
    bool? isLoading,
    bool? isMutating,
    WalletSummary? summary,
    List<WalletTransaction>? transactions,
    List<PaymentRecord>? payments,
    List<MealSubscription>? subscriptions,
    List<MealOrder>? orders,
    List<AppNotificationItem>? notifications,
    List<SupportTicket>? tickets,
    AppSettings? settings,
    String? errorMessage,
    bool clearError = false,
  }) {
    return CommerceState(
      isLoading: isLoading ?? this.isLoading,
      isMutating: isMutating ?? this.isMutating,
      summary: summary ?? this.summary,
      transactions: transactions ?? this.transactions,
      payments: payments ?? this.payments,
      subscriptions: subscriptions ?? this.subscriptions,
      orders: orders ?? this.orders,
      notifications: notifications ?? this.notifications,
      tickets: tickets ?? this.tickets,
      settings: settings ?? this.settings,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class CommerceController extends StateNotifier<CommerceState> {
  CommerceController(this._ref) : super(const CommerceState()) {
    refreshAll();
  }

  final Ref _ref;

  String get _userId =>
      _ref.read(authControllerProvider).session.userId ?? 'demo-user-001';

  Future<void> refreshAll() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final walletRepo = _ref.read(walletRepositoryProvider);
      final subRepo = _ref.read(subscriptionRepositoryProvider);
      final orderRepo = _ref.read(orderRepositoryProvider);

      final uid = _userId;
      final results = await Future.wait([
        walletRepo.fetchWalletSummary(userId: uid),
        walletRepo.fetchTransactions(userId: uid),
        walletRepo.fetchPayments(userId: uid),
        subRepo.fetchSubscriptions(userId: uid),
        orderRepo.fetchOrders(userId: uid),
        walletRepo.fetchNotifications(userId: uid),
        orderRepo.fetchSettings(),
        orderRepo.fetchMySupportTickets(userId: uid).catchError((_) => const <SupportTicket>[]),
      ]);

      state = state.copyWith(
        isLoading: false,
        summary: results[0] as WalletSummary,
        transactions: results[1] as List<WalletTransaction>,
        payments: results[2] as List<PaymentRecord>,
        subscriptions: results[3] as List<MealSubscription>,
        orders: results[4] as List<MealOrder>,
        notifications: results[5] as List<AppNotificationItem>,
        settings: results[6] as AppSettings,
        tickets: results[7] as List<SupportTicket>,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: _clean(e),
      );
    }
  }

  /// Lightweight background refresh for platform settings (e.g. Mess Support phone).
  Future<void> refreshSettings() async {
    try {
      final settings = await _ref.read(orderRepositoryProvider).fetchSettings();
      if (!mounted) return;
      state = state.copyWith(settings: settings);
    } catch (_) {
      // Keep existing cached settings if background refresh fails
    }
  }

  Future<PaymentRecord?> rechargeWallet({
    required int amount,
    required PaymentMethod method,
    required bool gatewaySuccess,
    String? failureReason,
  }) async {
    state = state.copyWith(isMutating: true, clearError: true);
    try {
      final walletRepo = _ref.read(walletRepositoryProvider);
      final uid = _userId;
      final payment = await walletRepo.createRechargeOrder(
        userId: uid,
        amount: amount,
        method: method,
      );

      await walletRepo.verifyRechargePayment(
        userId: uid,
        paymentId: payment.id,
        gatewaySuccess: gatewaySuccess,
        failureReason: failureReason,
      );

      await refreshAll();
      state = state.copyWith(isMutating: false);
      final payments = state.payments;
      return payments.firstWhere((p) => p.id == payment.id, orElse: () => payment);
    } catch (e) {
      state = state.copyWith(isMutating: false, errorMessage: _clean(e));
      return null;
    }
  }

  Future<bool> activateSubscription({
    required MenuItem item,
    required DateTime startDate,
    DateTime? endDate,
  }) async {
    state = state.copyWith(isMutating: true, clearError: true);
    try {
      await _ref.read(subscriptionRepositoryProvider).activateSubscription(
            userId: _userId,
            item: item,
            startDate: startDate,
            endDate: endDate,
          );
      await refreshAll();
      state = state.copyWith(isMutating: false);
      return true;
    } catch (e) {
      state = state.copyWith(isMutating: false, errorMessage: _clean(e));
      return false;
    }
  }

  Future<bool> pauseSubscription(String subscriptionId) async {
    return _runMutation(() => _ref
        .read(subscriptionRepositoryProvider)
        .pauseSubscription(userId: _userId, subscriptionId: subscriptionId));
  }

  Future<bool> resumeSubscription(String subscriptionId) async {
    return _runMutation(() => _ref
        .read(subscriptionRepositoryProvider)
        .resumeSubscription(userId: _userId, subscriptionId: subscriptionId));
  }

  Future<bool> cancelSubscription(String subscriptionId) async {
    return _runMutation(() => _ref
        .read(subscriptionRepositoryProvider)
        .cancelSubscription(userId: _userId, subscriptionId: subscriptionId));
  }

  Future<bool> cancelOrder({
    required String orderId,
    required String reason,
  }) async {
    return _runMutation(
      () => _ref.read(orderRepositoryProvider).cancelOrder(
            userId: _userId,
            orderId: orderId,
            reason: reason,
          ),
    );
  }

  Future<bool> cancelTomorrowMeals({
    required List<MealType> mealTypes,
    required DateTime targetDate,
    required String reason,
  }) async {
    return _runMutation(
      () => _ref.read(orderRepositoryProvider).cancelTomorrowMeals(
            userId: _userId,
            mealTypes: mealTypes,
            targetDate: targetDate,
            reason: reason,
          ),
    );
  }

  Future<bool> generateOrdersForDate(DateTime date) async {
    return _runMutation(
      () => _ref.read(orderRepositoryProvider).runDailyOrderGeneration(
            userId: _userId,
            targetDate: date,
          ),
    );
  }

  Future<void> markNotificationsRead() async {
    await _ref
        .read(walletRepositoryProvider)
        .markAllNotificationsRead(userId: _userId);
    state = state.copyWith(
      notifications:
          state.notifications.map((n) => n.copyWith(isRead: true)).toList(),
    );
  }

  Future<SupportTicket?> createSupportTicket({
    required String category,
    required String message,
  }) async {
    state = state.copyWith(isMutating: true, clearError: true);
    try {
      final ticket = await _ref.read(orderRepositoryProvider).createSupportTicket(
            userId: _userId,
            category: category,
            message: message,
          );
      await refreshAll();
      state = state.copyWith(isMutating: false);
      return ticket;
    } catch (e) {
      state = state.copyWith(isMutating: false, errorMessage: _clean(e));
      return null;
    }
  }

  Future<bool> _runMutation(Future<dynamic> Function() action) async {
    state = state.copyWith(isMutating: true, clearError: true);
    try {
      await action();
      await refreshAll();
      state = state.copyWith(isMutating: false);
      return true;
    } catch (e) {
      state = state.copyWith(isMutating: false, errorMessage: _clean(e));
      return false;
    }
  }

  String _clean(Object error) => error.toString().replaceFirst('Exception: ', '');
}

final commerceControllerProvider =
    StateNotifierProvider<CommerceController, CommerceState>((ref) {
  // Rebuild commerce state whenever authenticated user changes
  ref.watch(authControllerProvider.select((s) => s.session.userId));
  return CommerceController(ref);
});
