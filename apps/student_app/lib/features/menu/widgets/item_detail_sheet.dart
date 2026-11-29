import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_buttons.dart';
import '../../../widgets/brand_widgets.dart';
import '../../wallet/providers/commerce_controller.dart';

/// Stitch "Item Detail Bottom Sheet" with Meal Subscription activation & wallet check.
void showItemDetailBottomSheet(
  BuildContext context,
  WidgetRef ref, {
  required MenuItem item,
}) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.cardSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _ItemDetailBottomSheetBody(
      item: item,
      parentContext: context,
    ),
  );
}

class _ItemDetailBottomSheetBody extends ConsumerStatefulWidget {
  const _ItemDetailBottomSheetBody({
    required this.item,
    required this.parentContext,
  });

  final MenuItem item;
  final BuildContext parentContext;

  @override
  ConsumerState<_ItemDetailBottomSheetBody> createState() =>
      _ItemDetailBottomSheetBodyState();
}

class _ItemDetailBottomSheetBodyState
    extends ConsumerState<_ItemDetailBottomSheetBody> {
  bool _startTomorrow = false;
  int? _durationDays; // null = ongoing until paused/cancelled

  Future<void> _confirmAndActivate() async {
    final item = widget.item;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final startDate =
        _startTomorrow ? today.add(const Duration(days: 1)) : today;
    final endDate = _durationDays == null
        ? null
        : startDate.add(Duration(days: _durationDays! - 1));

    final walletBalance =
        ref.read(commerceControllerProvider).summary.balance;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: AppColors.cardSurface,
        title: Text(
          'Activate ${item.mealType.displayName} Subscription?',
          style: AppTheme.sectionHeading,
        ),
        content: Text(
          'Meal: ${item.name}\n'
          'Daily price: ₹${item.price}/day\n'
          'Duration: ${_durationDays == null ? 'Ongoing until paused/cancelled' : '$_durationDays days'}\n'
          'Wallet balance: ₹$walletBalance\n\n'
          '${walletBalance < item.price ? 'Note: Your wallet balance is below ₹${item.price}. Recharge your wallet so daily orders confirm automatically.' : '₹${item.price} will be deducted automatically for each confirmed meal.'}',
          style: AppTheme.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.textPrimary,
              elevation: 0,
            ),
            onPressed: () => Navigator.of(dlgCtx).pop(true),
            child: const Text('Activate'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final ok = await ref
        .read(commerceControllerProvider.notifier)
        .activateSubscription(
          item: item,
          startDate: startDate,
          endDate: endDate,
        );

    if (!mounted) return;
    Navigator.of(context).pop();

    if (widget.parentContext.mounted) {
      final commerce = ref.read(commerceControllerProvider);
      ScaffoldMessenger.of(widget.parentContext).showSnackBar(
        SnackBar(
          content: Text(
            ok
                ? '${item.mealType.displayName} subscription active (${item.name} · ₹${item.price}/day).'
                : (commerce.errorMessage ?? 'Could not activate subscription.'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final commerce = ref.watch(commerceControllerProvider);
    final existingSub = commerce.subscriptionFor(item.mealType);
    final isAlreadyThisPlan = existingSub != null &&
        existingSub.status == SubscriptionStatus.active &&
        existingSub.menuItemId == item.id;
    final lowFunds = commerce.summary.balance < item.price;

    final fallbackIcon = switch (item.mealType) {
      MealType.breakfast => Icons.free_breakfast_rounded,
      MealType.lunch => Icons.lunch_dining_rounded,
      MealType.dinner => Icons.dinner_dining_rounded,
    };

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenPadding,
          12,
          AppSpacing.screenPadding,
          AppSpacing.sm,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Stack(
                children: [
                  Container(
                    height: 164,
                    width: double.infinity,
                    color: AppColors.primaryTint,
                    child: item.imageUrl != null && item.imageUrl!.isNotEmpty
                        ? Image.network(
                            item.imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Icon(
                              fallbackIcon,
                              size: 54,
                              color: AppColors.primaryDark,
                            ),
                          )
                        : Icon(
                            fallbackIcon,
                            size: 54,
                            color: AppColors.primaryDark,
                          ),
                  ),
                  Positioned(
                    top: 12,
                    right: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.cardSurface.withValues(alpha: 0.94),
                        borderRadius:
                            BorderRadius.circular(AppSpacing.chipRadius),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          VegNonVegMark(isVeg: item.isVeg, size: 14),
                          const SizedBox(width: 6),
                          Text(
                            item.isVeg ? 'Pure Veg' : 'Non-Veg',
                            style: AppTheme.labelSmall.copyWith(
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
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
                      Text(item.name, style: AppTheme.screenTitle),
                      const SizedBox(height: 4),
                      Text(
                        '${item.mealType.displayName} • ${item.servingQty}',
                        style: AppTheme.body.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '₹${item.price}',
                      style: AppTheme.screenTitle.copyWith(
                        color: AppColors.primaryDark,
                      ),
                    ),
                    Text('per day', style: AppTheme.caption),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _StatTile(
                    label: 'Energy',
                    value: '${item.calories}',
                    unit: 'kcal',
                    icon: Icons.local_fire_department_rounded,
                    iconColor: AppColors.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatTile(
                    label: 'Protein',
                    value: '${item.proteinG}',
                    unit: 'g',
                    icon: Icons.fitness_center_rounded,
                    iconColor: AppColors.macroProtein,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // Subscription Start & Duration options
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'DAILY ${item.mealType.displayName.toUpperCase()} SUBSCRIPTION',
                    style: AppTheme.labelSmall.copyWith(
                      color: AppColors.primaryDark,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Start Today'),
                        selected: !_startTomorrow,
                        onSelected: (_) =>
                            setState(() => _startTomorrow = false),
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.cardSurface,
                        checkmarkColor: AppColors.textPrimary,
                        side: const BorderSide(color: AppColors.border),
                        labelStyle: AppTheme.caption.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('Start Tomorrow'),
                        selected: _startTomorrow,
                        onSelected: (_) =>
                            setState(() => _startTomorrow = true),
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.cardSurface,
                        checkmarkColor: AppColors.textPrimary,
                        side: const BorderSide(color: AppColors.border),
                        labelStyle: AppTheme.caption.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Ongoing'),
                        selected: _durationDays == null,
                        onSelected: (_) =>
                            setState(() => _durationDays = null),
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.cardSurface,
                        checkmarkColor: AppColors.textPrimary,
                        side: const BorderSide(color: AppColors.border),
                        labelStyle: AppTheme.caption.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('7 Days'),
                        selected: _durationDays == 7,
                        onSelected: (_) => setState(() => _durationDays = 7),
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.cardSurface,
                        checkmarkColor: AppColors.textPrimary,
                        side: const BorderSide(color: AppColors.border),
                        labelStyle: AppTheme.caption.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      ChoiceChip(
                        label: const Text('30 Days'),
                        selected: _durationDays == 30,
                        onSelected: (_) => setState(() => _durationDays = 30),
                        selectedColor: AppColors.primary,
                        backgroundColor: AppColors.cardSurface,
                        checkmarkColor: AppColors.textPrimary,
                        side: const BorderSide(color: AppColors.border),
                        labelStyle: AppTheme.caption.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (lowFunds) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.warning.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
                  border: Border.all(
                    color: AppColors.warning.withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.account_balance_wallet_outlined,
                      size: 18,
                      color: AppColors.warning,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Wallet balance is ₹${commerce.summary.balance}. Add money so daily ₹${item.price} orders confirm.',
                        style: AppTheme.caption.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        Navigator.of(context).pop();
                        ref.read(mainShellTabIndexProvider.notifier).state = 2;
                      },
                      child: Text(
                        'Add Money',
                        style: AppTheme.caption.copyWith(
                          color: AppColors.primaryDark,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            if (!item.isAvailable)
              const PrimaryButton(
                label: 'Currently unavailable',
                onPressed: null,
              )
            else
              PrimaryButton(
                label: isAlreadyThisPlan
                    ? 'Update ${item.mealType.displayName} Subscription'
                    : 'Subscribe ${item.mealType.displayName} • ₹${item.price}/day',
                icon: Icons.autorenew_rounded,
                isLoading: commerce.isMutating,
                onPressed: _confirmAndActivate,
              ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Back to ${item.mealType.displayName} Menu',
                style: AppTheme.caption.copyWith(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.label,
    required this.value,
    required this.unit,
    required this.icon,
    required this.iconColor,
  });

  final String label;
  final String value;
  final String unit;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: AppTheme.caption),
              const SizedBox(height: 2),
              Row(
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(value, style: AppTheme.sectionHeading),
                  const SizedBox(width: 3),
                  Text(unit, style: AppTheme.caption),
                ],
              ),
            ],
          ),
          Icon(icon, color: iconColor, size: 20),
        ],
      ),
    );
  }
}
