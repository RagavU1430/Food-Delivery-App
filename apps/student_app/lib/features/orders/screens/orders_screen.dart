import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_buttons.dart';
import '../../../widgets/brand_widgets.dart';
import '../../wallet/providers/commerce_controller.dart';
import '../widgets/cancel_order_sheet.dart';

enum _OrderFilter {
  today('Today'),
  upcoming('Upcoming'),
  completed('Completed'),
  cancelled('Cancelled'),
  failed('Failed');

  const _OrderFilter(this.label);
  final String label;
}

/// Orders & Subscription Management Screen:
/// - Independent Breakfast, Lunch, Dinner subscriptions (Resume / Cancel)
/// - Order filters: Today, Upcoming, Completed, Cancelled, Failed
/// - Individual daily cancellation before cutoff with no charge
/// - Dispatched / delivered timestamps and 3-step delivery tracker
/// - Recharge prompt on failed orders
class OrdersScreen extends ConsumerStatefulWidget {
  const OrdersScreen({super.key});

  @override
  ConsumerState<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends ConsumerState<OrdersScreen> {
  _OrderFilter _filter = _OrderFilter.today;

  DateTime _dayOnly(DateTime d) => DateTime(d.year, d.month, d.day);

  List<MealOrder> _filterOrders(
    List<MealOrder> orders,
    List<MealSubscription> subscriptions,
  ) {
    final today = _dayOnly(DateTime.now());
    final subscribedMealTypes = subscriptions
        .where((sub) => sub.status != SubscriptionStatus.cancelled)
        .map((sub) => sub.mealType)
        .toSet();
    return orders.where((o) {
      final d = _dayOnly(o.orderDate);
      if (!subscribedMealTypes.contains(o.mealType)) return false;
      return switch (_filter) {
        _OrderFilter.today => d == today,
        _OrderFilter.upcoming =>
          d.isAfter(today) &&
              (o.status == MealOrderStatus.scheduled ||
                  o.status == MealOrderStatus.confirmed),
        _OrderFilter.completed =>
          o.status == MealOrderStatus.confirmed ||
              o.status == MealOrderStatus.delivered,
        _OrderFilter.cancelled => o.status == MealOrderStatus.cancelled,
        _OrderFilter.failed => o.status == MealOrderStatus.failed,
      };
    }).toList();
  }

  Future<void> _confirmCancelSubscription(MealSubscription sub) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: AppColors.cardSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Cancel ${sub.mealType.displayName} Subscription?',
          style: AppTheme.sectionHeading,
        ),
        content: Text(
          'No new daily orders will be generated for ${sub.mealType.displayName.toLowerCase()}. Completed orders and past wallet transactions will not be altered.',
          style: AppTheme.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(false),
            child: const Text('Keep Plan'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: AppColors.cardSurface,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.of(dlgCtx).pop(true),
            child: const Text('Cancel Plan'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref
          .read(commerceControllerProvider.notifier)
          .cancelSubscription(sub.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final commerce = ref.watch(commerceControllerProvider);
    final visibleSubscriptions = commerce.subscriptions
        .where((sub) => sub.status != SubscriptionStatus.cancelled)
        .toList();
    final filteredOrders = _filterOrders(
      commerce.orders,
      visibleSubscriptions,
    );
    final activeTomorrowSubs = commerce.activeTomorrowSubscriptions;
    final tomorrowSavings =
        activeTomorrowSubs.fold<int>(0, (s, e) => s + e.dailyPrice);

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StitchTopBar(
            title: 'Orders & Plans',
            isRefreshing: commerce.isLoading,
            onBack: () => popShellTab(ref),
            onRefresh: () =>
                ref.read(commerceControllerProvider.notifier).refreshAll(),
            onHome: () => goHomeShellTab(ref),
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.primaryDark,
              backgroundColor: AppColors.cardSurface,
              onRefresh: () =>
                  ref.read(commerceControllerProvider.notifier).refreshAll(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screenPadding,
                  12,
                  AppSpacing.screenPadding,
                  28,
                ),
                children: [
                  if (activeTomorrowSubs.isNotEmpty) ...[
                    _SkipTomorrowBanner(
                      savings: tomorrowSavings,
                      onTap: () => showCancelTomorrowMealsSheet(context, ref),
                    ),
                    const SizedBox(height: 16),
                  ],
                  _SubscriptionManagementCard(
                    commerce: commerce,
                    subscriptions: visibleSubscriptions,
                    onResume: (sub) => ref
                        .read(commerceControllerProvider.notifier)
                        .resumeSubscription(sub.id),
                    onCancel: _confirmCancelSubscription,
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.receipt_long_rounded,
                            size: 18,
                            color: AppColors.textSecondary,
                          ),
                          const SizedBox(width: 6),
                          Text('Meal Orders', style: AppTheme.sectionHeading),
                        ],
                      ),
                      Text(
                        '${filteredOrders.length} shown',
                        style: AppTheme.labelSmall.copyWith(
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: _OrderFilter.values.map((f) {
                        final selected = _filter == f;
                        return Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: InkWell(
                            onTap: () => setState(() => _filter = f),
                            borderRadius: BorderRadius.circular(12),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 9,
                              ),
                              decoration: BoxDecoration(
                                color: selected
                                    ? AppColors.primary
                                    : AppColors.surfaceContainer,
                                borderRadius: BorderRadius.circular(12),
                                boxShadow: selected
                                    ? const [
                                        BoxShadow(
                                          color: AppColors.cardShadow,
                                          blurRadius: 6,
                                          offset: Offset(0, 2),
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (selected) ...[
                                    Container(
                                      width: 6,
                                      height: 6,
                                      decoration: const BoxDecoration(
                                        color: AppColors.textPrimary,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  Text(
                                    f.label,
                                    style: AppTheme.body.copyWith(
                                      fontSize: 13,
                                      fontWeight: selected
                                          ? FontWeight.w600
                                          : FontWeight.w500,
                                      color: selected
                                          ? AppColors.textPrimary
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (filteredOrders.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(24),
                      decoration: BoxDecoration(
                        color: AppColors.cardSurface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.border.withValues(alpha: 0.6),
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: AppColors.cardShadow,
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Column(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: AppColors.primaryFixed
                                  .withValues(alpha: 0.45),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(
                              Icons.receipt_long_rounded,
                              size: 26,
                              color: AppColors.primaryDark,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No ${_filter.label.toLowerCase()} orders',
                            style: AppTheme.cardTitle,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Activate a meal subscription on Home to automatically generate daily orders.',
                            style: AppTheme.caption,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 14),
                          SecondaryButton(
                            label: 'Browse today\'s menu',
                            icon: Icons.restaurant_menu_rounded,
                            fullWidth: false,
                            onPressed: () => goHomeShellTab(ref),
                          ),
                        ],
                      ),
                    )
                  else
                    ...filteredOrders.map(
                      (order) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: _MealOrderCard(
                          order: order,
                          canCancel: order.canCancelAt(
                            DateTime.now(),
                            commerce.settings,
                          ),
                          cutoffHours: commerce.settings.cutoffHours,
                          onCancelTap: () =>
                              showCancelOrderSheet(context, ref, order: order),
                          onRechargeTap: () => selectShellTab(ref, 2),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SkipTomorrowBanner extends StatelessWidget {
  const _SkipTomorrowBanner({
    required this.savings,
    required this.onTap,
  });

  final int savings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.cardSurface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.border.withValues(alpha: 0.65)),
          boxShadow: const [
            BoxShadow(
              color: AppColors.cardShadow,
              blurRadius: 10,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.primaryFixed.withValues(alpha: 0.45),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(
                Icons.event_busy_rounded,
                size: 22,
                color: AppColors.primaryDark,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Skip Tomorrow\'s Food',
                          style: AppTheme.cardTitle.copyWith(fontSize: 15),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color:
                              AppColors.successLight.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          '+₹$savings Wallet',
                          style: AppTheme.labelSmall.copyWith(
                            color: AppColors.success,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Cancel before cut-off & keep ₹$savings in wallet',
                    style: AppTheme.caption,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: onTap,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.textPrimary,
                elevation: 0,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                minimumSize: const Size(0, 36),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                'Cancel Food',
                style: AppTheme.labelSmall.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SubscriptionManagementCard extends StatelessWidget {
  const _SubscriptionManagementCard({
    required this.commerce,
    required this.subscriptions,
    required this.onResume,
    required this.onCancel,
  });

  final CommerceState commerce;
  final List<MealSubscription> subscriptions;
  final ValueChanged<MealSubscription> onResume;
  final ValueChanged<MealSubscription> onCancel;

  String _fmtDate(DateTime d) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${d.day} ${months[d.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.55)),
        boxShadow: const [
          BoxShadow(
            color: AppColors.cardShadow,
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: AppColors.primaryFixed.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.card_membership_rounded,
                      size: 18,
                      color: AppColors.primaryDark,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text('My Subscriptions', style: AppTheme.cardTitle),
                ],
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.primaryFixed.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  'Wallet: ₹${commerce.summary.balance}',
                  style: AppTheme.labelSmall.copyWith(
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (subscriptions.isEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'You have no active meal subscriptions. Choose a meal on Home to start daily delivery.',
                style: AppTheme.caption,
              ),
            )
          else
            ...subscriptions.map((sub) {
              final mealType = sub.mealType;
              final status = sub.status;
              final (badgeText, badgeColor, badgeBg) = switch (status) {
                SubscriptionStatus.active => (
                    'ACTIVE',
                    AppColors.success,
                    AppColors.successLight.withValues(alpha: 0.2),
                  ),
                SubscriptionStatus.paused => (
                    'PAUSED',
                    AppColors.warning,
                    AppColors.primaryFixed.withValues(alpha: 0.55),
                  ),
                SubscriptionStatus.cancelled => (
                    'CANCELLED',
                    AppColors.textSecondary,
                    AppColors.surfaceContainer,
                  ),
              };

              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${mealType.displayName} • ₹${sub.dailyPrice}/day',
                            style: AppTheme.body.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            badgeText,
                            style: AppTheme.labelSmall.copyWith(
                              color: badgeColor,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${sub.itemName} • Start: ${_fmtDate(sub.startDate)}'
                      '${sub.endDate != null ? ' • End: ${_fmtDate(sub.endDate!)}' : ' • Ongoing'}',
                      style: AppTheme.caption,
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (sub.status == SubscriptionStatus.paused)
                          _ActionChipButton(
                            label: 'Resume',
                            color: AppColors.success,
                            onTap: () => onResume(sub),
                          ),
                        _ActionChipButton(
                          label: 'Cancel Plan',
                          color: AppColors.error,
                          onTap: () => onCancel(sub),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _ActionChipButton extends StatelessWidget {
  const _ActionChipButton({
    required this.label,
    required this.color,
    required this.onTap,
  });

  final String label;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppColors.cardSurface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Text(
          label,
          style: AppTheme.labelSmall.copyWith(color: color),
        ),
      ),
    );
  }
}

class _MealOrderCard extends StatelessWidget {
  const _MealOrderCard({
    required this.order,
    required this.canCancel,
    required this.cutoffHours,
    required this.onCancelTap,
    required this.onRechargeTap,
  });

  final MealOrder order;
  final bool canCancel;
  final int cutoffHours;
  final VoidCallback onCancelTap;
  final VoidCallback onRechargeTap;

  String _fmtDate(DateTime d) {
    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
    ];
    return '${d.day} ${months[d.month - 1]} ${d.year}';
  }

  String _fmtTime(DateTime d) {
    final local = d.toLocal();
    final hour = local.hour % 12 == 0 ? 12 : local.hour % 12;
    final min = local.minute.toString().padLeft(2, '0');
    final ampm = local.hour >= 12 ? 'PM' : 'AM';
    return '$hour:$min $ampm';
  }

  @override
  Widget build(BuildContext context) {
    final (chipLabel, chipColor, chipBg) = switch (order.status) {
      MealOrderStatus.scheduled => (
          'Scheduled',
          AppColors.primaryDark,
          AppColors.primaryFixed.withValues(alpha: 0.45),
        ),
      MealOrderStatus.confirmed => (
          'Confirmed',
          AppColors.success,
          AppColors.successLight.withValues(alpha: 0.18),
        ),
      MealOrderStatus.dispatched => (
          'On the Way',
          AppColors.primaryDark,
          AppColors.primaryFixed.withValues(alpha: 0.65),
        ),
      MealOrderStatus.delivered => (
          'Delivered',
          AppColors.success,
          AppColors.successLight.withValues(alpha: 0.18),
        ),
      MealOrderStatus.cancelled => (
          'Cancelled',
          AppColors.error,
          AppColors.errorContainer.withValues(alpha: 0.7),
        ),
      MealOrderStatus.failed => (
          'Failed',
          AppColors.error,
          AppColors.errorContainer.withValues(alpha: 0.7),
        ),
    };

    final showTracker = order.status == MealOrderStatus.confirmed ||
        order.status == MealOrderStatus.dispatched;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.5)),
        boxShadow: const [
          BoxShadow(
            color: AppColors.cardShadow,
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              VegNonVegMark(isVeg: order.isVeg),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${order.mealType.displayName} • ${order.itemName}',
                  style: AppTheme.cardTitle,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: chipBg,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (order.status == MealOrderStatus.delivered) ...[
                      Icon(
                        Icons.check_circle_rounded,
                        size: 13,
                        color: chipColor,
                      ),
                      const SizedBox(width: 4),
                    ] else if (order.status == MealOrderStatus.dispatched) ...[
                      Container(
                        width: 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: chipColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 5),
                    ],
                    Text(
                      chipLabel,
                      style: AppTheme.labelSmall.copyWith(color: chipColor),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.calendar_today_rounded,
                      size: 15,
                      color: AppColors.textSecondary,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${_fmtDate(order.orderDate)}${order.quantity > 1 ? ' • Qty ${order.quantity}' : ''}',
                      style: AppTheme.caption.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                Text('₹${order.total}', style: AppTheme.cardTitle),
              ],
            ),
          ),
          if (showTracker) ...[
            const SizedBox(height: 12),
            _DeliveryStepTracker(status: order.status),
          ],
          if (order.dispatchedAt != null ||
              order.deliveredAt != null ||
              (order.confirmedAt != null &&
                  order.status == MealOrderStatus.confirmed)) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                if (order.confirmedAt != null &&
                    order.dispatchedAt == null &&
                    order.deliveredAt == null)
                  _TimestampPill(
                    icon: Icons.verified_outlined,
                    label: 'Confirmed at ${_fmtTime(order.confirmedAt!)}',
                    color: AppColors.textSecondary,
                  ),
                if (order.dispatchedAt != null)
                  _TimestampPill(
                    icon: Icons.moped_rounded,
                    label: 'Dispatched at ${_fmtTime(order.dispatchedAt!)}',
                    color: AppColors.primaryDark,
                  ),
                if (order.deliveredAt != null)
                  _TimestampPill(
                    icon: Icons.check_circle_outline_rounded,
                    label: 'Delivered at ${_fmtTime(order.deliveredAt!)}',
                    color: AppColors.success,
                  ),
              ],
            ),
          ],
          if (order.cancelReason != null) ...[
            const SizedBox(height: 8),
            Text(
              'Cancelled: ${order.cancelReason}'
              '${order.cancelledAt != null ? ' • ${_fmtTime(order.cancelledAt!)}' : ''}',
              style: AppTheme.caption,
            ),
          ],
          if (order.failureReason != null) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    order.failureReason!,
                    style: AppTheme.caption.copyWith(color: AppColors.error),
                  ),
                ),
                TextButton(
                  onPressed: onRechargeTap,
                  child: const Text('Recharge Wallet'),
                ),
              ],
            ),
          ],
          if (order.status == MealOrderStatus.scheduled ||
              order.status == MealOrderStatus.confirmed) ...[
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    canCancel
                        ? 'Cancel free before ${cutoffHours}h cutoff'
                        : 'Cutoff passed (${cutoffHours}h before meal)',
                    style: AppTheme.caption,
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  height: 34,
                  child: OutlinedButton(
                    onPressed: canCancel ? onCancelTap : null,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      side: BorderSide(
                        color: canCancel
                            ? AppColors.error.withValues(alpha: 0.5)
                            : AppColors.border,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                    ),
                    child: Text(
                      'Cancel ${order.mealType.displayName}',
                      style: AppTheme.labelSmall.copyWith(
                        color: canCancel
                            ? AppColors.error
                            : AppColors.textSecondary,
                      ),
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

class _DeliveryStepTracker extends StatelessWidget {
  const _DeliveryStepTracker({required this.status});

  final MealOrderStatus status;

  @override
  Widget build(BuildContext context) {
    final isDispatched = status == MealOrderStatus.dispatched;

    return Row(
      children: [
        const _TrackerStep(
          icon: Icons.check_rounded,
          label: 'Confirmed',
          active: true,
          highlight: false,
        ),
        Expanded(
          child: Container(
            height: 3,
            margin: const EdgeInsets.only(bottom: 16),
            color: AppColors.primary,
          ),
        ),
        _TrackerStep(
          icon: Icons.soup_kitchen_rounded,
          label: 'Kitchen',
          active: true,
          highlight: !isDispatched,
        ),
        Expanded(
          child: Container(
            height: 3,
            margin: const EdgeInsets.only(bottom: 16),
            color: isDispatched ? AppColors.primary : AppColors.surfaceContainer,
          ),
        ),
        _TrackerStep(
          icon: Icons.sports_motorsports_rounded,
          label: 'On the Way',
          active: isDispatched,
          highlight: isDispatched,
        ),
      ],
    );
  }
}

class _TrackerStep extends StatelessWidget {
  const _TrackerStep({
    required this.icon,
    required this.label,
    required this.active,
    required this.highlight,
  });

  final IconData icon;
  final String label;
  final bool active;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: active ? AppColors.primary : AppColors.surfaceContainer,
            shape: BoxShape.circle,
            boxShadow: highlight
                ? [
                    BoxShadow(
                      color: AppColors.primaryFixed.withValues(alpha: 0.9),
                      blurRadius: 0,
                      spreadRadius: 3,
                    ),
                  ]
                : null,
          ),
          child: Icon(
            icon,
            size: 14,
            color: active ? AppColors.textPrimary : AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: AppTheme.labelSmall.copyWith(
            fontSize: 10,
            color: highlight ? AppColors.primaryDark : AppColors.textSecondary,
            fontWeight: highlight ? FontWeight.w700 : FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _TimestampPill extends StatelessWidget {
  const _TimestampPill({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Text(
          label,
          style: AppTheme.caption.copyWith(
            color: color,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
  }
}
