import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_buttons.dart';
import '../../../widgets/app_text_field.dart';
import '../../../widgets/brand_widgets.dart';
import '../../auth/providers/auth_controller.dart';
import '../../wallet/providers/commerce_controller.dart';
import '../providers/admin_controller.dart';
import '../widgets/support_ticket_card.dart';

/// Full Admin Control Center connected directly to Supabase Postgres & RPCs:
/// - Overview, daily order generation & system settings
/// - Menu CRUD & live availability toggles
/// - Daily orders & student subscriptions management
/// - Users, wallet adjustments & payment verification
/// - Dynamic Admin allowlist & role assignment (deciding who can be admin)
class AdminScreen extends ConsumerWidget {
  const AdminScreen({super.key, this.showBackButton = false});

  final bool showBackButton;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = ref.watch(authControllerProvider).session;
    final adminState = ref.watch(adminControllerProvider);

    if (!session.isAdmin) {
      return Scaffold(
        backgroundColor: AppColors.background,
        appBar: showBackButton
            ? AppBar(
                title: const Text('Admin Panel'),
                backgroundColor: AppColors.background,
              )
            : null,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.lock_outline_rounded,
                    size: 48,
                    color: AppColors.error,
                  ),
                  const SizedBox(height: 12),
                  Text('Admin Access Required', style: AppTheme.sectionHeading),
                  const SizedBox(height: 6),
                  Text(
                    'Only authorized admin accounts can open the Control Center.',
                    style: AppTheme.caption,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    final openTicketsCount = adminState.tickets
        .where((t) => t.status != SupportTicketStatus.resolved)
        .length;
    final unreadAlerts = ref
        .watch(commerceControllerProvider.select((s) => s.unreadNotificationsCount));

    return DefaultTabController(
      length: 6,
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StitchTopBar(
                title: 'Admin Panel',
                isRefreshing: adminState.isLoading || adminState.isMutating,
                trailing: Stack(
                  children: [
                    IconButton(
                      tooltip: 'Ticket & System Alerts',
                      onPressed: () {
                        final notifications =
                            ref.read(commerceControllerProvider).notifications;
                        ref
                            .read(commerceControllerProvider.notifier)
                            .markNotificationsRead();
                        showModalBottomSheet<void>(
                          context: context,
                          backgroundColor: AppColors.cardSurface,
                          shape: const RoundedRectangleBorder(
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(20),
                            ),
                          ),
                          builder: (_) => SafeArea(
                            top: false,
                            child: Padding(
                              padding:
                                  const EdgeInsets.all(AppSpacing.screenPadding),
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Admin Alerts',
                                    style: AppTheme.sectionHeading,
                                  ),
                                  const SizedBox(height: 10),
                                  if (notifications.isEmpty)
                                    Text(
                                      'No alerts yet. New support tickets appear here immediately.',
                                      style: AppTheme.caption,
                                    )
                                  else
                                    ConstrainedBox(
                                      constraints:
                                          const BoxConstraints(maxHeight: 320),
                                      child: ListView.separated(
                                        shrinkWrap: true,
                                        itemCount: notifications.length,
                                        separatorBuilder: (_, __) =>
                                            const Divider(height: 1),
                                        itemBuilder: (_, i) {
                                          final n = notifications[i];
                                          return ListTile(
                                            contentPadding: EdgeInsets.zero,
                                            leading: Icon(
                                              n.type ==
                                                      AppNotificationType
                                                          .supportTicket
                                                  ? Icons
                                                      .confirmation_number_outlined
                                                  : Icons
                                                      .notifications_active_outlined,
                                              color: AppColors.primaryDark,
                                            ),
                                            title: Text(
                                              n.title,
                                              style: AppTheme.body.copyWith(
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            subtitle: Text(
                                              n.body,
                                              style: AppTheme.caption,
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                      icon: const Icon(
                        Icons.notifications_none_rounded,
                        size: 21,
                      ),
                    ),
                    if (unreadAlerts > 0 || openTicketsCount > 0)
                      Positioned(
                        top: 10,
                        right: 10,
                        child: Container(
                          width: 9,
                          height: 9,
                          decoration: const BoxDecoration(
                            color: AppColors.error,
                            shape: BoxShape.circle,
                          ),
                        ),
                      ),
                  ],
                ),
                onBack: () {
                  if (showBackButton) {
                    Navigator.of(context).pop();
                  } else {
                    popShellTab(ref);
                  }
                },
                onRefresh: () =>
                    ref.read(adminControllerProvider.notifier).refresh(),
                onHome: () {
                  if (showBackButton) {
                    Navigator.of(context).popUntil((r) => r.isFirst);
                  }
                  goHomeShellTab(ref);
                },
              ),
              if (adminState.errorMessage != null)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.screenPadding,
                    vertical: 4,
                  ),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.errorContainer.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.error.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.error_outline_rounded,
                          color: AppColors.error,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            adminState.errorMessage!,
                            style: AppTheme.caption.copyWith(
                              color: AppColors.error,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, size: 16),
                          onPressed: () => ref
                              .read(adminControllerProvider.notifier)
                              .clearError(),
                          constraints: const BoxConstraints(),
                          padding: EdgeInsets.zero,
                        ),
                      ],
                    ),
                  ),
                ),
              Container(
                margin: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screenPadding,
                ),
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceAlt,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: TabBar(
                  isScrollable: true,
                  tabAlignment: TabAlignment.start,
                  indicatorSize: TabBarIndicatorSize.tab,
                  dividerColor: Colors.transparent,
                  indicator: BoxDecoration(
                    color: AppColors.primary,
                    borderRadius: BorderRadius.circular(9),
                    boxShadow: const [
                      BoxShadow(
                        color: AppColors.cardShadow,
                        blurRadius: 4,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  labelColor: AppColors.textPrimary,
                  unselectedLabelColor: AppColors.textSecondary,
                  labelStyle: AppTheme.caption.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                  unselectedLabelStyle: AppTheme.caption.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                  tabs: [
                    const Tab(text: 'Overview'),
                    const Tab(text: 'Menu'),
                    const Tab(text: 'Orders & Subs'),
                    const Tab(text: 'Users & Wallet'),
                    const Tab(text: 'Admins'),
                    Tab(
                      text: openTicketsCount > 0
                          ? 'Tickets ($openTicketsCount)'
                          : 'Tickets',
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: TabBarView(
                  children: [
                    _OverviewTab(snapshot: adminState.snapshot),
                    _MenuTab(snapshot: adminState.snapshot),
                    _OrdersAndSubsTab(snapshot: adminState.snapshot),
                    _UsersAndWalletsTab(snapshot: adminState.snapshot),
                    _AdminsAccessTab(
                      snapshot: adminState.snapshot,
                      currentUserId: session.userId,
                    ),
                    _SupportTicketsTab(tickets: adminState.tickets),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _OverviewTab extends ConsumerStatefulWidget {
  const _OverviewTab({required this.snapshot});

  final AdminDashboardSnapshot snapshot;

  @override
  ConsumerState<_OverviewTab> createState() => _OverviewTabState();
}

class _OverviewTabState extends ConsumerState<_OverviewTab> {
  final _cutoffCtrl = TextEditingController();
  final _minCtrl = TextEditingController();
  final _maxCtrl = TextEditingController();
  final _supportCtrl = TextEditingController();
  int? _syncedCutoff;
  int? _syncedMin;
  int? _syncedMax;
  String? _syncedSupport;

  @override
  void dispose() {
    _cutoffCtrl.dispose();
    _minCtrl.dispose();
    _maxCtrl.dispose();
    _supportCtrl.dispose();
    super.dispose();
  }

  void _syncFields(AdminDashboardSnapshot s) {
    final cutoff = s.settings.cutoffHours;
    final min = s.settings.topUpLimits.min;
    final max = s.settings.topUpLimits.max;
    final support = s.supportPhone;

    if (_syncedCutoff != cutoff &&
        (_syncedCutoff == null || _cutoffCtrl.text == '$_syncedCutoff')) {
      _cutoffCtrl.text = '$cutoff';
    }
    _syncedCutoff = cutoff;

    if (_syncedMin != min &&
        (_syncedMin == null || _minCtrl.text == '$_syncedMin')) {
      _minCtrl.text = '$min';
    }
    _syncedMin = min;

    if (_syncedMax != max &&
        (_syncedMax == null || _maxCtrl.text == '$_syncedMax')) {
      _maxCtrl.text = '$max';
    }
    _syncedMax = max;

    if (_syncedSupport != support &&
        (_syncedSupport == null || _supportCtrl.text == _syncedSupport)) {
      _supportCtrl.text = support;
    }
    _syncedSupport = support;
  }

  Future<void> _generateOrders(DateTime targetDate, String label) async {
    final count = await ref
        .read(adminControllerProvider.notifier)
        .generateDailyOrders(targetDate);
    if (!mounted) return;
    if (count != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Processed $count subscription order(s) for $label.'),
        ),
      );
    }
  }

  Future<void> _saveSettings() async {
    final cutoff = int.tryParse(_cutoffCtrl.text.trim());
    final minTop = int.tryParse(_minCtrl.text.trim());
    final maxTop = int.tryParse(_maxCtrl.text.trim());
    final support = _supportCtrl.text.trim();
    if (cutoff == null ||
        minTop == null ||
        maxTop == null ||
        cutoff < 0 ||
        minTop < 1 ||
        maxTop < minTop ||
        support.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter valid numeric limits and phone.')),
      );
      return;
    }

    final ok = await ref.read(adminControllerProvider.notifier).updateSettings(
          cutoffHours: cutoff,
          minTopUp: minTop,
          maxTopUp: maxTop,
          supportPhone: support,
        );
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('System settings saved to Supabase.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.snapshot;
    _syncFields(s);

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final todayOrders = s.orders.where((o) {
      final d = o.order.orderDate;
      return d.year == today.year && d.month == today.month && d.day == today.day;
    }).toList();
    final activeSubs = s.subscriptions
        .where((sub) => sub.subscription.status == SubscriptionStatus.active)
        .length;
    final confirmedRevenue = todayOrders
        .where((o) =>
            o.order.status == MealOrderStatus.confirmed ||
            o.order.status == MealOrderStatus.delivered)
        .fold<int>(0, (sum, o) => sum + o.order.total);
    final adminCount =
        s.users.where((u) => u.role == UserRole.admin).length;
    final planRatio = s.subscriptions.isEmpty
        ? 0.0
        : (activeSubs / s.subscriptions.length).clamp(0.0, 1.0);

    return RefreshIndicator(
      onRefresh: () => ref.read(adminControllerProvider.notifier).refresh(),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.screenPadding,
          AppSpacing.xs,
          AppSpacing.screenPadding,
          AppSpacing.lg,
        ),
        children: [
          // Stitch Kitchen Shift Status Banner
          _StitchCard(
            padding: const EdgeInsets.all(14),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              runSpacing: 10,
              spacing: 10,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(
                        color: AppColors.success,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.successLight.withValues(alpha: 0.6),
                            blurRadius: 6,
                            spreadRadius: 1,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('Kitchen Active', style: AppTheme.cardTitle),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceAlt,
                        borderRadius: BorderRadius.circular(
                          AppSpacing.chipRadius,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.account_balance_wallet_rounded,
                            size: 14,
                            color: AppColors.primaryDark,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            '₹$confirmedRevenue',
                            style: AppTheme.labelSmall.copyWith(
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.textPrimary,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        minimumSize: const Size(0, 34),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      onPressed: () => _generateOrders(today, 'today'),
                      icon: const Icon(Icons.play_arrow_rounded, size: 16),
                      label: Text(
                        'Run Today',
                        style: AppTheme.caption.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 2x2 Key Ops KPI Grid
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  label: 'Total Users',
                  value: '${s.users.length}',
                  subtitle: '$adminCount admin(s)',
                  badgeText: '$adminCount Admin',
                  icon: Icons.group_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  label: 'Active Plans',
                  value: '$activeSubs',
                  subtitle: 'of ${s.subscriptions.length} total',
                  progress: planRatio,
                  icon: Icons.autorenew_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _StatCard(
                  label: 'Today Orders',
                  value: '${todayOrders.length}',
                  subtitle: 'across all slots',
                  icon: Icons.receipt_long_rounded,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatCard(
                  label: 'Today Value',
                  value: '₹$confirmedRevenue',
                  subtitle: 'confirmed meals',
                  icon: Icons.currency_rupee_rounded,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Daily Kitchen Order Run Card
          _StitchCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Daily Kitchen Order Run', style: AppTheme.cardTitle),
                const SizedBox(height: 4),
                Text(
                  'Trigger backend daily order creation and wallet deductions for all active subscriptions.',
                  style: AppTheme.caption,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: PrimaryButton(
                        label: 'Run Today',
                        icon: Icons.play_arrow_rounded,
                        onPressed: () => _generateOrders(today, 'today'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: SecondaryButton(
                        label: 'Run Tomorrow',
                        icon: Icons.fast_forward_rounded,
                        onPressed: () => _generateOrders(tomorrow, 'tomorrow'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Platform Settings Card
          _StitchCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Platform Settings', style: AppTheme.cardTitle),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        label: 'Cutoff Hours',
                        controller: _cutoffCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppTextField(
                        label: 'Support Phone',
                        controller: _supportCtrl,
                        keyboardType: TextInputType.phone,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: AppTextField(
                        label: 'Min Top-up (₹)',
                        controller: _minCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: AppTextField(
                        label: 'Max Top-up (₹)',
                        controller: _maxCtrl,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SecondaryButton(
                  label: 'Save Settings',
                  icon: Icons.save_outlined,
                  onPressed: _saveSettings,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MenuTab extends ConsumerStatefulWidget {
  const _MenuTab({required this.snapshot});

  final AdminDashboardSnapshot snapshot;

  @override
  ConsumerState<_MenuTab> createState() => _MenuTabState();
}

class _MenuTabState extends ConsumerState<_MenuTab> {
  MealType? _filter;

  void _openItemEditor([MenuItem? item]) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _MenuItemEditorSheet(existing: item),
    );
  }

  Future<void> _confirmDelete(MenuItem item) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (dlg) => AlertDialog(
        backgroundColor: AppColors.cardSurface,
        title: Text('Delete Dish?', style: AppTheme.sectionHeading),
        content: Text(
          'Remove "${item.name}" from menu_items? Existing historical orders still block deletion if referenced.',
          style: AppTheme.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlg).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(dlg).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (yes == true) {
      await ref.read(adminControllerProvider.notifier).deleteMenuItem(item.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _filter == null
        ? widget.snapshot.menuItems
        : widget.snapshot.menuItems
            .where((m) => m.mealType == _filter)
            .toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screenPadding,
            vertical: 4,
          ),
          child: Row(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _FilterPill(
                        label: 'All',
                        selected: _filter == null,
                        onTap: () => setState(() => _filter = null),
                      ),
                      const SizedBox(width: 6),
                      ...MealType.values.map(
                        (t) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: _FilterPill(
                            label: t.displayName,
                            selected: _filter == t,
                            onTap: () => setState(() => _filter = t),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.textPrimary,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  minimumSize: const Size(0, 38),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: () => _openItemEditor(),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add Dish'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenPadding,
              AppSpacing.xs,
              AppSpacing.screenPadding,
              AppSpacing.lg,
            ),
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(height: 10),
            itemBuilder: (_, i) {
              final item = items[i];
              return _StitchCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        VegNonVegMark(isVeg: item.isVeg, size: 14),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(item.name, style: AppTheme.cardTitle),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.primaryTint,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '₹${item.price}',
                            style: AppTheme.caption.copyWith(
                              color: AppColors.primaryDark,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Switch.adaptive(
                          value: item.isAvailable,
                          activeThumbColor: AppColors.primaryDark,
                          activeTrackColor: AppColors.primaryFixed,
                          materialTapTargetSize: MaterialTapTargetSize.padded,
                          onChanged: (val) {
                            HapticFeedback.selectionClick();
                            ref
                                .read(adminControllerProvider.notifier)
                                .toggleMenuAvailability(item.id, val);
                          },
                        ),
                      ],
                    ),
                    Text(
                      '${item.mealType.displayName} • ${item.servingQty} • ${item.calories} kcal / ${item.proteinG}g P',
                      style: AppTheme.caption,
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.textPrimary,
                            side: const BorderSide(color: AppColors.border),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            minimumSize: const Size(0, 36),
                            tapTargetSize: MaterialTapTargetSize.padded,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () => _openItemEditor(item),
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: const Text('Edit'),
                        ),
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.error,
                            side: BorderSide(
                              color: AppColors.error.withValues(alpha: 0.35),
                            ),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),
                            minimumSize: const Size(0, 36),
                            tapTargetSize: MaterialTapTargetSize.padded,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () => _confirmDelete(item),
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 16,
                          ),
                          label: const Text('Delete'),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _MenuItemEditorSheet extends ConsumerStatefulWidget {
  const _MenuItemEditorSheet({this.existing});

  final MenuItem? existing;

  @override
  ConsumerState<_MenuItemEditorSheet> createState() =>
      _MenuItemEditorSheetState();
}

class _MenuItemEditorSheetState extends ConsumerState<_MenuItemEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _servingCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _calCtrl;
  late final TextEditingController _proteinCtrl;
  late final TextEditingController _imageCtrl;
  late MealType _mealType;
  late bool _isVeg;
  late bool _isAvailable;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _servingCtrl = TextEditingController(text: e?.servingQty ?? '');
    _priceCtrl = TextEditingController(text: e != null ? '${e.price}' : '');
    _calCtrl = TextEditingController(text: e != null ? '${e.calories}' : '350');
    _proteinCtrl =
        TextEditingController(text: e != null ? '${e.proteinG}' : '14');
    _imageCtrl = TextEditingController(text: e?.imageUrl ?? '');
    _mealType = e?.mealType ?? MealType.breakfast;
    _isVeg = e?.isVeg ?? true;
    _isAvailable = e?.isAvailable ?? true;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _servingCtrl.dispose();
    _priceCtrl.dispose();
    _calCtrl.dispose();
    _proteinCtrl.dispose();
    _imageCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final ok = await ref.read(adminControllerProvider.notifier).saveMenuItem(
          id: widget.existing?.id,
          name: _nameCtrl.text,
          mealType: _mealType,
          isVeg: _isVeg,
          servingQty: _servingCtrl.text,
          calories: int.parse(_calCtrl.text.trim()),
          proteinG: int.parse(_proteinCtrl.text.trim()),
          carbsG: widget.existing?.carbsG ?? 0,
          fatG: widget.existing?.fatG ?? 0,
          price: int.parse(_priceCtrl.text.trim()),
          imageUrl: _imageCtrl.text,
          isAvailable: _isAvailable,
          sortOrder: widget.existing?.sortOrder ?? 99,
        );
    if (ok && mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screenPadding,
        AppSpacing.screenPadding,
        AppSpacing.screenPadding,
        MediaQuery.of(context).viewInsets.bottom + AppSpacing.screenPadding,
      ),
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.existing == null ? 'Add Menu Item' : 'Edit Menu Item',
                style: AppTheme.sectionHeading,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<MealType>(
                initialValue: _mealType,
                decoration: const InputDecoration(
                  labelText: 'Meal Category',
                  border: OutlineInputBorder(),
                ),
                items: MealType.values
                    .map(
                      (t) => DropdownMenuItem(
                        value: t,
                        child: Text(t.displayName),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _mealType = v);
                },
              ),
              const SizedBox(height: 10),
              AppTextField(
                label: 'Dish Name',
                controller: _nameCtrl,
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Dish name required' : null,
              ),
              const SizedBox(height: 10),
              AppTextField(
                label: 'Serving / Description',
                controller: _servingCtrl,
                validator: (v) =>
                    (v ?? '').trim().isEmpty ? 'Description required' : null,
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: AppTextField(
                      label: 'Price (₹)',
                      controller: _priceCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      validator: (v) => (int.tryParse(v ?? '') ?? 0) <= 0
                          ? 'Enter valid price'
                          : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppTextField(
                      label: 'Calories',
                      controller: _calCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppTextField(
                      label: 'Protein (g)',
                      controller: _proteinCtrl,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              AppTextField(
                label: 'Image URL (optional)',
                controller: _imageCtrl,
              ),
              Row(
                children: [
                  Expanded(
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Veg', style: AppTheme.body),
                      value: _isVeg,
                      onChanged: (v) => setState(() => _isVeg = v),
                    ),
                  ),
                  Expanded(
                    child: SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('Available', style: AppTheme.body),
                      value: _isAvailable,
                      onChanged: (v) => setState(() => _isAvailable = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              PrimaryButton(label: 'Save Dish', onPressed: _save),
            ],
          ),
        ),
      ),
    );
  }
}

class _OrdersAndSubsTab extends ConsumerStatefulWidget {
  const _OrdersAndSubsTab({required this.snapshot});

  final AdminDashboardSnapshot snapshot;

  @override
  ConsumerState<_OrdersAndSubsTab> createState() => _OrdersAndSubsTabState();
}

class _OrdersAndSubsTabState extends ConsumerState<_OrdersAndSubsTab> {
  int _section = 0; // 0 = Orders, 1 = Subscriptions
  MealOrderStatus? _statusFilter;

  Color _orderStatusColor(MealOrderStatus status) => switch (status) {
        MealOrderStatus.delivered => AppColors.success,
        MealOrderStatus.dispatched => AppColors.primaryDark,
        MealOrderStatus.confirmed => AppColors.primaryDark,
        MealOrderStatus.scheduled => AppColors.primary,
        MealOrderStatus.cancelled || MealOrderStatus.failed => AppColors.error,
      };

  Color _subStatusColor(SubscriptionStatus status) => switch (status) {
        SubscriptionStatus.active => AppColors.success,
        SubscriptionStatus.paused => AppColors.primaryDark,
        SubscriptionStatus.cancelled => AppColors.error,
      };

  @override
  Widget build(BuildContext context) {
    final orders = _statusFilter == null
        ? widget.snapshot.orders
        : widget.snapshot.orders
            .where((o) => o.order.status == _statusFilter)
            .toList();
    final subs = widget.snapshot.subscriptions;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screenPadding,
            vertical: 4,
          ),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: _SegmentButton(
                    label: 'Daily Orders (${widget.snapshot.orders.length})',
                    selected: _section == 0,
                    onTap: () => setState(() => _section = 0),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: _SegmentButton(
                    label: 'Subscriptions (${subs.length})',
                    selected: _section == 1,
                    onTap: () => setState(() => _section = 1),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_section == 0)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.screenPadding,
              vertical: 4,
            ),
            child: Row(
              children: [
                _FilterPill(
                  label: 'All',
                  selected: _statusFilter == null,
                  onTap: () => setState(() => _statusFilter = null),
                ),
                const SizedBox(width: 6),
                ...MealOrderStatus.values.map(
                  (st) => Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: _FilterPill(
                      label: st.displayName,
                      selected: _statusFilter == st,
                      onTap: () => setState(() => _statusFilter = st),
                    ),
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: _section == 0
              ? ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenPadding,
                    AppSpacing.xs,
                    AppSpacing.screenPadding,
                    AppSpacing.lg,
                  ),
                  itemCount: orders.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final view = orders[i];
                    final o = view.order;
                    final statusColor = _orderStatusColor(o.status);
                    return _StitchCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: statusColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${o.mealType.displayName}: ${o.itemName}',
                                  style: AppTheme.cardTitle,
                                ),
                              ),
                              _StatusBadge(
                                label: o.status.displayName,
                                color: statusColor,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${view.userName} (${view.userPhone}) • ₹${o.total} • ${o.orderDate.year}-${o.orderDate.month.toString().padLeft(2, '0')}-${o.orderDate.day.toString().padLeft(2, '0')}',
                            style: AppTheme.caption,
                          ),
                          if (view.addressSummary != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Deliver to: ${view.addressSummary}',
                              style: AppTheme.caption,
                            ),
                          ],
                          if (o.status == MealOrderStatus.confirmed ||
                              o.status == MealOrderStatus.scheduled) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 8,
                              children: [
                                if (o.status == MealOrderStatus.confirmed)
                                  OutlinedButton(
                                    onPressed: () => ref
                                        .read(adminControllerProvider.notifier)
                                        .updateOrderStatus(
                                          o.id,
                                          MealOrderStatus.delivered,
                                        ),
                                    child: const Text('Mark Delivered'),
                                  ),
                                TextButton(
                                  onPressed: () => ref
                                      .read(adminControllerProvider.notifier)
                                      .updateOrderStatus(
                                        o.id,
                                        MealOrderStatus.cancelled,
                                      ),
                                  child: const Text(
                                    'Cancel & Refund',
                                    style: TextStyle(color: AppColors.error),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenPadding,
                    AppSpacing.xs,
                    AppSpacing.screenPadding,
                    AppSpacing.lg,
                  ),
                  itemCount: subs.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final view = subs[i];
                    final s = view.subscription;
                    final statusColor = _subStatusColor(s.status);
                    return _StitchCard(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: statusColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  '${s.mealType.displayName} • ${s.itemName}',
                                  style: AppTheme.cardTitle,
                                ),
                              ),
                              _StatusBadge(
                                label: s.status.displayName,
                                color: statusColor,
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            '${view.userName} (${view.userPhone}) • ₹${s.dailyPrice}/day',
                            style: AppTheme.caption,
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              if (s.status == SubscriptionStatus.active)
                                TextButton(
                                  onPressed: () => ref
                                      .read(adminControllerProvider.notifier)
                                      .setSubscriptionStatus(
                                        s.id,
                                        SubscriptionStatus.paused,
                                      ),
                                  child: const Text('Pause'),
                                ),
                              if (s.status == SubscriptionStatus.paused ||
                                  s.status == SubscriptionStatus.cancelled)
                                TextButton(
                                  onPressed: () => ref
                                      .read(adminControllerProvider.notifier)
                                      .setSubscriptionStatus(
                                        s.id,
                                        SubscriptionStatus.active,
                                      ),
                                  child: const Text('Activate'),
                                ),
                              if (s.status != SubscriptionStatus.cancelled)
                                TextButton(
                                  onPressed: () => ref
                                      .read(adminControllerProvider.notifier)
                                      .setSubscriptionStatus(
                                        s.id,
                                        SubscriptionStatus.cancelled,
                                      ),
                                  child: const Text(
                                    'Cancel Plan',
                                    style: TextStyle(color: AppColors.error),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _UsersAndWalletsTab extends ConsumerStatefulWidget {
  const _UsersAndWalletsTab({required this.snapshot});

  final AdminDashboardSnapshot snapshot;

  @override
  ConsumerState<_UsersAndWalletsTab> createState() =>
      _UsersAndWalletsTabState();
}

class _UsersAndWalletsTabState extends ConsumerState<_UsersAndWalletsTab> {
  String _query = '';

  Future<void> _openAdjustWalletDialog(AdminUserSummary user) async {
    final amountCtrl = TextEditingController();
    final noteCtrl = TextEditingController(text: 'Cash/UPI received at mess');
    var isCredit = true;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlg) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          backgroundColor: AppColors.cardSurface,
          title: Text('Adjust Wallet (${user.name})', style: AppTheme.cardTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('Credit (+)'),
                      selected: isCredit,
                      onSelected: (_) => setDlgState(() => isCredit = true),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ChoiceChip(
                      label: const Text('Debit (-)'),
                      selected: !isCredit,
                      onSelected: (_) => setDlgState(() => isCredit = false),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amountCtrl,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(
                  labelText: 'Amount (₹)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Ledger Note',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dlg).pop(false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.textPrimary,
              ),
              onPressed: () => Navigator.of(dlg).pop(true),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true) return;
    final raw = int.tryParse(amountCtrl.text.trim()) ?? 0;
    if (raw <= 0) return;
    final delta = isCredit ? raw : -raw;
    await ref.read(adminControllerProvider.notifier).adjustUserWallet(
          userId: user.id,
          amount: delta,
          note: noteCtrl.text.trim(),
        );
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final users = q.isEmpty
        ? widget.snapshot.users
        : widget.snapshot.users
            .where(
              (u) =>
                  u.name.toLowerCase().contains(q) ||
                  u.phone.toLowerCase().contains(q),
            )
            .toList();
    final pendingPayments = widget.snapshot.payments
        .where((p) => p.payment.status == PaymentStatus.created)
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenPadding,
        AppSpacing.xs,
        AppSpacing.screenPadding,
        AppSpacing.lg,
      ),
      children: [
        TextField(
          onChanged: (v) => setState(() => _query = v),
          decoration: InputDecoration(
            hintText: 'Search student by name or mobile...',
            prefixIcon: const Icon(Icons.search_rounded),
            filled: true,
            fillColor: AppColors.cardSurface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        if (pendingPayments.isNotEmpty) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              Text('Pending Recharge Approvals', style: AppTheme.cardTitle),
              const SizedBox(width: 8),
              _StatusBadge(
                label: '${pendingPayments.length} Pending',
                color: AppColors.primaryDark,
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...pendingPayments.map(
            (p) => Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _StitchCard(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${p.userName} • ₹${p.payment.amount}',
                            style: AppTheme.cardTitle,
                          ),
                          Text(
                            '${p.userPhone} • ${p.payment.method.displayName}',
                            style: AppTheme.caption,
                          ),
                        ],
                      ),
                    ),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.textPrimary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () => ref
                          .read(adminControllerProvider.notifier)
                          .approvePayment(p.payment.id),
                      child: const Text('Credit'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
        const SizedBox(height: 14),
        Text('Users & Wallets (${users.length})', style: AppTheme.cardTitle),
        const SizedBox(height: 8),
        ...users.map(
          (u) {
            final initials = u.name.trim().isNotEmpty
                ? u.name.trim()[0].toUpperCase()
                : 'U';
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _StitchCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: const BoxDecoration(
                            color: AppColors.surfaceContainer,
                            shape: BoxShape.circle,
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            initials,
                            style: AppTheme.caption.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(u.name, style: AppTheme.cardTitle),
                              Text(u.phone, style: AppTheme.caption),
                            ],
                          ),
                        ),
                        Text(
                          '₹${u.balance}',
                          style: AppTheme.sectionHeading.copyWith(
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _StatusBadge(label: u.role.name.toUpperCase()),
                        _StatusBadge(
                          label: u.isActive ? 'ACTIVE' : 'SUSPENDED',
                          color:
                              u.isActive ? AppColors.success : AppColors.error,
                        ),
                        Text(
                          '${u.activeSubscriptions} active plans',
                          style: AppTheme.caption,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => _openAdjustWalletDialog(u),
                          icon: const Icon(
                            Icons.account_balance_wallet_outlined,
                            size: 16,
                          ),
                          label: const Text('Adjust Wallet'),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () => ref
                              .read(adminControllerProvider.notifier)
                              .toggleUserActive(u.id, !u.isActive),
                          child: Text(
                            u.isActive ? 'Suspend' : 'Reactivate',
                            style: TextStyle(
                              color: u.isActive
                                  ? AppColors.error
                                  : AppColors.success,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ],
    );
  }
}

class _AdminsAccessTab extends ConsumerStatefulWidget {
  const _AdminsAccessTab({
    required this.snapshot,
    required this.currentUserId,
  });

  final AdminDashboardSnapshot snapshot;
  final String? currentUserId;

  @override
  ConsumerState<_AdminsAccessTab> createState() => _AdminsAccessTabState();
}

class _AdminsAccessTabState extends ConsumerState<_AdminsAccessTab> {
  final _phoneCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  @override
  void dispose() {
    _phoneCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  Future<void> _grantAdminByPhone() async {
    final digits = _phoneCtrl.text.trim();
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(digits)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a valid 10-digit Indian mobile number.'),
        ),
      );
      return;
    }

    final ok = await ref.read(adminControllerProvider.notifier).addAdminPhone(
          digits,
          note: _noteCtrl.text.trim(),
        );
    if (ok && mounted) {
      _phoneCtrl.clear();
      _noteCtrl.clear();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('+91$digits added as Admin in Supabase.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.snapshot;

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.screenPadding,
        AppSpacing.xs,
        AppSpacing.screenPadding,
        AppSpacing.lg,
      ),
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.primaryTint,
            borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
            border: Border.all(color: AppColors.primaryFixed),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.verified_user_rounded,
                color: AppColors.primaryDark,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Existing admins control who holds admin access. Numbers listed here receive Admin privileges automatically on OTP login.',
                  style: AppTheme.caption.copyWith(color: AppColors.textPrimary),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _StitchCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Grant Admin by Mobile Number', style: AppTheme.cardTitle),
              const SizedBox(height: 10),
              AppTextField(
                label: '10-digit Mobile Number',
                controller: _phoneCtrl,
                hint: '9876543210',
                prefixText: '+91  ',
                keyboardType: TextInputType.phone,
                maxLength: 10,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              ),
              const SizedBox(height: 8),
              AppTextField(
                label: 'Label / Note (optional)',
                controller: _noteCtrl,
                hint: 'e.g. Mess Manager',
              ),
              const SizedBox(height: 12),
              PrimaryButton(
                label: 'Add Admin Number',
                icon: Icons.person_add_alt_1_rounded,
                onPressed: _grantAdminByPhone,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Authorized Admin Numbers (${s.allowlist.length})',
          style: AppTheme.cardTitle,
        ),
        const SizedBox(height: 8),
        ...s.allowlist.map(
          (entry) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _StitchCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  const Icon(
                    Icons.admin_panel_settings_rounded,
                    color: AppColors.primaryDark,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(entry.phone, style: AppTheme.cardTitle),
                        if (entry.note.isNotEmpty)
                          Text(entry.note, style: AppTheme.caption),
                      ],
                    ),
                  ),
                  if (entry.isRoot)
                    const _StatusBadge(label: 'ROOT ADMIN')
                  else
                    TextButton(
                      onPressed: () => ref
                          .read(adminControllerProvider.notifier)
                          .removeAdminPhone(entry.phone),
                      child: const Text(
                        'Revoke',
                        style: TextStyle(color: AppColors.error),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Registered Accounts Role Control (${s.users.length})',
          style: AppTheme.cardTitle,
        ),
        const SizedBox(height: 8),
        ...s.users.map(
          (u) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _StitchCard(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          u.name,
                          style: AppTheme.body.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(u.phone, style: AppTheme.caption),
                      ],
                    ),
                  ),
                  if (u.isRootAdmin)
                    const _StatusBadge(label: 'ROOT ADMIN')
                  else if (u.id == widget.currentUserId)
                    const _StatusBadge(label: 'YOU (ADMIN)')
                  else
                    DropdownButton<UserRole>(
                      value: u.role,
                      underline: const SizedBox.shrink(),
                      items: UserRole.values
                          .map(
                            (r) => DropdownMenuItem(
                              value: r,
                              child: Text(r.name.toUpperCase()),
                            ),
                          )
                          .toList(),
                      onChanged: (nextRole) {
                        if (nextRole != null && nextRole != u.role) {
                          ref
                              .read(adminControllerProvider.notifier)
                              .setUserRole(u.id, nextRole);
                        }
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _StitchCard extends StatelessWidget {
  const _StitchCard({
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.sm),
  });

  final Widget child;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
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
      child: child,
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.subtitle,
    required this.icon,
    this.badgeText,
    this.progress,
  });

  final String label;
  final String value;
  final String subtitle;
  final IconData icon;
  final String? badgeText;
  final double? progress;

  @override
  Widget build(BuildContext context) {
    return _StitchCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: AppTheme.labelSmall.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
              if (badgeText != null)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryFixed,
                    borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
                  ),
                  child: Text(
                    badgeText!,
                    style: AppTheme.labelSmall.copyWith(
                      color: AppColors.primaryDark,
                      fontSize: 10,
                    ),
                  ),
                )
              else
                Icon(icon, size: 16, color: AppColors.primaryDark),
            ],
          ),
          const SizedBox(height: 6),
          Text(value, style: AppTheme.screenTitle),
          const SizedBox(height: 2),
          Text(subtitle, style: AppTheme.labelSmall),
          if (progress != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 5,
                backgroundColor: AppColors.surfaceContainerHigh,
                valueColor: const AlwaysStoppedAnimation<Color>(
                  AppColors.primary,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SegmentButton extends StatelessWidget {
  const _SegmentButton({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: AppTheme.caption.copyWith(
            color: selected ? AppColors.textPrimary : AppColors.textSecondary,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : AppColors.cardSurface,
          borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
          border: Border.all(
            color: selected ? AppColors.primaryDark : AppColors.border,
          ),
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: AppTheme.caption.copyWith(
            color: AppColors.textPrimary,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _StatusBadge extends StatelessWidget {
  const _StatusBadge({required this.label, this.color});

  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final badgeColor = color ?? AppColors.primaryDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color != null
            ? badgeColor.withValues(alpha: 0.12)
            : AppColors.primaryTint,
        borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
        border: Border.all(
          color: color != null
              ? badgeColor.withValues(alpha: 0.35)
              : AppColors.primaryFixed,
        ),
      ),
      child: Text(
        label,
        style: AppTheme.labelSmall.copyWith(
          color: badgeColor,
          fontSize: 10,
        ),
      ),
    );
  }
}

class _SupportTicketsTab extends ConsumerStatefulWidget {
  const _SupportTicketsTab({required this.tickets});

  final List<SupportTicket> tickets;

  @override
  ConsumerState<_SupportTicketsTab> createState() => _SupportTicketsTabState();
}

class _SupportTicketsTabState extends ConsumerState<_SupportTicketsTab> {
  SupportTicketStatus? _statusFilter;

  @override
  Widget build(BuildContext context) {
    final filtered = _statusFilter == null
        ? widget.tickets
        : widget.tickets.where((t) => t.status == _statusFilter).toList();

    return Column(
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.screenPadding,
            4,
            AppSpacing.screenPadding,
            8,
          ),
          child: Row(
            children: [
              _FilterPill(
                label: 'All (${widget.tickets.length})',
                selected: _statusFilter == null,
                onTap: () => setState(() => _statusFilter = null),
              ),
              const SizedBox(width: 8),
              ...SupportTicketStatus.values.map((st) {
                final count =
                    widget.tickets.where((t) => t.status == st).length;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: _FilterPill(
                    label: '${st.displayName} ($count)',
                    selected: _statusFilter == st,
                    onTap: () => setState(() => _statusFilter = st),
                  ),
                );
              }),
            ],
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    'No support tickets in this queue.',
                    style: AppTheme.caption,
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenPadding,
                    AppSpacing.xs,
                    AppSpacing.screenPadding,
                    AppSpacing.lg,
                  ),
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final ticket = filtered[i];
                    return StaffSupportTicketCard(
                      ticket: ticket,
                      onSupportTap: () async {
                        final res = await showStaffTicketReplySheet(
                          context,
                          ticket: ticket,
                        );
                        if (res == null || !mounted) return;
                        final ok = await ref
                            .read(adminControllerProvider.notifier)
                            .updateSupportTicket(
                              ticketId: ticket.id,
                              status: res.status,
                              staffReply: res.reply,
                            );
                        if (!context.mounted) return;
                        if (ok) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                '${ticket.ticketCode} updated to ${res.status.displayName}.',
                              ),
                            ),
                          );
                        }
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}
