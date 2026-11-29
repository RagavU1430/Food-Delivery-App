import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/brand_widgets.dart';
import '../providers/menu_controller.dart';

/// Stitch "Meal Detail Screen" showing macro split donut chart and
/// calorie distribution per item for the selected meal slot.
class MealDetailScreen extends ConsumerWidget {
  const MealDetailScreen({
    super.key,
    required this.mealType,
    required this.items,
  });

  final MealType mealType;
  final List<MenuItem> items;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final liveItemsAsync = ref.watch(menuItemsProvider);
    final liveForSlot = liveItemsAsync.valueOrNull
        ?.where((i) => i.mealType == mealType)
        .toList();
    final sourceAll =
        (liveForSlot != null && liveForSlot.isNotEmpty) ? liveForSlot : items;
    final availableItems = sourceAll.where((i) => i.isAvailable).toList();
    final sourceItems = availableItems.isNotEmpty ? availableItems : sourceAll;

    final totalKcal = sourceItems.fold<int>(0, (sum, i) => sum + i.calories);
    final totalProtein = sourceItems.fold<int>(0, (sum, i) => sum + i.proteinG);
    final totalCarbs = sourceItems.fold<int>(0, (sum, i) => sum + i.carbsG);
    final totalFat = sourceItems.fold<int>(0, (sum, i) => sum + i.fatG);

    final safeCarbs = totalCarbs > 0 ? totalCarbs : (totalKcal * 0.52 / 4).round();
    final safeFat = totalFat > 0 ? totalFat : (totalKcal * 0.28 / 9).round();

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StitchTopBar(
              title: '${mealType.displayName} Nutrition',
              isRefreshing: liveItemsAsync.isLoading,
              onBack: () => Navigator.of(context).pop(),
              onRefresh: () => ref.refresh(menuItemsProvider.future),
              onHome: () {
                Navigator.of(context).popUntil((r) => r.isFirst);
                goHomeShellTab(ref);
              },
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(AppSpacing.screenPadding),
                children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 8,
                      height: 8,
                      decoration: const BoxDecoration(
                        color: AppColors.successLight,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'KITCHEN VERIFIED',
                      style: AppTheme.labelSmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppColors.primaryTint,
                    borderRadius:
                        BorderRadius.circular(AppSpacing.chipRadius),
                  ),
                  child: Text(
                    '${sourceItems.length} active items',
                    style: AppTheme.labelSmall.copyWith(
                      color: AppColors.primaryDark,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // 4-column macro strip
            Container(
              padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceAlt,
                borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  _MetricCol(
                    label: 'Energy',
                    value: '$totalKcal',
                    unit: 'kcal',
                    dotColor: null,
                    unitColor: AppColors.primaryDark,
                  ),
                  _MetricCol(
                    label: 'Protein',
                    value: '$totalProtein',
                    unit: 'g',
                    dotColor: AppColors.macroProtein,
                  ),
                  _MetricCol(
                    label: 'Carbs',
                    value: '$safeCarbs',
                    unit: 'g',
                    dotColor: AppColors.macroCarbs,
                  ),
                  _MetricCol(
                    label: 'Fat',
                    value: '$safeFat',
                    unit: 'g',
                    dotColor: AppColors.macroFat,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            // Macro Split Donut Card
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: AppColors.cardSurface,
                borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Macro Split', style: AppTheme.cardTitle),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceAlt,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.chipRadius),
                        ),
                        child: Text(
                          'Balanced Fuel',
                          style: AppTheme.labelSmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: 150,
                    height: 150,
                    child: CustomPaint(
                      painter: _MacroDonutPainter(
                        proteinG: totalProtein.toDouble(),
                        carbsG: safeCarbs.toDouble(),
                        fatG: safeFat.toDouble(),
                      ),
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '$totalKcal',
                              style: AppTheme.screenTitle,
                            ),
                            Text('Total kcal', style: AppTheme.caption),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _LegendItem(
                        color: AppColors.macroProtein,
                        label: 'Protein ${totalProtein}g',
                      ),
                      const SizedBox(width: 14),
                      _LegendItem(
                        color: AppColors.macroCarbs,
                        label: 'Carbs ${safeCarbs}g',
                      ),
                      const SizedBox(width: 14),
                      _LegendItem(
                        color: AppColors.macroFat,
                        label: 'Fat ${safeFat}g',
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            // Calorie Distribution per Item Card
            Container(
              padding: const EdgeInsets.all(AppSpacing.sm),
              decoration: BoxDecoration(
                color: AppColors.cardSurface,
                borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Calorie Distribution per Item',
                        style: AppTheme.cardTitle,
                      ),
                      const Icon(
                        Icons.bar_chart_rounded,
                        color: AppColors.primaryDark,
                        size: 20,
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ...sourceItems.map((item) {
                    final ratio = totalKcal > 0
                        ? (item.calories / totalKcal).clamp(0.05, 1.0)
                        : 0.2;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  item.name,
                                  style: AppTheme.body.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Text(
                                '${item.calories} kcal',
                                style: AppTheme.labelSmall.copyWith(
                                  color: AppColors.primaryDark,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: ratio,
                              minHeight: 8,
                              backgroundColor: AppColors.surfaceContainer,
                              valueColor: const AlwaysStoppedAnimation<Color>(
                                AppColors.primary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Approximate values based on standard PG hostel kitchen portion sizes.',
              style: AppTheme.caption,
              textAlign: TextAlign.center,
            ),
          ],
        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetricCol extends StatelessWidget {
  const _MetricCol({
    required this.label,
    required this.value,
    required this.unit,
    required this.dotColor,
    this.unitColor,
  });

  final String label;
  final String value;
  final String unit;
  final Color? dotColor;
  final Color? unitColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (dotColor != null) ...[
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: dotColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 4),
              ],
              Text(label, style: AppTheme.labelSmall),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppTheme.cardTitle.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(
            unit,
            style: AppTheme.labelSmall.copyWith(
              color: unitColor ?? AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _LegendItem extends StatelessWidget {
  const _LegendItem({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(label, style: AppTheme.labelSmall),
      ],
    );
  }
}

class _MacroDonutPainter extends CustomPainter {
  const _MacroDonutPainter({
    required this.proteinG,
    required this.carbsG,
    required this.fatG,
  });

  final double proteinG;
  final double carbsG;
  final double fatG;

  @override
  void paint(Canvas canvas, Size size) {
    final total = proteinG + carbsG + fatG;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: (size.width - 18) / 2,
    );

    const strokeWidth = 14.0;
    final bgPaint = Paint()
      ..color = AppColors.surfaceContainer
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;
    canvas.drawArc(rect, 0, math.pi * 2, false, bgPaint);

    if (total <= 0) return;

    final segments = [
      (carbsG / total, AppColors.macroCarbs),
      (fatG / total, AppColors.macroFat),
      (proteinG / total, AppColors.macroProtein),
    ];

    var startAngle = -math.pi / 2;
    for (final (fraction, color) in segments) {
      final sweep = fraction * math.pi * 2;
      final paint = Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = strokeWidth;
      canvas.drawArc(rect, startAngle, sweep - 0.06, false, paint);
      startAngle += sweep;
    }
  }

  @override
  bool shouldRepaint(covariant _MacroDonutPainter oldDelegate) {
    return oldDelegate.proteinG != proteinG ||
        oldDelegate.carbsG != carbsG ||
        oldDelegate.fatG != fatG;
  }
}
