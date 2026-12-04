import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/brand_widgets.dart';

/// Computes a consistent 10-point nutrient score from an item's protein density.
double computeItemNutrientRate(MenuItem item) {
  if (item.calories <= 0) return 8.0;
  final proteinRatio = (item.proteinG * 4) / item.calories;
  final raw = 7.2 + (proteinRatio * 8.5) + (item.isVeg ? 0.3 : 0.2);
  return raw.clamp(6.8, 9.8);
}

/// Stitch "Item Detail Bottom Sheet" showing dish details & nutrition breakdown.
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
    builder: (ctx) => _ItemDetailBottomSheetBody(item: item),
  );
}

class _ItemDetailBottomSheetBody extends StatelessWidget {
  const _ItemDetailBottomSheetBody({required this.item});

  final MenuItem item;

  @override
  Widget build(BuildContext context) {
    final fallbackIcon = switch (item.mealType) {
      MealType.breakfast => Icons.free_breakfast_rounded,
      MealType.lunch => Icons.lunch_dining_rounded,
      MealType.dinner => Icons.dinner_dining_rounded,
    };
    final nutrientRate = computeItemNutrientRate(item);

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
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border.withValues(alpha: 0.7),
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
                    height: 184,
                    width: double.infinity,
                    color: AppColors.primaryTint,
                    child: item.imageUrl != null && item.imageUrl!.isNotEmpty
                        ? Image.network(
                            item.imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Icon(
                              fallbackIcon,
                              size: 56,
                              color: AppColors.primaryDark,
                            ),
                          )
                        : Icon(
                            fallbackIcon,
                            size: 56,
                            color: AppColors.primaryDark,
                          ),
                  ),
                  Positioned.fill(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.bottomCenter,
                          end: Alignment.topCenter,
                          colors: [
                            AppColors.textPrimary.withValues(alpha: 0.35),
                            Colors.transparent,
                          ],
                          stops: const [0.0, 0.55],
                        ),
                      ),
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
                        color: AppColors.cardSurface.withValues(alpha: 0.92),
                        borderRadius:
                            BorderRadius.circular(AppSpacing.chipRadius),
                        boxShadow: const [
                          BoxShadow(
                            color: AppColors.cardShadow,
                            blurRadius: 6,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          VegNonVegMark(isVeg: item.isVeg, size: 13),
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
                  if (!item.isAvailable)
                    Positioned(
                      bottom: 12,
                      left: 12,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.errorContainer,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.chipRadius),
                        ),
                        child: Text(
                          'Currently unavailable',
                          style: AppTheme.labelSmall.copyWith(
                            color: AppColors.error,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Text(
                    item.name,
                    style: AppTheme.screenTitle.copyWith(fontSize: 22),
                  ),
                ),
                const SizedBox(width: 10),
                VegNonVegMark(isVeg: item.isVeg, size: 16),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${item.mealType.displayName} • ${item.servingQty}',
              style: AppTheme.body.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            // 3-Column Nutrition Stat Grid matching Stitch Item Detail Sheet
            Row(
              children: [
                Expanded(
                  child: _NutritionStatTile(
                    label: 'Energy',
                    value: '${item.calories}',
                    unit: 'kcal',
                    icon: Icons.local_fire_department_rounded,
                    iconColor: AppColors.primary,
                    bgColor: AppColors.surfaceAlt,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _NutritionStatTile(
                    label: 'Protein',
                    value: '${item.proteinG}',
                    unit: 'g',
                    icon: Icons.fitness_center_rounded,
                    iconColor: AppColors.primaryDark,
                    bgColor: AppColors.surfaceAlt,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _NutritionStatTile(
                    label: 'Rate',
                    value: nutrientRate.toStringAsFixed(1),
                    unit: '/10',
                    icon: Icons.eco_rounded,
                    iconColor: AppColors.success,
                    labelColor: AppColors.success,
                    valueColor: AppColors.success,
                    unitColor: AppColors.success,
                    bgColor: AppColors.success.withValues(alpha: 0.10),
                  ),
                ),
              ],
            ),
            if (item.carbsG > 0 || item.fatG > 0) ...[
              const SizedBox(height: 10),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    _MacroPill(
                      dotColor: AppColors.macroCarbs,
                      label: 'Carbs',
                      value: '${item.carbsG}g',
                    ),
                    _MacroPill(
                      dotColor: AppColors.macroFat,
                      label: 'Fat',
                      value: '${item.fatG}g',
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Back to ${item.mealType.displayName} Menu',
                style: AppTheme.caption.copyWith(
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _NutritionStatTile extends StatelessWidget {
  const _NutritionStatTile({
    required this.label,
    required this.value,
    required this.unit,
    required this.icon,
    required this.iconColor,
    required this.bgColor,
    this.labelColor,
    this.valueColor,
    this.unitColor,
  });

  final String label;
  final String value;
  final String unit;
  final IconData icon;
  final Color iconColor;
  final Color bgColor;
  final Color? labelColor;
  final Color? valueColor;
  final Color? unitColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: AppTheme.caption.copyWith(
                  color: labelColor ?? AppColors.textSecondary,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Icon(icon, size: 17, color: iconColor),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: AppTheme.sectionHeading.copyWith(
                  fontWeight: FontWeight.w700,
                  color: valueColor ?? AppColors.textPrimary,
                ),
              ),
              const SizedBox(width: 2),
              Text(
                unit,
                style: AppTheme.caption.copyWith(
                  color: unitColor ?? AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MacroPill extends StatelessWidget {
  const _MacroPill({
    required this.dotColor,
    required this.label,
    required this.value,
  });

  final Color dotColor;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          '$label ',
          style: AppTheme.caption.copyWith(color: AppColors.textSecondary),
        ),
        Text(
          value,
          style: AppTheme.caption.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
