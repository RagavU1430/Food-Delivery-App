import 'package:flutter/material.dart';

import '../core/constants/app_constants.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_theme.dart';

class PgFoodLogo extends StatelessWidget {
  const PgFoodLogo({
    super.key,
    this.size = 72,
    this.showSubtitle = false,
    this.invertForMustardBg = false,
  });

  final double size;
  final bool showSubtitle;
  final bool invertForMustardBg;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: invertForMustardBg
                ? AppColors.textPrimary
                : AppColors.primary,
            borderRadius: BorderRadius.circular(size * 0.28),
          ),
          child: Icon(
            Icons.rice_bowl_rounded,
            size: size * 0.56,
            color: invertForMustardBg
                ? AppColors.primary
                : AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          AppConstants.appName,
          style: AppTheme.screenTitle.copyWith(
            fontSize: invertForMustardBg ? 28 : 24,
            color: AppColors.textPrimary,
          ),
        ),
        if (showSubtitle) ...[
          const SizedBox(height: 4),
          Text(
            'Fresh PG meals, zero hassle',
            style: AppTheme.body.copyWith(
              color: invertForMustardBg
                  ? AppColors.textPrimary
                  : AppColors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

class VegNonVegMark extends StatelessWidget {
  const VegNonVegMark({super.key, required this.isVeg, this.size = 16});

  final bool isVeg;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = isVeg ? AppColors.success : AppColors.error;
    return Semantics(
      label: isVeg ? 'Vegetarian' : 'Non-vegetarian',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          border: Border.all(color: color, width: 1.5),
          borderRadius: BorderRadius.circular(4),
        ),
        alignment: Alignment.center,
        child: Container(
          width: size * 0.48,
          height: size * 0.48,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
      ),
    );
  }
}

enum OrderStatusChipType { placed, delivered, cancelled }

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.type});

  final OrderStatusChipType type;

  @override
  Widget build(BuildContext context) {
    final (label, bgColor, textColor) = switch (type) {
      OrderStatusChipType.delivered => (
          'Delivered',
          AppColors.success.withValues(alpha: 0.12),
          AppColors.success,
        ),
      OrderStatusChipType.placed => (
          'Placed',
          AppColors.primaryTint,
          AppColors.primaryDark,
        ),
      OrderStatusChipType.cancelled => (
          'Cancelled',
          AppColors.error.withValues(alpha: 0.12),
          AppColors.error,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
      ),
      child: Text(
        label,
        style: AppTheme.caption.copyWith(
          color: textColor,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

