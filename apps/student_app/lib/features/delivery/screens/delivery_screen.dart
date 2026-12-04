import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_animations.dart';
import '../../../widgets/brand_widgets.dart';
import '../../admin/widgets/support_ticket_card.dart';
import '../../auth/providers/auth_controller.dart';

enum _DeliveryFilter { upcoming, dispatched, delivered, all }

class DeliveryScreen extends ConsumerStatefulWidget {
  const DeliveryScreen({super.key});

  @override
  ConsumerState<DeliveryScreen> createState() => _DeliveryScreenState();
}

class _DeliveryScreenState extends ConsumerState<DeliveryScreen> {
  _DeliveryFilter _filter = _DeliveryFilter.upcoming;
  bool _showTickets = false;
  bool _isLoading = true;
  String? _updatingOrderId;
  String? _error;
  List<AdminOrderView> _orders = const [];
  List<SupportTicket> _tickets = const [];

  @override
  void initState() {
    super.initState();
    Future.microtask(_loadOrders);
  }

  Future<void> _loadOrders() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final repo = ref.read(adminRepositoryProvider);
      final results = await Future.wait([
        repo.fetchDeliveryOrders(),
        repo.fetchSupportTickets().catchError((_) => const <SupportTicket>[]),
      ]);
      if (!mounted) return;
      setState(() {
        _orders = results[0] as List<AdminOrderView>;
        _tickets = results[1] as List<SupportTicket>;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _updateStatus(
    AdminOrderView view,
    MealOrderStatus nextStatus,
  ) async {
    setState(() => _updatingOrderId = view.order.id);
    try {
      await ref.read(adminRepositoryProvider).updateOrderStatus(
            orderId: view.order.id,
            status: nextStatus,
          );
      await _loadOrders();
      if (!mounted) return;
      final msg = switch (nextStatus) {
        MealOrderStatus.dispatched =>
          '${view.order.itemName} marked Dispatched.',
        MealOrderStatus.delivered =>
          'Delivered! ₹${view.order.total} deducted from ${view.userName}\'s wallet.',
        MealOrderStatus.cancelled => 'Marked as Not Delivered (₹0 deducted).',
        _ => 'Order updated.',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString().replaceFirst('Exception: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _updatingOrderId = null);
    }
  }

  Future<void> _confirmDeliveryDialog(AdminOrderView view) async {
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Delivery'),
        content: Text(
          'Has ${view.order.itemName} (₹${view.order.total}) been delivered to ${view.userName}?\n\nConfirming "Delivered" will deduct ₹${view.order.total} from their wallet.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop('not_delivered'),
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: const Text('Not Delivered'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop('delivered'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.textPrimary,
            ),
            child: const Text('Yes, Delivered'),
          ),
        ],
      ),
    );

    if (result == 'delivered') {
      await _updateStatus(view, MealOrderStatus.delivered);
    } else if (result == 'not_delivered') {
      await _updateStatus(view, MealOrderStatus.cancelled);
    }
  }

  List<AdminOrderView> get _filteredOrders {
    return switch (_filter) {
      _DeliveryFilter.upcoming => _orders
          .where((v) =>
              v.order.status == MealOrderStatus.scheduled ||
              v.order.status == MealOrderStatus.confirmed ||
              v.order.status == MealOrderStatus.dispatched)
          .toList(),
      _DeliveryFilter.dispatched => _orders
          .where((v) => v.order.status == MealOrderStatus.dispatched)
          .toList(),
      _DeliveryFilter.delivered => _orders
          .where((v) => v.order.status == MealOrderStatus.delivered)
          .toList(),
      _DeliveryFilter.all => _orders,
    };
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredOrders;
    final pendingCount = _orders
        .where((v) =>
            v.order.status == MealOrderStatus.scheduled ||
            v.order.status == MealOrderStatus.confirmed)
        .length;
    final dispatchedCount = _orders
        .where((v) => v.order.status == MealOrderStatus.dispatched)
        .length;
    final deliveredCount = _orders
        .where((v) => v.order.status == MealOrderStatus.delivered)
        .length;

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StitchTopBar(
              title: 'Delivery Partner',
              showBack: false,
              showHome: false,
              isRefreshing: _isLoading,
              onRefresh: _loadOrders,
              trailing: IconButton(
                tooltip: 'Sign Out',
                onPressed: () async {
                  await ref.read(authControllerProvider.notifier).signOut();
                  if (context.mounted) context.go(AppRoutes.login);
                },
                icon: const Icon(Icons.logout_rounded, size: 20),
                color: AppColors.textPrimary,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenPadding,
                10,
                AppSpacing.screenPadding,
                4,
              ),
              child: Row(
                children: [
                  _FilterChip(
                    label: 'Deliveries',
                    selected: !_showTickets,
                    onTap: () => setState(() => _showTickets = false),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label:
                        'Support Tickets (${_tickets.where((t) => t.status != SupportTicketStatus.resolved).length})',
                    selected: _showTickets,
                    onTap: () => setState(() => _showTickets = true),
                  ),
                ],
              ),
            ),
            if (_showTickets)
              Expanded(
                child: _tickets.isEmpty
                    ? Center(
                        child: Text(
                          'No customer support tickets yet.',
                          style: AppTheme.caption,
                        ),
                      )
                    : RefreshIndicator(
                        color: AppColors.primaryDark,
                        onRefresh: _loadOrders,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(AppSpacing.screenPadding),
                          itemCount: _tickets.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 10),
                          itemBuilder: (_, i) {
                            final ticket = _tickets[i];
                            return StaffSupportTicketCard(
                              ticket: ticket,
                              onSupportTap: () async {
                                final res = await showStaffTicketReplySheet(
                                  context,
                                  ticket: ticket,
                                );
                                if (res == null || !mounted) return;
                                final updated = await ref
                                    .read(adminRepositoryProvider)
                                    .updateSupportTicket(
                                      ticketId: ticket.id,
                                      status: res.status,
                                      staffReply: res.reply,
                                    );
                                if (!mounted) return;
                                setState(() {
                                  _tickets = _tickets
                                      .map((t) =>
                                          t.id == ticket.id ? updated : t)
                                      .toList();
                                });
                              },
                            );
                          },
                        ),
                      ),
              )
            else ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenPadding,
                12,
                AppSpacing.screenPadding,
                8,
              ),
              child: Row(
                children: [
                  _SummaryPill(
                    label: 'Upcoming',
                    count: pendingCount,
                    color: AppColors.primaryDark,
                  ),
                  const SizedBox(width: 8),
                  _SummaryPill(
                    label: 'Dispatched',
                    count: dispatchedCount,
                    color: AppColors.warning,
                  ),
                  const SizedBox(width: 8),
                  _SummaryPill(
                    label: 'Delivered',
                    count: deliveredCount,
                    color: AppColors.success,
                  ),
                ],
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.screenPadding,
                vertical: 4,
              ),
              child: Row(
                children: [
                  _FilterChip(
                    label: 'Upcoming & Today',
                    selected: _filter == _DeliveryFilter.upcoming,
                    onTap: () =>
                        setState(() => _filter = _DeliveryFilter.upcoming),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Dispatched',
                    selected: _filter == _DeliveryFilter.dispatched,
                    onTap: () =>
                        setState(() => _filter = _DeliveryFilter.dispatched),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'Delivered',
                    selected: _filter == _DeliveryFilter.delivered,
                    onTap: () =>
                        setState(() => _filter = _DeliveryFilter.delivered),
                  ),
                  const SizedBox(width: 8),
                  _FilterChip(
                    label: 'All',
                    selected: _filter == _DeliveryFilter.all,
                    onTap: () => setState(() => _filter = _DeliveryFilter.all),
                  ),
                ],
              ),
            ),
            Expanded(
              child: RefreshIndicator(
                color: AppColors.primaryDark,
                onRefresh: _loadOrders,
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : _error != null
                        ? ListView(
                            padding:
                                const EdgeInsets.all(AppSpacing.screenPadding),
                            children: [
                              const SizedBox(height: 40),
                              Text(
                                _error!,
                                textAlign: TextAlign.center,
                                style: AppTheme.body
                                    .copyWith(color: AppColors.error),
                              ),
                            ],
                          )
                        : filtered.isEmpty
                            ? ListView(
                                padding: const EdgeInsets.all(
                                    AppSpacing.screenPadding),
                                children: [
                                  const SizedBox(height: 60),
                                  const Icon(
                                    Icons.local_shipping_outlined,
                                    size: 48,
                                    color: AppColors.textSecondary,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'No orders in this list.',
                                    textAlign: TextAlign.center,
                                    style: AppTheme.body.copyWith(
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(
                                  AppSpacing.screenPadding,
                                ),
                                itemCount: filtered.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 12),
                                itemBuilder: (_, idx) {
                                  final view = filtered[idx];
                                  return FadeSlideIn(
                                    delay: Duration(
                                      milliseconds: (idx * 35).clamp(0, 210),
                                    ),
                                    child: _DeliveryOrderCard(
                                      view: view,
                                      isUpdating:
                                          _updatingOrderId == view.order.id,
                                      onDispatch: () => _updateStatus(
                                        view,
                                        MealOrderStatus.dispatched,
                                      ),
                                      onConfirmDelivered: () =>
                                          _confirmDeliveryDialog(view),
                                    ),
                                  );
                                },
                              ),
              ),
            ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SummaryPill extends StatelessWidget {
  const _SummaryPill({
    required this.label,
    required this.count,
    required this.color,
  });

  final String label;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Column(
          children: [
            Text(
              '$count',
              style: AppTheme.sectionHeading.copyWith(color: color),
            ),
            Text(
              label,
              style: AppTheme.caption.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FilterChip extends StatelessWidget {
  const _FilterChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => onTap(),
      selectedColor: AppColors.primary,
      backgroundColor: AppColors.cardSurface,
      labelStyle: AppTheme.caption.copyWith(
        color: AppColors.textPrimary,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
      ),
      side: const BorderSide(color: AppColors.border),
    );
  }
}

class _DeliveryOrderCard extends StatelessWidget {
  const _DeliveryOrderCard({
    required this.view,
    required this.isUpdating,
    required this.onDispatch,
    required this.onConfirmDelivered,
  });

  final AdminOrderView view;
  final bool isUpdating;
  final VoidCallback onDispatch;
  final VoidCallback onConfirmDelivered;

  String _fmtDate(DateTime d) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(d.year, d.month, d.day);
    if (target == today) return 'Today';
    if (target == today.add(const Duration(days: 1))) return 'Tomorrow';
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${d.day.toString().padLeft(2, '0')} ${months[d.month - 1]}';
  }

  String _fmtTime(DateTime d) {
    final local = d.toLocal();
    final hour12 = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final min = local.minute.toString().padLeft(2, '0');
    final period = local.hour >= 12 ? 'PM' : 'AM';
    return '$hour12:$min $period';
  }

  @override
  Widget build(BuildContext context) {
    final o = view.order;
    final (statusLabel, statusColor) = switch (o.status) {
      MealOrderStatus.scheduled => ('Scheduled', AppColors.primaryDark),
      MealOrderStatus.confirmed => ('Confirmed', AppColors.primaryDark),
      MealOrderStatus.dispatched => ('Dispatched', AppColors.warning),
      MealOrderStatus.delivered => ('Delivered', AppColors.success),
      MealOrderStatus.cancelled => ('Not Delivered', AppColors.error),
      MealOrderStatus.failed => ('Failed', AppColors.error),
    };

    final canDispatch = o.status == MealOrderStatus.scheduled ||
        o.status == MealOrderStatus.confirmed;
    final canDeliver = o.status == MealOrderStatus.confirmed ||
        o.status == MealOrderStatus.dispatched;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: const [
          BoxShadow(
            color: AppColors.cardShadow,
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              VegNonVegMark(isVeg: o.isVeg, size: 14),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${o.itemName} • ${o.mealType.displayName}',
                  style: AppTheme.cardTitle,
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  statusLabel,
                  style: AppTheme.caption.copyWith(
                    color: statusColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${view.userName} (${view.userPhone})',
            style: AppTheme.body.copyWith(fontWeight: FontWeight.w600),
          ),
          if (view.addressSummary != null) ...[
            const SizedBox(height: 2),
            Text(
              view.addressSummary!,
              style: AppTheme.caption,
            ),
          ],
          const SizedBox(height: 6),
          Text(
            '${_fmtDate(o.orderDate)} • ₹${o.total}',
            style: AppTheme.caption.copyWith(
              color: AppColors.primaryDark,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (o.confirmedAt != null ||
              o.dispatchedAt != null ||
              o.deliveredAt != null) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                if (o.confirmedAt != null)
                  _TimestampBadge(
                    label: 'Confirmed ${_fmtTime(o.confirmedAt!)}',
                  ),
                if (o.dispatchedAt != null)
                  _TimestampBadge(
                    label: 'Dispatched ${_fmtTime(o.dispatchedAt!)}',
                  ),
                if (o.deliveredAt != null)
                  _TimestampBadge(
                    label: 'Delivered ${_fmtTime(o.deliveredAt!)}',
                  ),
              ],
            ),
          ],
          if (canDispatch || canDeliver) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (canDispatch)
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: isUpdating ? null : onDispatch,
                      icon: const Icon(Icons.local_shipping_outlined, size: 17),
                      label: const Text('Order Dispatched'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.warning,
                        side: const BorderSide(color: AppColors.warning),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
                if (canDispatch && canDeliver) const SizedBox(width: 8),
                if (canDeliver)
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: isUpdating ? null : onConfirmDelivered,
                      icon: isUpdating
                          ? const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.check_circle_outline, size: 17),
                      label: const Text('Delivered'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.textPrimary,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _TimestampBadge extends StatelessWidget {
  const _TimestampBadge({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.border),
      ),
      child: Text(
        label,
        style: AppTheme.caption.copyWith(fontSize: 11),
      ),
    );
  }
}
