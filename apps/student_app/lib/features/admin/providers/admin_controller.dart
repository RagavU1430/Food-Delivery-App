import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

import '../../../core/providers/app_providers.dart';
import '../../auth/providers/auth_controller.dart';
import '../../menu/providers/menu_controller.dart';
import '../../wallet/providers/commerce_controller.dart';

class AdminUiState {
  const AdminUiState({
    this.isLoading = false,
    this.isMutating = false,
    this.snapshot = const AdminDashboardSnapshot(),
    this.tickets = const [],
    this.errorMessage,
  });

  final bool isLoading;
  final bool isMutating;
  final AdminDashboardSnapshot snapshot;
  final List<SupportTicket> tickets;
  final String? errorMessage;

  AdminUiState copyWith({
    bool? isLoading,
    bool? isMutating,
    AdminDashboardSnapshot? snapshot,
    List<SupportTicket>? tickets,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AdminUiState(
      isLoading: isLoading ?? this.isLoading,
      isMutating: isMutating ?? this.isMutating,
      snapshot: snapshot ?? this.snapshot,
      tickets: tickets ?? this.tickets,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AdminController extends StateNotifier<AdminUiState> {
  AdminController(this._ref) : super(const AdminUiState()) {
    final session = _ref.read(authControllerProvider).session;
    if (session.isAuthenticated && session.isAdmin) {
      refresh();
    }
    _ref.listen<AuthUiState>(authControllerProvider, (prev, next) {
      final wasAdmin = prev?.session.isAdmin ?? false;
      if (!wasAdmin && next.session.isAdmin) {
        refresh();
      } else if (wasAdmin && !next.session.isAdmin) {
        state = const AdminUiState();
      }
    });
  }

  final Ref _ref;

  AdminRepository get _repo => _ref.read(adminRepositoryProvider);

  Future<void> refresh() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final results = await Future.wait([
        _repo.fetchDashboard(),
        _repo.fetchSupportTickets().catchError((_) => const <SupportTicket>[]),
      ]);
      state = state.copyWith(
        isLoading: false,
        snapshot: results[0] as AdminDashboardSnapshot,
        tickets: results[1] as List<SupportTicket>,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: _clean(e));
    }
  }

  Future<bool> updateSupportTicket({
    required String ticketId,
    required SupportTicketStatus status,
    String staffReply = '',
  }) async {
    final previous = state.tickets;
    state = state.copyWith(
      tickets: state.tickets
          .map((t) => t.id == ticketId
              ? t.copyWith(
                  status: status,
                  staffReply: staffReply.trim().isNotEmpty
                      ? staffReply.trim()
                      : t.staffReply,
                  updatedAt: DateTime.now(),
                )
              : t)
          .toList(),
      clearError: true,
    );
    try {
      final updated = await _repo.updateSupportTicket(
        ticketId: ticketId,
        status: status,
        staffReply: staffReply,
      );
      state = state.copyWith(
        tickets: state.tickets
            .map((t) => t.id == ticketId ? updated : t)
            .toList(),
      );
      return true;
    } catch (e) {
      state = state.copyWith(tickets: previous, errorMessage: _clean(e));
      return false;
    }
  }

  Future<bool> _mutate(
    Future<void> Function() action, {
    bool refreshMenu = false,
    bool refreshCommerce = false,
  }) async {
    state = state.copyWith(isMutating: true, clearError: true);
    try {
      await action();
      final snapshot = await _repo.fetchDashboard();
      state = state.copyWith(isMutating: false, snapshot: snapshot);
      if (refreshMenu) {
        _ref.invalidate(menuItemsProvider);
      }
      if (refreshCommerce) {
        await _ref.read(commerceControllerProvider.notifier).refreshAll();
      }
      return true;
    } catch (e) {
      state = state.copyWith(isMutating: false, errorMessage: _clean(e));
      return false;
    }
  }

  Future<bool> saveMenuItem({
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
  }) =>
      _mutate(
        () => _repo.saveMenuItem(
          id: id,
          name: name,
          mealType: mealType,
          isVeg: isVeg,
          servingQty: servingQty,
          calories: calories,
          proteinG: proteinG,
          carbsG: carbsG,
          fatG: fatG,
          price: price,
          imageUrl: imageUrl,
          isAvailable: isAvailable,
          sortOrder: sortOrder,
        ),
        refreshMenu: true,
      );

  Future<bool> _optimisticMutate(
    AdminDashboardSnapshot Function(AdminDashboardSnapshot current) optimistic,
    Future<void> Function() action, {
    bool refreshMenu = false,
    bool refreshCommerce = false,
  }) async {
    final previous = state.snapshot;
    state = state.copyWith(
      snapshot: optimistic(previous),
      clearError: true,
    );
    try {
      await action();
      if (refreshMenu) {
        _ref.invalidate(menuItemsProvider);
      }
      if (refreshCommerce) {
        await _ref.read(commerceControllerProvider.notifier).refreshAll();
      }
      return true;
    } catch (e) {
      state = state.copyWith(
        snapshot: previous,
        errorMessage: _clean(e),
      );
      return false;
    }
  }

  Future<bool> toggleMenuAvailability(String itemId, bool isAvailable) =>
      _optimisticMutate(
        (s) => s.copyWith(
          menuItems: s.menuItems
              .map((m) => m.id == itemId ? m.copyWith(isAvailable: isAvailable) : m)
              .toList(),
        ),
        () => _repo.toggleMenuAvailability(
          itemId: itemId,
          isAvailable: isAvailable,
        ),
        refreshMenu: true,
      );

  Future<bool> deleteMenuItem(String itemId) => _optimisticMutate(
        (s) => s.copyWith(
          menuItems: s.menuItems.where((m) => m.id != itemId).toList(),
        ),
        () => _repo.deleteMenuItem(itemId),
        refreshMenu: true,
      );

  Future<int?> generateDailyOrders(DateTime targetDate) async {
    state = state.copyWith(isMutating: true, clearError: true);
    try {
      final count = await _repo.generateDailyOrders(targetDate: targetDate);
      final snapshot = await _repo.fetchDashboard();
      state = state.copyWith(isMutating: false, snapshot: snapshot);
      await _ref.read(commerceControllerProvider.notifier).refreshAll();
      return count;
    } catch (e) {
      state = state.copyWith(isMutating: false, errorMessage: _clean(e));
      return null;
    }
  }

  Future<bool> updateOrderStatus(String orderId, MealOrderStatus status) =>
      _mutate(
        () => _repo.updateOrderStatus(orderId: orderId, status: status),
        refreshCommerce: true,
      );

  Future<bool> setSubscriptionStatus(
    String subscriptionId,
    SubscriptionStatus status,
  ) =>
      _mutate(
        () => _repo.setSubscriptionStatus(
          subscriptionId: subscriptionId,
          status: status,
        ),
        refreshCommerce: true,
      );

  Future<bool> adjustUserWallet({
    required String userId,
    required int amount,
    required String note,
  }) =>
      _mutate(
        () => _repo.adjustUserWallet(
          userId: userId,
          amount: amount,
          note: note,
        ),
        refreshCommerce: true,
      );

  Future<bool> approvePayment(String paymentId) => _mutate(
        () => _repo.approvePayment(paymentId),
        refreshCommerce: true,
      );

  Future<bool> setUserRole(String userId, UserRole role) => _mutate(
        () => _repo.setUserRole(userId: userId, role: role),
      );

  Future<bool> toggleUserActive(String userId, bool isActive) => _mutate(
        () => _repo.toggleUserActive(userId: userId, isActive: isActive),
      );

  Future<bool> addAdminPhone(String phone, {String note = ''}) => _mutate(
        () => _repo.addAdminPhone(phone: phone, note: note),
      );

  Future<bool> removeAdminPhone(String phone) => _mutate(
        () => _repo.removeAdminPhone(phone),
      );

  Future<bool> updateSettings({
    required int cutoffHours,
    required int minTopUp,
    required int maxTopUp,
    required String supportPhone,
  }) =>
      _mutate(
        () => _repo.updateSettings(
          cutoffHours: cutoffHours,
          minTopUp: minTopUp,
          maxTopUp: maxTopUp,
          supportPhone: supportPhone,
        ),
        refreshCommerce: true,
      );

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(clearError: true);
    }
  }

  String _clean(Object e) => e.toString().replaceFirst('Exception: ', '');
}

final adminControllerProvider =
    StateNotifierProvider<AdminController, AdminUiState>((ref) {
  return AdminController(ref);
});
