import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_buttons.dart';
import '../../../widgets/brand_widgets.dart';
import '../../auth/providers/auth_controller.dart';
import '../../orders/widgets/cancel_order_sheet.dart';
import '../../wallet/providers/commerce_controller.dart';
import '../providers/menu_controller.dart';
import '../widgets/item_detail_sheet.dart';
import '../widgets/menu_item_card.dart';
import 'meal_detail_screen.dart';

/// Home / Menu Screen with Breakfast/Lunch/Dinner categories, horizontal swipeable
/// meal cards, subscription status & quick tomorrow-meal cancellation.
class MenuScreen extends ConsumerWidget {
  const MenuScreen({super.key});

  String _greetingForTime() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _slotTiming(MealType mealType) {
    return switch (mealType) {
      MealType.breakfast => '8:15 AM - 8:45 AM',
      MealType.lunch => '1:00 PM - 1:30 PM',
      MealType.dinner => '8:15 PM - 8:45 PM',
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final selectedTab = ref.watch(selectedMealTabProvider);
    final menuAsync = ref.watch(filteredMenuItemsProvider);
    final commerce = ref.watch(commerceControllerProvider);

    final firstName = authState.session.profile?.firstName ?? 'Student';
    final defaultAddress = authState.session.defaultAddress;
    final activeSub = commerce.subscriptionFor(selectedTab);
    final tomorrowOrder = commerce.tomorrowOrderFor(selectedTab);

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MenuHeader(
            greeting: '${_greetingForTime()}, $firstName',
            address: defaultAddress,
            walletBalance: commerce.summary.balance,
            unreadNotifications: commerce.unreadNotificationsCount,
            onAddressTap: () => _showAddressPicker(
              context,
              ref,
              authState.session.addresses,
            ),
            onWalletTap: () =>
                ref.read(mainShellTabIndexProvider.notifier).state = 2,
            onNotificationTap: () => _showNotificationsSheet(context, ref),
          ),
          _MealTabBar(
            selected: selectedTab,
            commerce: commerce,
            onSelect: (tab) =>
                ref.read(selectedMealTabProvider.notifier).state = tab,
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.primaryDark,
              backgroundColor: AppColors.cardSurface,
              onRefresh: () async {
                await Future.wait([
                  ref.refresh(menuItemsProvider.future),
                  ref.read(commerceControllerProvider.notifier).refreshAll(),
                ]);
              },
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

                  final activeItems = items.where((i) => i.isAvailable).toList();
                  final summaryItems =
                      activeItems.isNotEmpty ? activeItems : items;
                  final totalKcal =
                      summaryItems.fold<int>(0, (s, i) => s + i.calories);
                  final totalProtein =
                      summaryItems.fold<int>(0, (s, i) => s + i.proteinG);

                  return ListView(
                    key: ValueKey(selectedTab),
                    padding: const EdgeInsets.all(AppSpacing.screenPadding),
                    children: [
                      if (commerce.hasInsufficientBalanceIssue)
                        _InsufficientWalletBanner(
                          balance: commerce.summary.balance,
                          dailyBurn: commerce.activeDailyBurn,
                          onRecharge: () => ref
                              .read(mainShellTabIndexProvider.notifier)
                              .state = 2,
                        ),
                      if (tomorrowOrder != null)
                        _TomorrowMealBanner(
                          order: tomorrowOrder,
                          canCancel: tomorrowOrder.canCancelAt(
                            DateTime.now(),
                            commerce.settings,
                          ),
                          onCancelTap: () => showCancelOrderSheet(
                            context,
                            ref,
                            order: tomorrowOrder,
                          ),
                        ),
                      _MealSummaryCard(
                        mealType: selectedTab,
                        totalKcal: totalKcal,
                        totalProtein: totalProtein,
                        subscription: activeSub,
                        onTap: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => MealDetailScreen(
                              mealType: selectedTab,
                              items: items,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      _CategorySubscribeCta(
                        mealType: selectedTab,
                        subscription: activeSub,
                        onSubscribe: summaryItems.isEmpty
                            ? null
                            : () => _showFixedMealSubscribeSheet(
                                  context,
                                  ref,
                                  mealType: selectedTab,
                                  items: summaryItems,
                                ),
                        onResume: activeSub == null
                            ? null
                            : () async {
                                await ref
                                    .read(commerceControllerProvider.notifier)
                                    .resumeSubscription(activeSub.id);
                              },
                        onManage: activeSub == null
                            ? null
                            : () => ref
                                .read(mainShellTabIndexProvider.notifier)
                                .state = 1,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Swipe ${selectedTab.displayName} Meals',
                            style: AppTheme.cardTitle,
                          ),
                          Text(
                            '${items.length} items',
                            style: AppTheme.caption,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      // Horizontal swipeable meal cards
                      SizedBox(
                        height: 224,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: items.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 12),
                          itemBuilder: (context, index) {
                            final item = items[index];
                            final isSubscribedItem = activeSub != null &&
                                activeSub.status == SubscriptionStatus.active &&
                                activeSub.menuItemId == item.id;
                            return _HorizontalMealCard(
                              item: item,
                              isSubscribed: isSubscribedItem,
                              onTap: () => showItemDetailBottomSheet(
                                context,
                                ref,
                                item: item,
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Today\'s Available Menu',
                            style: AppTheme.cardTitle,
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceContainer,
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.chipRadius),
                            ),
                            child: Text(
                              'Fixed by Admin',
                              style: AppTheme.labelSmall,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      ...items.map(
                        (item) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: MenuItemCard(
                            item: item,
                            onCardTap: () => showItemDetailBottomSheet(
                              context,
                              ref,
                              item: item,
                            ),
                            onOrderTap: () => showItemDetailBottomSheet(
                              context,
                              ref,
                              item: item,
                            ),
                          ),
                        ),
                      ),
                      _DeliveryReminderCard(
                        address: defaultAddress,
                        slotTiming: _slotTiming(selectedTab),
                        onChangeTap: () => _showAddressPicker(
                          context,
                          ref,
                          authState.session.addresses,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Nutrition values (calories & protein) are approximate per serving.',
                        style: AppTheme.caption,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showFixedMealSubscribeSheet(
    BuildContext context,
    WidgetRef ref, {
    required MealType mealType,
    required List<MenuItem> items,
  }) {
    final planAnchorItem = items.first;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _FixedMealSubscribeSheetBody(
        mealType: mealType,
        items: items,
        anchorItem: planAnchorItem,
        parentContext: context,
      ),
    );
  }

  void _showNotificationsSheet(BuildContext context, WidgetRef ref) {
    final notifications = ref.read(commerceControllerProvider).notifications;
    ref.read(commerceControllerProvider.notifier).markNotificationsRead();

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.screenPadding),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Wallet & Order Alerts', style: AppTheme.sectionHeading),
                const SizedBox(height: 12),
                if (notifications.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'No alerts yet. Recharges, daily deductions, and balance warnings appear here.',
                      style: AppTheme.body.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  )
                else
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 360),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: notifications.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (_, i) {
                        final n = notifications[i];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            n.type == AppNotificationType.insufficientBalance ||
                                    n.type == AppNotificationType.paymentFailed
                                ? Icons.warning_amber_rounded
                                : Icons.notifications_active_outlined,
                            color: n.type ==
                                        AppNotificationType
                                            .insufficientBalance ||
                                    n.type == AppNotificationType.paymentFailed
                                ? AppColors.error
                                : AppColors.primaryDark,
                          ),
                          title: Text(
                            n.title,
                            style: AppTheme.body
                                .copyWith(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(n.body, style: AppTheme.caption),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _showAddressPicker(
    BuildContext context,
    WidgetRef ref,
    List<DeliveryAddress> addresses,
  ) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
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
}

class _MenuHeader extends StatelessWidget {
  const _MenuHeader({
    required this.greeting,
    required this.address,
    required this.walletBalance,
    required this.unreadNotifications,
    required this.onAddressTap,
    required this.onWalletTap,
    required this.onNotificationTap,
  });

  final String greeting;
  final DeliveryAddress? address;
  final int walletBalance;
  final int unreadNotifications;
  final VoidCallback onAddressTap;
  final VoidCallback onWalletTap;
  final VoidCallback onNotificationTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenPadding,
        12,
        AppSpacing.screenPadding,
        10,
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PG FOOD • DAILY SUBSCRIPTIONS',
                      style: AppTheme.labelSmall.copyWith(
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      greeting,
                      style: AppTheme.screenTitle.copyWith(fontSize: 22),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: onWalletTap,
                borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryTint,
                    borderRadius:
                        BorderRadius.circular(AppSpacing.chipRadius),
                    border: Border.all(color: AppColors.primaryFixed),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.account_balance_wallet_outlined,
                        size: 16,
                        color: AppColors.primaryDark,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '₹$walletBalance',
                        style: AppTheme.labelSmall.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: onNotificationTap,
                borderRadius: BorderRadius.circular(20),
                child: Stack(
                  children: [
                    Container(
                      width: 38,
                      height: 38,
                      decoration: const BoxDecoration(
                        color: AppColors.surfaceContainer,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.notifications_none_rounded,
                        size: 20,
                      ),
                    ),
                    if (unreadNotifications > 0)
                      Positioned(
                        top: 7,
                        right: 7,
                        child: Container(
                          width: 9,
                          height: 9,
                          decoration: const BoxDecoration(
                            color: AppColors.primary,
                            shape: BoxShape.circle,
                          ),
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
                  size: 17,
                  color: AppColors.primaryDark,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    address != null
                        ? '${address!.label.displayName}: ${address!.shortSummary}'
                        : 'Select PG delivery address',
                    style: AppTheme.caption.copyWith(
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
  const _MealTabBar({
    required this.selected,
    required this.commerce,
    required this.onSelect,
  });

  final MealType selected;
  final CommerceState commerce;
  final ValueChanged<MealType> onSelect;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenPadding,
        12,
        AppSpacing.screenPadding,
        4,
      ),
      child: Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          children: MealType.values.map((tab) {
            final isSelected = tab == selected;
            final sub = commerce.subscriptionFor(tab);
            final isActiveSub = sub?.status == SubscriptionStatus.active;
            return Expanded(
              child: InkWell(
                onTap: () => onSelect(tab),
                borderRadius: BorderRadius.circular(9),
                child: Container(
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color:
                        isSelected ? AppColors.primary : Colors.transparent,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        tab.displayName,
                        style: AppTheme.body.copyWith(
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.w500,
                          color: isSelected
                              ? AppColors.textPrimary
                              : AppColors.textSecondary,
                        ),
                      ),
                      if (isActiveSub) ...[
                        const SizedBox(width: 5),
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            color: AppColors.success,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

class _HorizontalMealCard extends StatelessWidget {
  const _HorizontalMealCard({
    required this.item,
    required this.isSubscribed,
    required this.onTap,
  });

  final MenuItem item;
  final bool isSubscribed;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fallbackIcon = switch (item.mealType) {
      MealType.breakfast => Icons.free_breakfast_rounded,
      MealType.lunch => Icons.lunch_dining_rounded,
      MealType.dinner => Icons.dinner_dining_rounded,
    };

    return SizedBox(
      width: 200,
      child: Material(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
          child: Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
              border: Border.all(
                color: isSubscribed ? AppColors.primary : AppColors.border,
                width: isSubscribed ? 1.5 : 1,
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(11),
                  ),
                  child: Stack(
                    children: [
                      Container(
                        height: 98,
                        width: double.infinity,
                        color: AppColors.primaryTint,
                        child: item.imageUrl != null &&
                                item.imageUrl!.isNotEmpty
                            ? Image.network(
                                item.imageUrl!,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Icon(
                                  fallbackIcon,
                                  size: 36,
                                  color: AppColors.primaryDark,
                                ),
                              )
                            : Icon(
                                fallbackIcon,
                                size: 36,
                                color: AppColors.primaryDark,
                              ),
                      ),
                      Positioned(
                        top: 8,
                        left: 8,
                        child: Container(
                          padding: const EdgeInsets.all(3),
                          decoration: BoxDecoration(
                            color: AppColors.cardSurface,
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: VegNonVegMark(isVeg: item.isVeg, size: 12),
                        ),
                      ),
                      if (isSubscribed)
                        Positioned(
                          top: 8,
                          right: 8,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.primary,
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.chipRadius),
                            ),
                            child: Text(
                              'Subscribed',
                              style: AppTheme.labelSmall.copyWith(
                                color: AppColors.textPrimary,
                                fontSize: 10,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: AppTheme.cardTitle.copyWith(fontSize: 14),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.servingQty,
                          style: AppTheme.caption.copyWith(fontSize: 11.5),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const Spacer(),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '₹${item.price}/day',
                                style: AppTheme.body.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: AppColors.primaryDark,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              item.isAvailable ? 'View' : 'Closed',
                              style: AppTheme.labelSmall.copyWith(
                                color: item.isAvailable
                                    ? AppColors.textPrimary
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InsufficientWalletBanner extends StatelessWidget {
  const _InsufficientWalletBanner({
    required this.balance,
    required this.dailyBurn,
    required this.onRecharge,
  });

  final int balance;
  final int dailyBurn;
  final VoidCallback onRecharge;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.errorContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: AppColors.error,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Insufficient Wallet Balance',
                  style: AppTheme.body.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.error,
                  ),
                ),
                Text(
                  dailyBurn > 0 && balance < dailyBurn
                      ? 'Balance ₹$balance cannot cover ₹$dailyBurn/day active plans.'
                      : 'Balance ₹$balance is below upcoming meal charges.',
                  style: AppTheme.caption.copyWith(color: AppColors.textPrimary),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onRecharge,
            child: Text(
              'Recharge',
              style: AppTheme.caption.copyWith(
                color: AppColors.primaryDark,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TomorrowMealBanner extends StatelessWidget {
  const _TomorrowMealBanner({
    required this.order,
    required this.canCancel,
    required this.onCancelTap,
  });

  final MealOrder order;
  final bool canCancel;
  final VoidCallback onCancelTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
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
              Icons.event_available_rounded,
              size: 20,
              color: AppColors.primaryDark,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tomorrow\'s ${order.mealType.displayName}',
                  style: AppTheme.body.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  '${order.itemName} • ₹${order.total} (${order.status.displayName})',
                  style: AppTheme.caption,
                ),
              ],
            ),
          ),
          if (canCancel)
            TextButton(
              onPressed: onCancelTap,
              child: Text(
                'Cancel Tomorrow\'s\n${order.mealType.displayName}',
                textAlign: TextAlign.right,
                style: AppTheme.labelSmall.copyWith(
                  color: AppColors.error,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _MealSummaryCard extends StatelessWidget {
  const _MealSummaryCard({
    required this.mealType,
    required this.totalKcal,
    required this.totalProtein,
    required this.subscription,
    required this.onTap,
  });

  final MealType mealType;
  final int totalKcal;
  final int totalProtein;
  final MealSubscription? subscription;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isSubActive = subscription?.status == SubscriptionStatus.active;

    return Material(
      color: AppColors.primaryTint,
      borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.sm),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
            border: Border.all(color: AppColors.primaryFixed),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.restaurant_menu_rounded,
                        size: 18,
                        color: AppColors.primaryDark,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'TODAY\'S ${mealType.displayName.toUpperCase()}',
                        style: AppTheme.labelSmall.copyWith(
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.cardSurface,
                      borderRadius:
                          BorderRadius.circular(AppSpacing.chipRadius),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: isSubActive
                                ? AppColors.success
                                : AppColors.primary,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          isSubActive
                              ? 'Plan Active'
                              : 'Cooked Fresh',
                          style: AppTheme.labelSmall.copyWith(
                            color: isSubActive
                                ? AppColors.success
                                : AppColors.primaryDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _SummaryMiniTile(
                      label: 'Energy',
                      value: '$totalKcal',
                      unit: 'kcal',
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _SummaryMiniTile(
                      label: 'Protein',
                      value: '$totalProtein',
                      unit: 'g',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.eco_outlined,
                        size: 15,
                        color: AppColors.primaryDark,
                      ),
                      SizedBox(width: 5),
                      Text(
                        'Balanced PG hostel meal',
                        style: TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Text(
                        'Macro Split',
                        style: AppTheme.caption.copyWith(
                          color: AppColors.primaryDark,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 4),
                      const Icon(
                        Icons.arrow_forward_rounded,
                        size: 14,
                        color: AppColors.primaryDark,
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SummaryMiniTile extends StatelessWidget {
  const _SummaryMiniTile({
    required this.label,
    required this.value,
    required this.unit,
  });

  final String label;
  final String value;
  final String unit;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.cardSurface.withValues(alpha: 0.85),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: AppTheme.caption),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: AppTheme.sectionHeading.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 2),
              Text(unit, style: AppTheme.labelSmall),
            ],
          ),
        ],
      ),
    );
  }
}

class _DeliveryReminderCard extends StatelessWidget {
  const _DeliveryReminderCard({
    required this.address,
    required this.slotTiming,
    required this.onChangeTap,
  });

  final DeliveryAddress? address;
  final String slotTiming;
  final VoidCallback onChangeTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: AppColors.primaryFixed,
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.delivery_dining_rounded,
              size: 18,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  address != null
                      ? 'Delivering to ${address!.shortSummary}'
                      : 'Delivery slot',
                  style: AppTheme.body.copyWith(fontWeight: FontWeight.w600),
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  'Arrives between $slotTiming',
                  style: AppTheme.caption,
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: onChangeTap,
            child: Text(
              'Change',
              style: AppTheme.caption.copyWith(
                color: AppColors.primaryDark,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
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

class _CategorySubscribeCta extends StatelessWidget {
  const _CategorySubscribeCta({
    required this.mealType,
    required this.subscription,
    required this.onSubscribe,
    required this.onResume,
    required this.onManage,
  });

  final MealType mealType;
  final MealSubscription? subscription;
  final VoidCallback? onSubscribe;
  final VoidCallback? onResume;
  final VoidCallback? onManage;

  @override
  Widget build(BuildContext context) {
    final sub = subscription;
    if (sub != null && sub.status == SubscriptionStatus.active) {
      return SecondaryButton(
        label: 'Subscribed for ${mealType.displayName} • Manage',
        icon: Icons.check_circle_outline_rounded,
        onPressed: onManage,
      );
    }

    if (sub != null && sub.status == SubscriptionStatus.paused) {
      return PrimaryButton(
        label: 'Resume ${mealType.displayName} Subscription',
        icon: Icons.play_arrow_rounded,
        onPressed: onResume,
      );
    }

    return PrimaryButton(
      label: 'Subscribe for ${mealType.displayName}',
      icon: Icons.autorenew_rounded,
      onPressed: onSubscribe,
    );
  }
}

class _FixedMealSubscribeSheetBody extends ConsumerStatefulWidget {
  const _FixedMealSubscribeSheetBody({
    required this.mealType,
    required this.items,
    required this.anchorItem,
    required this.parentContext,
  });

  final MealType mealType;
  final List<MenuItem> items;
  final MenuItem anchorItem;
  final BuildContext parentContext;

  @override
  ConsumerState<_FixedMealSubscribeSheetBody> createState() =>
      _FixedMealSubscribeSheetBodyState();
}

class _FixedMealSubscribeSheetBodyState
    extends ConsumerState<_FixedMealSubscribeSheetBody> {
  bool _startTomorrow = false;
  int? _durationDays;

  Future<void> _activate() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final startDate =
        _startTomorrow ? today.add(const Duration(days: 1)) : today;
    final endDate = _durationDays == null
        ? null
        : startDate.add(Duration(days: _durationDays! - 1));

    final ok = await ref
        .read(commerceControllerProvider.notifier)
        .activateSubscription(
          item: widget.anchorItem,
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
                ? '${widget.mealType.displayName} subscription active (₹${widget.anchorItem.price}/day).'
                : (commerce.errorMessage ?? 'Could not activate subscription.'),
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final commerce = ref.watch(commerceControllerProvider);
    final price = widget.anchorItem.price;
    final lowFunds = commerce.summary.balance < price;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenPadding,
          14,
          AppSpacing.screenPadding,
          AppSpacing.sm,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Subscribe for ${widget.mealType.displayName}',
              style: AppTheme.sectionHeading,
            ),
            const SizedBox(height: 4),
            Text(
              'Fixed daily menu set by Admin. Only Admin can modify the menu.',
              style: AppTheme.caption,
            ),
            const SizedBox(height: 12),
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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'TODAY\'S ${widget.mealType.displayName.toUpperCase()} MENU',
                        style: AppTheme.labelSmall.copyWith(
                          color: AppColors.primaryDark,
                        ),
                      ),
                      Text(
                        '₹$price/day',
                        style: AppTheme.body.copyWith(
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...widget.items.map(
                    (item) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        children: [
                          VegNonVegMark(isVeg: item.isVeg, size: 12),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 3,
                            child: Text(
                              item.name,
                              style: AppTheme.body.copyWith(fontSize: 13),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            flex: 2,
                            child: Text(
                              item.servingQty,
                              style: AppTheme.caption,
                              textAlign: TextAlign.end,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Start Today'),
                  selected: !_startTomorrow,
                  onSelected: (_) => setState(() => _startTomorrow = false),
                  selectedColor: AppColors.primaryTint,
                ),
                ChoiceChip(
                  label: const Text('Start Tomorrow'),
                  selected: _startTomorrow,
                  onSelected: (_) => setState(() => _startTomorrow = true),
                  selectedColor: AppColors.primaryTint,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Ongoing'),
                  selected: _durationDays == null,
                  onSelected: (_) => setState(() => _durationDays = null),
                  selectedColor: AppColors.primaryTint,
                ),
                ChoiceChip(
                  label: const Text('7 Days'),
                  selected: _durationDays == 7,
                  onSelected: (_) => setState(() => _durationDays = 7),
                  selectedColor: AppColors.primaryTint,
                ),
                ChoiceChip(
                  label: const Text('30 Days'),
                  selected: _durationDays == 30,
                  onSelected: (_) => setState(() => _durationDays = 30),
                  selectedColor: AppColors.primaryTint,
                ),
              ],
            ),
            if (lowFunds) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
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
                        'Wallet balance is ₹${commerce.summary.balance}. Add money so daily ₹$price meals confirm automatically.',
                        style: AppTheme.caption.copyWith(
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            PrimaryButton(
              label: 'Activate ${widget.mealType.displayName} Subscription',
              icon: Icons.autorenew_rounded,
              isLoading: commerce.isMutating,
              onPressed: _activate,
            ),
            const SizedBox(height: 6),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                'Back to Menu',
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
