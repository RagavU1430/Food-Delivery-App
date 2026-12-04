import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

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
import '../../profile/widgets/address_setup_sheet.dart';
import '../../wallet/providers/commerce_controller.dart';
import '../providers/menu_controller.dart';
import '../widgets/item_detail_sheet.dart';
import '../widgets/menu_item_card.dart';
import 'meal_detail_screen.dart';

/// Home / Menu Screen styled with Stitch Menu Screen:
/// - Clean greeting header with date, wallet pill, notification bell, & address picker
/// - Breakfast / Lunch / Dinner pill selector with active subscription dot
/// - Glassmorphic mustard nutrition summary card (links to MealDetailScreen)
/// - Subscription CTA + Stitch "Skip Tomorrow's Food" cancellation banner
/// - Airy Stitch dish tiles with Nutrient Rate badges & kcal column
class MenuScreen extends ConsumerStatefulWidget {
  const MenuScreen({super.key});

  @override
  ConsumerState<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends ConsumerState<MenuScreen> {
  int _lastTabIndex = 0;
  bool _turnForward = true;
  bool _didAutoSelectInitialWindow = false;
  Timer? _cutoffTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _didAutoSelectInitialWindow) return;
      _didAutoSelectInitialWindow = true;
      final settings = ref.read(commerceControllerProvider).settings;
      final nextWindow = _nextOrderWindow(settings);
      if (ref.read(selectedMealTabProvider) != nextWindow.mealType) {
        ref.read(selectedMealTabProvider.notifier).state = nextWindow.mealType;
      }
    });
    _cutoffTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _cutoffTimer?.cancel();
    super.dispose();
  }

  String _greetingForTime() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  String _formattedTodayDate() {
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    final now = DateTime.now();
    return '${weekdays[now.weekday - 1]}, ${now.day} ${months[now.month - 1]}';
  }

  String _slotTiming(MealType mealType) {
    return switch (mealType) {
      MealType.breakfast => '8:15 AM - 8:45 AM',
      MealType.lunch => '1:00 PM - 1:30 PM',
      MealType.dinner => '8:15 PM - 8:45 PM',
    };
  }

  ({MealType mealType, DateTime date, DateTime cutoff}) _nextOrderWindow(
    AppSettings settings,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    for (final mealType in MealType.values) {
      final cutoff = settings.orderCutoffFor(today, mealType);
      if (now.isBefore(cutoff)) {
        return (mealType: mealType, date: today, cutoff: cutoff);
      }
    }
    final tomorrow = today.add(const Duration(days: 1));
    return (
      mealType: MealType.breakfast,
      date: tomorrow,
      cutoff: settings.orderCutoffFor(tomorrow, MealType.breakfast),
    );
  }

  ({MealType mealType, DateTime date, DateTime cutoff}) _windowForMeal(
    AppSettings settings,
    MealType mealType,
  ) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todayCutoff = settings.orderCutoffFor(today, mealType);
    if (now.isBefore(todayCutoff)) {
      return (mealType: mealType, date: today, cutoff: todayCutoff);
    }
    final tomorrow = today.add(const Duration(days: 1));
    return (
      mealType: mealType,
      date: tomorrow,
      cutoff: settings.orderCutoffFor(tomorrow, mealType),
    );
  }

  String _formatClock(DateTime value) {
    final suffix = value.hour >= 12 ? 'PM' : 'AM';
    final hour = value.hour % 12 == 0 ? 12 : value.hour % 12;
    return '${hour.toString()}:${value.minute.toString().padLeft(2, '0')} $suffix';
  }

  String _countdownTo(DateTime deadline) {
    final left = deadline.difference(DateTime.now());
    if (left.isNegative) return 'Cut-off passed';
    final hours = left.inHours;
    final minutes = left.inMinutes.remainder(60);
    return hours > 0 ? '${hours}h ${minutes}m left' : '${minutes}m left';
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final selectedTab = ref.watch(selectedMealTabProvider);
    if (selectedTab.index != _lastTabIndex) {
      _turnForward = selectedTab.index > _lastTabIndex;
      _lastTabIndex = selectedTab.index;
    }
    final menuAsync = ref.watch(filteredMenuItemsProvider);
    final commerce = ref.watch(commerceControllerProvider);
    final nextWindow = _windowForMeal(commerce.settings, selectedTab);
    final activeMeal = selectedTab;

    final firstName = authState.session.profile?.firstName ?? 'Student';
    final defaultAddress = authState.session.defaultAddress;
    final menuItems = menuAsync.valueOrNull ?? const <MenuItem>[];
    final subscribableItems =
        menuItems.where((item) => item.isAvailable).toList();
    final activeSub = commerce.subscriptionFor(activeMeal);
    final activeTomorrowSubs = commerce.activeTomorrowSubscriptions;
    final selectedTomorrowCancelled = commerce.tomorrowCancelledFor(activeMeal);
    final selectedTomorrowOrder = commerce.tomorrowOrderFor(activeMeal);

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _MenuHeader(
            dateLabel: _formattedTodayDate(),
            greeting: '${_greetingForTime()}, $firstName 👋',
            address: defaultAddress,
            walletBalance: commerce.summary.balance,
            unreadNotifications: commerce.unreadNotificationsCount,
            onAddressTap: () => _showAddressPicker(
              context,
              ref,
              authState.session.addresses,
            ),
            onWalletTap: () => selectShellTab(ref, 2),
            onNotificationTap: () => _showNotificationsSheet(context, ref),
          ),
          _MealTabBar(
            selected: activeMeal,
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
                  final avgNutrientRate = summaryItems.isEmpty
                      ? 8.5
                      : summaryItems.fold<double>(
                            0,
                            (s, i) => s + computeItemNutrientRate(i),
                          ) /
                          summaryItems.length;
                  final hasAnySubscribedPlan = commerce.subscriptions.any(
                    (s) => s.status == SubscriptionStatus.active,
                  );

                  return AnimatedSwitcher(
                    duration: const Duration(milliseconds: 420),
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) {
                      final isIncoming = child.key == ValueKey(selectedTab);
                      return AnimatedBuilder(
                        animation: animation,
                        child: child,
                        builder: (_, builtChild) {
                          // Book-opening 3D page turn around the spine
                          final progress = animation.value;
                          final rawAngle = isIncoming
                              ? (1.0 - progress) * (math.pi / 2.4)
                              : (1.0 - progress) * -(math.pi / 2.4);
                          final angle = _turnForward ? rawAngle : -rawAngle;
                          return Transform(
                            alignment: _turnForward
                                ? Alignment.centerLeft
                                : Alignment.centerRight,
                            transform: Matrix4.identity()
                              ..setEntry(3, 2, 0.0012)
                              ..rotateY(angle),
                            child: Opacity(
                              opacity: progress.clamp(0.0, 1.0),
                              child: builtChild,
                            ),
                          );
                        },
                      );
                    },
                    child: ListView(
                      key: ValueKey(selectedTab),
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.screenPadding,
                        12,
                        AppSpacing.screenPadding,
                        AppSpacing.lg,
                      ),
                      children: [
                        if (commerce.hasInsufficientBalanceIssue)
                          _InsufficientWalletBanner(
                            balance: commerce.summary.balance,
                            dailyBurn: commerce.activeDailyBurn,
                            onRecharge: () => selectShellTab(ref, 2),
                          ),
                        _OrderDeadlineBanner(
                          mealType: activeMeal,
                          isTomorrow: nextWindow.date.day != DateTime.now().day,
                          deadline: nextWindow.cutoff,
                          deadlineLabel: _formatClock(nextWindow.cutoff),
                          countdown: _countdownTo(nextWindow.cutoff),
                        ),
                        const SizedBox(height: 14),
                        if (defaultAddress == null) ...[
                          _AddressRequiredCard(
                            onTap: () => showAddressSetupSheet(context, ref),
                          ),
                          const SizedBox(height: 14),
                        ],
                        _MealSummaryCard(
                          mealType: activeMeal,
                          totalKcal: totalKcal,
                          totalProtein: totalProtein,
                          avgNutrientRate: avgNutrientRate,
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
                        if (hasAnySubscribedPlan ||
                            selectedTomorrowCancelled != null) ...[
                          const SizedBox(height: 14),
                          _StitchSkipTomorrowCard(
                            mealType: activeMeal,
                            selectedOrder: selectedTomorrowOrder,
                            selectedCancelled: selectedTomorrowCancelled,
                            activeSubs: activeTomorrowSubs,
                            onCancelTap: () => showCancelTomorrowMealsSheet(
                              context,
                              ref,
                              initialMeal: activeMeal,
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                '${nextWindow.date.day == DateTime.now().day ? 'Today\'s' : 'Tomorrow\'s'} ${activeMeal.displayName} Menu',
                                style: AppTheme.cardTitle,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.surfaceContainer,
                                borderRadius: BorderRadius.circular(
                                  AppSpacing.chipRadius,
                                ),
                              ),
                              child: Text(
                                '${items.length} items',
                                style: AppTheme.labelSmall,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        ...items.map(
                          (item) => Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: _StitchMenuTile(
                              item: item,
                              onTap: () => showItemDetailBottomSheet(
                                context,
                                ref,
                                item: item,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        _DeliveryReminderCard(
                          address: defaultAddress,
                          slotTiming: _slotTiming(activeMeal),
                          onChangeTap: () => _showAddressPicker(
                            context,
                            ref,
                            authState.session.addresses,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Nutrition values (calories & protein) are approximate per serving.',
                          style: AppTheme.caption,
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
          if (menuAsync.hasValue)
            _StickySubscribeBar(
              child: _CategorySubscribeCta(
                mealType: activeMeal,
                subscription: activeSub,
                price: subscribableItems.isEmpty
                    ? null
                    : subscribableItems.first.price,
                hasAddress: defaultAddress != null,
                onSubscribe: subscribableItems.isEmpty
                    ? null
                    : () {
                        if (defaultAddress == null) {
                          showAddressSetupSheet(context, ref);
                          return;
                        }
                        _showFixedMealSubscribeSheet(
                          context,
                          ref,
                          mealType: activeMeal,
                          items: subscribableItems,
                        );
                      },
                onResume: activeSub == null
                    ? null
                    : () async {
                        await ref
                            .read(commerceControllerProvider.notifier)
                            .resumeSubscription(activeSub.id);
                      },
                onManage: activeSub == null ? null : () => selectShellTab(ref, 1),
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
      useSafeArea: true,
      backgroundColor: AppColors.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder: (sheetCtx, scrollController) => _FixedMealSubscribeSheetBody(
          mealType: mealType,
          items: items,
          anchorItem: planAnchorItem,
          parentContext: context,
          scrollController: scrollController,
        ),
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
      isScrollControlled: true,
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
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Delivering to', style: AppTheme.sectionHeading),
                const SizedBox(height: 12),
                if (addresses.isEmpty)
                  Text(
                    'No saved addresses yet.',
                    style:
                        AppTheme.body.copyWith(color: AppColors.textSecondary),
                  )
                else
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(ctx).size.height * 0.45,
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: addresses
                            .map(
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
                                subtitle: Text(
                                  addr.fullFormatted,
                                  style: AppTheme.caption,
                                ),
                                onTap: () {
                                  ref
                                      .read(authControllerProvider.notifier)
                                      .setDefaultAddress(addr.id);
                                  Navigator.of(ctx).pop();
                                },
                              ),
                            )
                            .toList(),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.of(ctx).pop();
                    showAddressSetupSheet(context, ref);
                  },
                  icon: const Icon(Icons.add_location_alt_outlined, size: 18),
                  label: Text(
                    addresses.isEmpty
                        ? 'Add delivery address'
                        : 'Add another address',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primaryDark,
                    side: const BorderSide(color: AppColors.primaryFixed),
                    backgroundColor: AppColors.primaryTint,
                    minimumSize: const Size(double.infinity, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _MenuHeader extends StatelessWidget {
  const _MenuHeader({
    required this.dateLabel,
    required this.greeting,
    required this.address,
    required this.walletBalance,
    required this.unreadNotifications,
    required this.onAddressTap,
    required this.onWalletTap,
    required this.onNotificationTap,
  });

  final String dateLabel;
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
        14,
        AppSpacing.screenPadding,
        10,
      ),
      color: AppColors.background,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dateLabel,
                      style: AppTheme.labelSmall.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      greeting,
                      style: AppTheme.sectionHeading.copyWith(fontSize: 20),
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
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.cardSurface,
                    borderRadius:
                        BorderRadius.circular(AppSpacing.chipRadius),
                    border: Border.all(
                      color: AppColors.border.withValues(alpha: 0.6),
                    ),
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
                      width: 40,
                      height: 40,
                      decoration: const BoxDecoration(
                        color: AppColors.surfaceContainer,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.notifications_none_rounded,
                        size: 20,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    if (unreadNotifications > 0)
                      Positioned(
                        top: 8,
                        right: 8,
                        child: Container(
                          width: 8,
                          height: 8,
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
          const SizedBox(height: 8),
          InkWell(
            onTap: onAddressTap,
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                children: [
                  const Icon(
                    Icons.location_on_rounded,
                    size: 16,
                    color: AppColors.primaryDark,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      address != null
                          ? '${address!.label.displayName}: ${address!.shortSummary}'
                          : 'Select PG delivery address',
                      style: AppTheme.caption.copyWith(
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Icon(
                    Icons.keyboard_arrow_down_rounded,
                    size: 19,
                    color: AppColors.textSecondary,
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
        6,
        AppSpacing.screenPadding,
        4,
      ),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          children: MealType.values.map((tab) {
            final isSelected = tab == selected;
            final sub = commerce.subscriptionFor(tab);
            final isActiveSub = sub?.status == SubscriptionStatus.active;
            return Expanded(
              child: Padding(
                padding: EdgeInsets.only(
                  right: tab != MealType.dinner ? 6 : 0,
                ),
                child: InkWell(
                  onTap: () => onSelect(tab),
                  borderRadius: BorderRadius.circular(9),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? AppColors.primary
                          : AppColors.background,
                      borderRadius: BorderRadius.circular(9),
                      boxShadow: isSelected
                          ? const [
                              BoxShadow(
                                color: AppColors.cardShadow,
                                blurRadius: 4,
                                offset: Offset(0, 1),
                              ),
                            ]
                          : null,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          tab.displayName,
                          style: AppTheme.body.copyWith(
                            fontWeight: FontWeight.w600,
                            color: isSelected
                                ? const Color(0xFF271900)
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
              ),
            );
          }).toList(),
        ),
      ),
    );
  }
}

/// Stitch dish list row with 64x64 thumbnail, veg badge, Nutrient Rate pill, & kcal column.
class _StitchMenuTile extends StatelessWidget {
  const _StitchMenuTile({
    required this.item,
    required this.onTap,
  });

  final MenuItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fallbackIcon = switch (item.mealType) {
      MealType.breakfast => Icons.free_breakfast_rounded,
      MealType.lunch => Icons.lunch_dining_rounded,
      MealType.dinner => Icons.dinner_dining_rounded,
    };
    final rate = computeItemNutrientRate(item);
    final isHighRate = rate >= 8.2;

    return Opacity(
      opacity: item.isAvailable ? 1.0 : 0.62,
      child: Material(
        color: AppColors.cardSurface.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.border.withValues(alpha: 0.45),
              ),
              boxShadow: const [
                BoxShadow(
                  color: AppColors.cardShadow,
                  blurRadius: 8,
                  offset: Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 64,
                    height: 64,
                    color: AppColors.surfaceContainer,
                    child: item.imageUrl != null && item.imageUrl!.isNotEmpty
                        ? Image.network(
                            item.imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => Icon(
                              fallbackIcon,
                              size: 28,
                              color: AppColors.primaryDark,
                            ),
                          )
                        : Icon(
                            fallbackIcon,
                            size: 28,
                            color: AppColors.primaryDark,
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          VegNonVegMark(isVeg: item.isVeg, size: 13),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              item.name,
                              style: AppTheme.cardTitle.copyWith(fontSize: 15),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 3),
                      Text(
                        item.servingQty,
                        style: AppTheme.caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 6),
                      if (!item.isAvailable)
                        Text(
                          'Currently unavailable',
                          style: AppTheme.labelSmall.copyWith(
                            color: AppColors.error,
                          ),
                        )
                      else
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: isHighRate
                                ? AppColors.success.withValues(alpha: 0.10)
                                : AppColors.primaryFixed
                                    .withValues(alpha: 0.50),
                            borderRadius:
                                BorderRadius.circular(AppSpacing.chipRadius),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.eco_rounded,
                                size: 12,
                                color: isHighRate
                                    ? AppColors.success
                                    : AppColors.primaryDark,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Nutrient Rate ${rate.toStringAsFixed(1)}/10',
                                style: AppTheme.labelSmall.copyWith(
                                  color: isHighRate
                                      ? AppColors.success
                                      : AppColors.primaryDark,
                                  fontSize: 10.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${item.calories}',
                      style: AppTheme.cardTitle.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'kcal',
                      style: AppTheme.caption,
                    ),
                  ],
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

class _StitchSkipTomorrowCard extends StatelessWidget {
  const _StitchSkipTomorrowCard({
    required this.mealType,
    required this.selectedOrder,
    required this.selectedCancelled,
    required this.activeSubs,
    required this.onCancelTap,
  });

  final MealType mealType;
  final MealOrder? selectedOrder;
  final MealOrder? selectedCancelled;
  final List<MealSubscription> activeSubs;
  final VoidCallback onCancelTap;

  @override
  Widget build(BuildContext context) {
    final isSelectedCancelled = selectedCancelled != null;
    final hasAnyRemainingToCancel = activeSubs.isNotEmpty;
    final totalSavable =
        activeSubs.fold<int>(0, (sum, s) => sum + s.dailyPrice);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSelectedCancelled
              ? AppColors.border.withValues(alpha: 0.6)
              : AppColors.primary.withValues(alpha: 0.7),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isSelectedCancelled
                  ? AppColors.surfaceContainer
                  : AppColors.primaryFixed.withValues(alpha: 0.6),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isSelectedCancelled
                  ? Icons.event_available_outlined
                  : Icons.event_busy_rounded,
              size: 20,
              color: isSelectedCancelled
                  ? AppColors.textSecondary
                  : AppColors.primaryDark,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isSelectedCancelled
                      ? 'Tomorrow\'s ${mealType.displayName} Skipped'
                      : 'Skip Tomorrow\'s Food',
                  style: AppTheme.body.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 2),
                Text(
                  isSelectedCancelled
                      ? 'Cancelled before cut-off • No wallet deduction'
                      : selectedOrder != null
                          ? 'Scheduled: ${selectedOrder!.itemName} • Save ₹$totalSavable if skipping'
                          : 'Going out tomorrow? Cancel meals before cut-off & save ₹$totalSavable',
                  style: AppTheme.caption,
                ),
              ],
            ),
          ),
          if (hasAnyRemainingToCancel) ...[
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: onCancelTap,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: const Color(0xFF271900),
                elevation: 0,
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                minimumSize: const Size(0, 36),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(
                isSelectedCancelled ? 'Manage' : 'Cancel Food',
                style: AppTheme.labelSmall.copyWith(
                  color: const Color(0xFF271900),
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Glassmorphic Mustard Summary Card matching Stitch `menu_screen/code.html`.
class _MealSummaryCard extends StatelessWidget {
  const _MealSummaryCard({
    required this.mealType,
    required this.totalKcal,
    required this.totalProtein,
    required this.avgNutrientRate,
    required this.subscription,
    required this.onTap,
  });

  final MealType mealType;
  final int totalKcal;
  final int totalProtein;
  final double avgNutrientRate;
  final MealSubscription? subscription;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isSubActive = subscription?.status == SubscriptionStatus.active;

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Material(
          color: AppColors.primaryFixed.withValues(alpha: 0.28),
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: AppColors.primaryFixed.withValues(alpha: 0.55),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: AppColors.cardShadow,
                    blurRadius: 10,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(
                              Icons.restaurant_menu_rounded,
                              size: 18,
                              color: AppColors.primaryDark,
                            ),
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                'TODAY\'S ${mealType.displayName.toUpperCase()}',
                                style: AppTheme.labelSmall.copyWith(
                                  color: AppColors.primaryDark,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.cardSurface.withValues(alpha: 0.90),
                          borderRadius:
                              BorderRadius.circular(AppSpacing.chipRadius),
                          boxShadow: const [
                            BoxShadow(
                              color: AppColors.cardShadow,
                              blurRadius: 4,
                              offset: Offset(0, 1),
                            ),
                          ],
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
                                    : AppColors.success,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              isSubActive ? 'Plan Active' : 'Cooked Fresh',
                              style: AppTheme.labelSmall.copyWith(
                                color: AppColors.success,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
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
                      const SizedBox(width: 10),
                      Expanded(
                        child: _SummaryMiniTile(
                          label: 'Nutrient',
                          value: avgNutrientRate.toStringAsFixed(1),
                          unit: '/10',
                          valueColor: AppColors.success,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.eco_outlined,
                            size: 15,
                            color: AppColors.primaryDark,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            'Balanced PG hostel meal',
                            style: AppTheme.caption.copyWith(
                              color: AppColors.textSecondary,
                            ),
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
    this.valueColor,
  });

  final String label;
  final String value;
  final String unit;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.cardSurface.withValues(alpha: 0.84),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTheme.caption.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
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
                style: AppTheme.labelSmall.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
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
              color: Color(0xFF271900),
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
          const SizedBox(width: 8),
          InkWell(
            onTap: onChangeTap,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: AppColors.cardSurface,
                borderRadius: BorderRadius.circular(8),
                boxShadow: const [
                  BoxShadow(
                    color: AppColors.cardShadow,
                    blurRadius: 4,
                    offset: Offset(0, 1),
                  ),
                ],
              ),
              child: Text(
                'Modify',
                style: AppTheme.labelSmall.copyWith(
                  color: AppColors.primaryDark,
                  fontWeight: FontWeight.w600,
                ),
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
    required this.price,
    required this.hasAddress,
    required this.onSubscribe,
    required this.onResume,
    required this.onManage,
  });

  final MealType mealType;
  final MealSubscription? subscription;
  final int? price;
  final bool hasAddress;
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
      label: hasAddress
          ? 'Subscribe to ${mealType.displayName}${price == null ? '' : ' · ₹$price/day'}'
          : 'Add your PG address to subscribe',
      icon: Icons.autorenew_rounded,
      onPressed: onSubscribe,
    );
  }
}

class _StickySubscribeBar extends StatelessWidget {
  const _StickySubscribeBar({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenPadding,
        10,
        AppSpacing.screenPadding,
        10,
      ),
      decoration: const BoxDecoration(
        color: AppColors.cardSurface,
        border: Border(top: BorderSide(color: AppColors.border)),
        boxShadow: [
          BoxShadow(
            color: AppColors.cardShadow,
            blurRadius: 10,
            offset: Offset(0, -2),
          ),
        ],
      ),
      child: SafeArea(top: false, child: child),
    );
  }
}

class _AddressRequiredCard extends StatelessWidget {
  const _AddressRequiredCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.primaryTint,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            border: Border.all(color: AppColors.primaryFixed),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            children: [
              const Icon(Icons.location_on_outlined, color: AppColors.primaryDark),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Add your PG address to start', style: AppTheme.cardTitle),
                    Text(
                      'Save a delivery address before subscribing to meals.',
                      style: AppTheme.caption,
                    ),
                  ],
                ),
              ),
              const Icon(Icons.arrow_forward_rounded, color: AppColors.primaryDark),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrderDeadlineBanner extends StatelessWidget {
  const _OrderDeadlineBanner({
    required this.mealType,
    required this.isTomorrow,
    required this.deadline,
    required this.deadlineLabel,
    required this.countdown,
  });

  final MealType mealType;
  final bool isTomorrow;
  final DateTime deadline;
  final String deadlineLabel;
  final String countdown;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label:
          'Order deadline for ${mealType.displayName}: $deadlineLabel, $countdown',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.surfaceAlt,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            const Icon(
              Icons.schedule_outlined,
              size: 18,
              color: AppColors.primaryDark,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${isTomorrow ? "Tomorrow's" : "Today's"} ${mealType.displayName}: order before $deadlineLabel',
                style: AppTheme.body.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            Text(
              countdown,
              style: AppTheme.caption.copyWith(color: AppColors.primaryDark),
            ),
          ],
        ),
      ),
    );
  }
}

class _FixedMealSubscribeSheetBody extends ConsumerStatefulWidget {
  const _FixedMealSubscribeSheetBody({
    required this.mealType,
    required this.items,
    required this.anchorItem,
    required this.parentContext,
    required this.scrollController,
  });

  final MealType mealType;
  final List<MenuItem> items;
  final MenuItem anchorItem;
  final BuildContext parentContext;
  final ScrollController scrollController;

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
                ? '${widget.mealType.displayName} subscription is active.'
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
        controller: widget.scrollController,
        padding: EdgeInsets.fromLTRB(
          AppSpacing.screenPadding,
          14,
          AppSpacing.screenPadding,
          MediaQuery.of(context).viewInsets.bottom +
              MediaQuery.of(context).viewPadding.bottom +
              AppSpacing.md,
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
                        'Fixed menu',
                        style: AppTheme.caption.copyWith(
                          color: AppColors.primaryDark,
                          fontWeight: FontWeight.w600,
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
                  onSelected: (_) => setState(() => _startTomorrow = true),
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
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              children: [
                ChoiceChip(
                  label: const Text('Ongoing'),
                  selected: _durationDays == null,
                  onSelected: (_) => setState(() => _durationDays = null),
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
                        'Your wallet balance is low. Add money so future meals can be confirmed automatically.',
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
