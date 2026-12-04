import '../models/admin_models.dart';
import '../models/menu_item.dart';
import '../models/subscription_models.dart';
import '../models/user_profile.dart';

abstract class AdminRepository {
  Future<AdminDashboardSnapshot> fetchDashboard();

  Future<List<AdminOrderView>> fetchDeliveryOrders();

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
  });

  Future<void> toggleMenuAvailability({
    required String itemId,
    required bool isAvailable,
  });

  Future<void> deleteMenuItem(String itemId);

  Future<int> generateDailyOrders({required DateTime targetDate});

  Future<void> updateOrderStatus({
    required String orderId,
    required MealOrderStatus status,
  });

  Future<void> setSubscriptionStatus({
    required String subscriptionId,
    required SubscriptionStatus status,
  });

  Future<int> adjustUserWallet({
    required String userId,
    required int amount,
    required String note,
  });

  Future<void> approvePayment(String paymentId);

  Future<void> setUserRole({
    required String userId,
    required UserRole role,
  });

  Future<void> toggleUserActive({
    required String userId,
    required bool isActive,
  });

  Future<void> addAdminPhone({
    required String phone,
    String note = '',
  });

  Future<void> removeAdminPhone(String phone);

  Future<void> updateSettings({
    required int cutoffHours,
    required int minTopUp,
    required int maxTopUp,
    required String supportPhone,
  });

  Future<List<SupportTicket>> fetchSupportTickets();

  Future<SupportTicket> updateSupportTicket({
    required String ticketId,
    required SupportTicketStatus status,
    String staffReply = '',
  });
}
