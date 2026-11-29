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
/// - Independent Breakfast, Lunch, Dinner subscriptions (Activate / Pause / Resume / Cancel)
/// - Order filters: Today, Upcoming, Completed, Cancelled, Failed
/// - Individual daily cancellation before cutoff with no charge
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
                padding: const EdgeInsets.all(AppSpacing.screenPadding),
                children: [
                  if (activeTomorrowSubs.isNotEmpty) ...[
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceAlt,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.cardRadius),
                        border: Border.all(color: AppColors.primary),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: const BoxDecoration(
                              color: AppColors.primaryTint,
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.event_busy_rounded,
                              size: 20,
                              color: AppColors.primaryDark,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Skip Tomorrow\'s Food',
                                  style: AppTheme.body.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'Cancel before cut-off & keep ₹${activeTomorrowSubs.fold<int>(0, (s, e) => s + e.dailyPrice)} in wallet',
                                  style: AppTheme.caption,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            onPressed: () =>
                                showCancelTomorrowMealsSheet(context, ref),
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
                    const SizedBox(height: 12),
                  ],
                  // Subscription Management Section
                  _SubscriptionManagementCard(
                    commerce: commerce,
                    subscriptions: visibleSubscriptions,
                    onPause: (sub) => ref
                        .read(commerceControllerProvider.notifier)
                        .pauseSubscription(sub.id),
                    onResume: (sub) => ref
                        .read(commerceControllerProvider.notifier)
                        .resumeSubscription(sub.id),
                    onCancel: _confirmCancelSubscription,
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text('Meal Orders', style: AppTheme.sectionHeading),
                  const SizedBox(height: 10),
                  ShaderMask(
                    blendMode: BlendMode.dstIn,
                    shaderCallback: (bounds) => const LinearGradient(
                      begin: Alignment.centerLeft,
                      end: Alignment.centerRight,
                      colors: [
                        Colors.transparent,
                        Colors.black,
                        Colors.black,
                        Colors.transparent,
                      ],
                      stops: [0, 0.05, 0.88, 1],
                    ).createShader(bounds),
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: _OrderFilter.values.map((f) {
                          final selected = _filter == f;
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: InkWell(
                              onTap: () => setState(() => _filter = f),
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.cardRadius),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? AppColors.primary
                                      : AppColors.surfaceContainer,
                                  borderRadius: BorderRadius.circular(
                                    AppSpacing.cardRadius,
                                  ),
                                ),
                                child: Text(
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
                              ),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
            const SizedBox(height: 12),
            if (filteredOrders.isEmpty)
              Container(
                padding: const EdgeInsets.all(AppSpacing.md),
                decoration: BoxDecoration(
                  color: AppColors.cardSurface,
                  borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  children: [
                    const Icon(
                      Icons.receipt_long_rounded,
                      size: 32,
                      color: AppColors.primaryDark,
                    ),
                    const SizedBox(height: 8),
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
                    const SizedBox(height: 12),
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

class _SubscriptionManagementCard extends StatelessWidget {
  const _SubscriptionManagementCard({
    required this.commerce,
    required this.subscriptions,
    required this.onPause,
    required this.onResume,
    required this.onCancel,
  });

  final CommerceState commerce;
  final List<MealSubscription> subscriptions;
  final ValueChanged<MealSubscription> onPause;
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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('My Subscriptions', style: AppTheme.cardTitle),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.primaryTint,
                  borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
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
          const SizedBox(height: 10),
          if (subscriptions.isEmpty)
            Text(
              'You have no active meal subscriptions. Choose a meal on Home to start daily delivery.',
              style: AppTheme.caption,
            )
          else
            ...subscriptions.map((sub) {
            final mealType = sub.mealType;
            final status = sub.status;
            final (badgeText, badgeColor) = switch (status) {
              SubscriptionStatus.active => ('Active', AppColors.success),
              SubscriptionStatus.paused => ('Paused', AppColors.warning),
              SubscriptionStatus.cancelled =>
                ('Cancelled', AppColors.textSecondary),
              null => ('Inactive', AppColors.textSecondary),
            };

            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${mealType.displayName} • ₹${sub.dailyPrice}/day',
                        style: AppTheme.body.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: badgeColor.withValues(alpha: 0.14),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.chipRadius),
                        ),
                        child: Text(
                          badgeText,
                          style: AppTheme.labelSmall.copyWith(color: badgeColor),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    '${sub.itemName} • Start: ${_fmtDate(sub.startDate)}'
                    '${sub.endDate != null ? ' • End: ${_fmtDate(sub.endDate!)}' : ' • Ongoing'}',
                    style: AppTheme.caption,
                  ),
                  const SizedBox(height: 8),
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
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.cardSurface,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.45)),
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

  @override
  Widget build(BuildContext context) {
    final (chipLabel, chipColor) = switch (order.status) {
      MealOrderStatus.scheduled => ('Scheduled', AppColors.primaryDark),
      MealOrderStatus.confirmed => ('Confirmed', AppColors.success),
      MealOrderStatus.dispatched => ('Dispatched', AppColors.warning),
      MealOrderStatus.delivered => ('Delivered', AppColors.success),
      MealOrderStatus.cancelled => ('Cancelled', AppColors.error),
      MealOrderStatus.failed => ('Failed', AppColors.error),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        border: Border.all(color: AppColors.border),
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
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: chipColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
                ),
                child: Text(
                  chipLabel,
                  style: AppTheme.labelSmall.copyWith(color: chipColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  _fmtDate(order.orderDate),
                  style: AppTheme.caption.copyWith(color: AppColors.textPrimary),
                ),
                Text('₹${order.total}', style: AppTheme.cardTitle),
              ],
            ),
          ),
          if (order.cancelReason != null) ...[
            const SizedBox(height: 6),
            Text('Cancelled: ${order.cancelReason}', style: AppTheme.caption),
          ],
          if (order.failureReason != null) ...[
            const SizedBox(height: 6),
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
                Text(
                  canCancel
                      ? 'Cancel free before ${cutoffHours}h cutoff'
                      : 'Cutoff passed (${cutoffHours}h before meal)',
                  style: AppTheme.caption,
                ),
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
                        borderRadius:
                            BorderRadius.circular(AppSpacing.buttonRadius),
                      ),
                    ),
                    child: Text('Cancel ${order.mealType.displayName}'),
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
