import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_buttons.dart';
import '../../wallet/providers/commerce_controller.dart';

Future<void> showCancelOrderSheet(
  BuildContext context,
  WidgetRef ref, {
  required MealOrder order,
}) async {
  var selectedReason = 'Going out';
  const reasons = [
    ('Going out', 'Going out / Eating with friends', Icons.flight_takeoff_rounded),
    ('Unwell', 'Unwell / Fasting', Icons.healing_outlined),
    ('Other', 'Other plans', Icons.more_horiz_rounded),
  ];

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.cardSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          final isMutating = ref.watch(commerceControllerProvider).isMutating;
          final wasConfirmed = order.status == MealOrderStatus.confirmed;

          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenPadding,
                12,
                AppSpacing.screenPadding,
                AppSpacing.sm,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Cancel ${order.mealType.displayName}?',
                          style: AppTheme.sectionHeading,
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () => Navigator.of(ctx).pop(),
                      ),
                    ],
                  ),
                  Text(
                    '${order.itemName} • ${_formatDate(order.orderDate)} • ₹${order.total}',
                    style: AppTheme.caption,
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryTint,
                      borderRadius: BorderRadius.circular(10),
                      border: const Border(
                        left: BorderSide(color: AppColors.primary, width: 4),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.timer_outlined,
                          size: 18,
                          color: AppColors.primaryDark,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            wasConfirmed
                                ? 'Cancelling only this meal will refund ₹${order.total} back to your wallet. Your ${order.mealType.displayName.toLowerCase()} subscription stays active.'
                                : 'Only this day\'s ${order.mealType.displayName.toLowerCase()} is cancelled with ₹0 wallet deduction. Your subscription stays active.',
                            style: AppTheme.caption.copyWith(
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('OPTIONAL REASON', style: AppTheme.labelSmall),
                  const SizedBox(height: 8),
                  ...reasons.map((entry) {
                    final (code, label, icon) = entry;
                    final selected = selectedReason == code;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InkWell(
                        onTap: () => setSheetState(() => selectedReason = code),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 11,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.primaryTint
                                : AppColors.surfaceAlt,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected
                                  ? AppColors.primary
                                  : AppColors.border,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                icon,
                                size: 18,
                                color: selected
                                    ? AppColors.primaryDark
                                    : AppColors.textSecondary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  label,
                                  style: AppTheme.body.copyWith(
                                    fontWeight: selected
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ),
                              Icon(
                                selected
                                    ? Icons.radio_button_checked_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                size: 18,
                                color: selected
                                    ? AppColors.primaryDark
                                    : AppColors.textSecondary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  PrimaryButton(
                    label: 'Confirm Cancellation',
                    icon: Icons.check_circle_outline_rounded,
                    isLoading: isMutating,
                    onPressed: () async {
                      final ok = await ref
                          .read(commerceControllerProvider.notifier)
                          .cancelOrder(
                            orderId: order.id,
                            reason: selectedReason,
                          );
                      if (!ctx.mounted) return;
                      Navigator.of(ctx).pop();
                      if (context.mounted) {
                        final err =
                            ref.read(commerceControllerProvider).errorMessage;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              ok
                                  ? '${order.mealType.displayName} cancelled with no charge.'
                                  : (err ?? 'Could not cancel this meal.'),
                            ),
                          ),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 8),
                  SecondaryButton(
                    label: 'Keep My Meal',
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

String _formatDate(DateTime d) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  return '${d.day} ${months[d.month - 1]}';
}

/// Stitch-designed modal bottom sheet allowing students to cancel one or more
/// meals for tomorrow before the kitchen cut-off.
Future<void> showCancelTomorrowMealsSheet(
  BuildContext context,
  WidgetRef ref, {
  MealType? initialMeal,
}) async {
  final commerce = ref.read(commerceControllerProvider);
  final availableSubs = commerce.activeTomorrowSubscriptions;
  if (availableSubs.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No active tomorrow meals left to cancel.'),
        ),
      );
    }
    return;
  }

  final now = DateTime.now();
  final tomorrow = DateTime(now.year, now.month, now.day)
      .add(const Duration(days: 1));
  final selectedMeals = <MealType>{
    if (initialMeal != null &&
        availableSubs.any((s) => s.mealType == initialMeal))
      initialMeal
    else
      availableSubs.first.mealType,
  };
  var selectedReason = 'Out of station';
  const reasons = [
    ('Out of station', 'Out of station', Icons.flight_takeoff_rounded),
    ('Eating outside', 'Eating outside', Icons.restaurant_outlined),
    ('Fasting / Health', 'Fasting / Not feeling well', Icons.healing_outlined),
    ('Other plans', 'Other personal plans', Icons.more_horiz_rounded),
  ];

  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.cardSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (ctx, setSheetState) {
          final currentCommerce = ref.watch(commerceControllerProvider);
          final isMutating = currentCommerce.isMutating;
          final savedAmount = availableSubs
              .where((s) => selectedMeals.contains(s.mealType))
              .fold<int>(0, (sum, s) => sum + s.dailyPrice);

          return SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenPadding,
                12,
                AppSpacing.screenPadding,
                AppSpacing.md,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.border,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Cancel Tomorrow\'s Food',
                              style: AppTheme.sectionHeading,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Skip meals for Tomorrow, ${_formatDate(tomorrow)}',
                              style: AppTheme.caption,
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.success.withValues(alpha: 0.12),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.chipRadius),
                        ),
                        child: Text(
                          savedAmount > 0
                              ? '+₹$savedAmount saved'
                              : '₹0 saved',
                          style: AppTheme.caption.copyWith(
                            color: AppColors.success,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryTint,
                      borderRadius: BorderRadius.circular(12),
                      border: const Border(
                        left: BorderSide(color: AppColors.primary, width: 4),
                      ),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.timer_outlined,
                          size: 18,
                          color: AppColors.primaryDark,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Cut-off notice: Skip before ${currentCommerce.settings.cutoffHours} hours prior to the meal slot so your wallet isn\'t charged.',
                            style: AppTheme.caption.copyWith(
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('SELECT MEALS TO CANCEL', style: AppTheme.labelSmall),
                  const SizedBox(height: 8),
                  Row(
                    children: MealType.values.map((mealType) {
                      final sub = currentCommerce.subscriptionFor(mealType);
                      final isSubscribed =
                          sub != null && sub.status == SubscriptionStatus.active;
                      final alreadyCancelled =
                          currentCommerce.tomorrowCancelledFor(mealType) != null;
                      final isSelectable = isSubscribed && !alreadyCancelled;
                      final isSelected = selectedMeals.contains(mealType);

                      return Expanded(
                        child: Padding(
                          padding: EdgeInsets.only(
                            right: mealType == MealType.dinner ? 0 : 8,
                          ),
                          child: InkWell(
                            onTap: !isSelectable
                                ? null
                                : () {
                                    setSheetState(() {
                                      if (isSelected) {
                                        selectedMeals.remove(mealType);
                                      } else {
                                        selectedMeals.add(mealType);
                                      }
                                    });
                                  },
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                vertical: 10,
                                horizontal: 8,
                              ),
                              decoration: BoxDecoration(
                                color: !isSelectable
                                    ? AppColors.surfaceAlt
                                    : isSelected
                                        ? AppColors.primaryTint
                                        : AppColors.cardSurface,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: !isSelectable
                                      ? AppColors.border
                                      : isSelected
                                          ? AppColors.primary
                                          : AppColors.border,
                                  width: isSelected ? 1.5 : 1,
                                ),
                              ),
                              child: Column(
                                children: [
                                  Icon(
                                    alreadyCancelled
                                        ? Icons.event_busy_rounded
                                        : isSelected
                                            ? Icons.check_box_rounded
                                            : Icons.check_box_outline_blank_rounded,
                                    size: 20,
                                    color: !isSelectable
                                        ? AppColors.textSecondary
                                        : isSelected
                                            ? AppColors.primaryDark
                                            : AppColors.textSecondary,
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    mealType.displayName,
                                    style: AppTheme.caption.copyWith(
                                      color: !isSelectable
                                          ? AppColors.textSecondary
                                          : AppColors.textPrimary,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    alreadyCancelled
                                        ? 'Skipped'
                                        : isSubscribed
                                            ? '₹${sub.dailyPrice}'
                                            : 'Not active',
                                    style: AppTheme.labelSmall.copyWith(
                                      color: alreadyCancelled
                                          ? AppColors.warning
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 14),
                  Text('REASON FOR SKIPPING', style: AppTheme.labelSmall),
                  const SizedBox(height: 8),
                  ...reasons.map((entry) {
                    final (code, label, icon) = entry;
                    final selected = selectedReason == code;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: InkWell(
                        onTap: () => setSheetState(() => selectedReason = code),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.primaryTint
                                : AppColors.surfaceAlt,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: selected
                                  ? AppColors.primary
                                  : AppColors.border,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                icon,
                                size: 18,
                                color: selected
                                    ? AppColors.primaryDark
                                    : AppColors.textSecondary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  label,
                                  style: AppTheme.body.copyWith(
                                    fontWeight: selected
                                        ? FontWeight.w600
                                        : FontWeight.w400,
                                  ),
                                ),
                              ),
                              Icon(
                                selected
                                    ? Icons.radio_button_checked_rounded
                                    : Icons.radio_button_unchecked_rounded,
                                size: 18,
                                color: selected
                                    ? AppColors.primaryDark
                                    : AppColors.textSecondary,
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 8),
                  PrimaryButton(
                    label: selectedMeals.isEmpty
                        ? 'Select at least 1 meal'
                        : 'Confirm Cancellation (Save ₹$savedAmount)',
                    icon: Icons.check_circle_outline_rounded,
                    isLoading: isMutating,
                    onPressed: selectedMeals.isEmpty
                        ? null
                        : () async {
                            final ok = await ref
                                .read(commerceControllerProvider.notifier)
                                .cancelTomorrowMeals(
                                  mealTypes: selectedMeals.toList(),
                                  targetDate: tomorrow,
                                  reason: selectedReason,
                                );
                            if (!ctx.mounted) return;
                            Navigator.of(ctx).pop();
                            if (context.mounted) {
                              final err = ref
                                  .read(commerceControllerProvider)
                                  .errorMessage;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(
                                    ok
                                        ? 'Tomorrow\'s selected meals cancelled! ₹$savedAmount stays in your wallet.'
                                        : (err ??
                                            'Could not cancel tomorrow\'s meals.'),
                                  ),
                                ),
                              );
                            }
                          },
                  ),
                  const SizedBox(height: 8),
                  SecondaryButton(
                    label: 'Keep My Meal',
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}
