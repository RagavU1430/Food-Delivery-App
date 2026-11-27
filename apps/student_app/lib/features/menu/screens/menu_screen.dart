import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_buttons.dart';
import '../../auth/providers/auth_controller.dart';
import '../providers/menu_controller.dart';
import '../widgets/menu_item_card.dart';

/// PRD Section 5.2 & 7.4:
/// Top: greeting and address bar.
/// Tabs: Breakfast, Lunch, Dinner.
/// Scrolling item cards, skeleton loading, and friendly empty state.
class MenuScreen extends ConsumerWidget {
  const MenuScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final selectedTab = ref.watch(selectedMealTabProvider);
    final menuAsync = ref.watch(filteredMenuItemsProvider);

    final firstName = authState.session.profile?.firstName ?? 'Student';
    final defaultAddress = authState.session.defaultAddress;

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MenuHeader(
            firstName: firstName,
            address: defaultAddress,
            onAddressTap: () => _showAddressPicker(
              context,
              ref,
              authState.session.addresses,
            ),
          ),
          _MealTabBar(
            selected: selectedTab,
            onSelect: (tab) =>
                ref.read(selectedMealTabProvider.notifier).state = tab,
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.primaryDark,
              backgroundColor: AppColors.background,
              onRefresh: () => ref.refresh(menuItemsProvider.future),
              child: menuAsync.when(
                loading: () => ListView.separated(
                  padding: const EdgeInsets.all(AppSpacing.screenPadding),
                  itemCount: 4,
                  separatorBuilder: (_, __) =>
                      const SizedBox(height: AppSpacing.sm),
                  itemBuilder: (_, __) => const MenuSkeletonCard(),
                ),
                error: (error, _) => _EmptyOrErrorState(
                  icon: Icons.wifi_off_rounded,
                  title: 'Could not load the menu',
                  message: error.toString().replaceFirst('Exception: ', ''),
                  actionLabel: 'Try again',
                  onAction: () => ref.invalidate(menuItemsProvider),
                ),
                data: (items) {
                  if (items.isEmpty) {
                    return _EmptyOrErrorState(
                      icon: Icons.restaurant_menu_rounded,
                      title: 'Nothing available for ${selectedTab.displayName}',
                      message:
                          'No items are currently listed under ${selectedTab.displayName.toLowerCase()}. Check back soon or switch meal tabs.',
                    );
                  }
                  return ListView.separated(
                    key: ValueKey(selectedTab),
                    padding: const EdgeInsets.all(AppSpacing.screenPadding),
                    itemCount: items.length + 1,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, index) {
                      if (index == items.length) {
                        return Padding(
                          padding: const EdgeInsets.only(top: 4, bottom: 16),
                          child: Text(
                            'Nutrition values (calories & protein) are approximate per serving.',
                            style: AppTheme.caption,
                            textAlign: TextAlign.center,
                          ),
                        );
                      }
                      final item = items[index];
                      return MenuItemCard(
                        item: item,
                        onOrderTap: () => _showOrderPreviewSheet(context, item),
                      );
                    },
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showAddressPicker(
    BuildContext context,
    WidgetRef ref,
    List<DeliveryAddress> addresses,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(AppSpacing.screenPadding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Delivering to', style: AppTheme.sectionHeading),
              const SizedBox(height: 12),
              if (addresses.isEmpty)
                Text(
                  'No saved addresses yet.',
                  style: AppTheme.body.copyWith(color: AppColors.textSecondary),
                )
              else
                ...addresses.map(
                  (addr) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      addr.isDefault
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: addr.isDefault
                          ? AppColors.primaryDark
                          : AppColors.textSecondary,
                    ),
                    title: Text(
                      '${addr.label.displayName} · ${addr.shortSummary}',
                      style: AppTheme.cardTitle,
                    ),
                    subtitle: Text(addr.fullFormatted, style: AppTheme.caption),
                    onTap: () {
                      ref
                          .read(authControllerProvider.notifier)
                          .setDefaultAddress(addr.id);
                      Navigator.of(ctx).pop();
                    },
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  void _showOrderPreviewSheet(BuildContext context, MenuItem item) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.all(AppSpacing.screenPadding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.name, style: AppTheme.sectionHeading),
              const SizedBox(height: 4),
              Text(
                '${item.mealType.displayName} · ${item.servingQty} · ₹${item.price}',
                style: AppTheme.body.copyWith(color: AppColors.textSecondary),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.primaryTint,
                  borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.account_balance_wallet_outlined,
                      color: AppColors.primaryDark,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Prepaid wallet checkout & 7-day slot scheduling unlock in Phase 2 (Wallet & Orders).',
                        style: AppTheme.caption.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                label: 'Got it',
                onPressed: () => Navigator.of(ctx).pop(),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MenuHeader extends StatelessWidget {
  const _MenuHeader({
    required this.firstName,
    required this.address,
    required this.onAddressTap,
  });

  final String firstName;
  final DeliveryAddress? address;
  final VoidCallback onAddressTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenPadding,
        12,
        AppSpacing.screenPadding,
        12,
      ),
      decoration: const BoxDecoration(
        color: AppColors.background,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Hi, $firstName',
                  style: AppTheme.screenTitle,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.primaryTint,
                  borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.rice_bowl_rounded,
                      size: 16,
                      color: AppColors.primaryDark,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'PG Food',
                      style: AppTheme.caption.copyWith(
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          InkWell(
            onTap: onAddressTap,
            borderRadius: BorderRadius.circular(8),
            child: Row(
              children: [
                const Icon(
                  Icons.location_on_rounded,
                  size: 18,
                  color: AppColors.primaryDark,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    address != null
                        ? '${address!.label.displayName}: ${address!.shortSummary}'
                        : 'Add delivery address',
                    style: AppTheme.body.copyWith(
                      fontSize: 13,
                      color: AppColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MealTabBar extends StatelessWidget {
  const _MealTabBar({required this.selected, required this.onSelect});

  final MealType selected;
  final ValueChanged<MealType> onSelect;

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.background,
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenPadding,
        12,
        AppSpacing.screenPadding,
        4,
      ),
      child: Row(
        children: MealType.values.map((tab) {
          final isSelected = tab == selected;
          return Expanded(
            child: Padding(
              padding: EdgeInsets.only(
                right: tab == MealType.dinner ? 0 : 8,
              ),
              child: InkWell(
                onTap: () => onSelect(tab),
                borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
                child: Container(
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppColors.primary
                        : AppColors.surfaceAlt,
                    borderRadius:
                        BorderRadius.circular(AppSpacing.chipRadius),
                    border: Border.all(
                      color:
                          isSelected ? AppColors.primary : AppColors.border,
                    ),
                  ),
                  child: Text(
                    tab.displayName,
                    style: AppTheme.body.copyWith(
                      fontWeight:
                          isSelected ? FontWeight.w600 : FontWeight.w400,
                      color: isSelected
                          ? AppColors.textPrimary
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _EmptyOrErrorState extends StatelessWidget {
  const _EmptyOrErrorState({
    required this.icon,
    required this.title,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  final IconData icon;
  final String title;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: [
        const SizedBox(height: 48),
        CircleAvatar(
          radius: 32,
          backgroundColor: AppColors.primaryTint,
          child: Icon(icon, size: 32, color: AppColors.primaryDark),
        ),
        const SizedBox(height: AppSpacing.sm),
        Text(
          title,
          style: AppTheme.sectionHeading,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          message,
          style: AppTheme.body.copyWith(color: AppColors.textSecondary),
          textAlign: TextAlign.center,
        ),
        if (actionLabel != null && onAction != null) ...[
          const SizedBox(height: AppSpacing.md),
          SecondaryButton(
            label: actionLabel!,
            onPressed: onAction,
            fullWidth: false,
          ),
        ],
      ],
    );
  }
}
