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
