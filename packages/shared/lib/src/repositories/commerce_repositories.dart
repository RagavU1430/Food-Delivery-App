import '../models/menu_item.dart';
import '../models/subscription_models.dart';
import '../models/wallet_models.dart';

abstract class WalletRepository {
  Future<WalletSummary> fetchWalletSummary({required String userId});

  Future<List<WalletTransaction>> fetchTransactions({required String userId});

  Future<List<PaymentRecord>> fetchPayments({required String userId});

  Future<PaymentRecord> createRechargeOrder({
    required String userId,
    required int amount,
    required PaymentMethod method,
  });

  /// Simulates / triggers backend verification. In production, Razorpay webhook
  /// verifies signature and credits the ledger; frontend never credits directly.
  Future<WalletSummary> verifyRechargePayment({
    required String userId,
    required String paymentId,
    required bool gatewaySuccess,
    String? razorpayPaymentId,
    String? failureReason,
  });

  Future<List<AppNotificationItem>> fetchNotifications({required String userId});

  Future<void> markAllNotificationsRead({required String userId});
}

abstract class SubscriptionRepository {
  Future<List<MealSubscription>> fetchSubscriptions({required String userId});

  Future<MealSubscription> activateSubscription({
    required String userId,
    required MenuItem item,
    required DateTime startDate,
    DateTime? endDate,
  });

  Future<MealSubscription> pauseSubscription({
    required String userId,
    required String subscriptionId,
  });

  Future<MealSubscription> resumeSubscription({
    required String userId,
    required String subscriptionId,
  });

  Future<MealSubscription> cancelSubscription({
    required String userId,
    required String subscriptionId,
  });
}

abstract class OrderRepository {
  Future<AppSettings> fetchSettings();

  Future<List<MealOrder>> fetchOrders({required String userId});

  /// Backend-driven daily order generation & confirmation (idempotent per user+meal+date).
  Future<int> runDailyOrderGeneration({
    required String userId,
    required DateTime targetDate,
  });

  Future<MealOrder> cancelOrder({
    required String userId,
    required String orderId,
    required String reason,
    DateTime? nowOverride,
  });

  /// Cancels one or more upcoming meal slots for a future date (e.g. tomorrow)
  /// before cutoff without terminating subscriptions.
  Future<List<MealOrder>> cancelTomorrowMeals({
    required String userId,
    required List<MealType> mealTypes,
    required DateTime targetDate,
    required String reason,
    DateTime? nowOverride,
  });

  Future<SupportTicket> createSupportTicket({
    required String userId,
    required String category,
    required String message,
  });

  Future<List<SupportTicket>> fetchMySupportTickets({required String userId});
}
