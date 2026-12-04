import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_buttons.dart';
import '../../../widgets/brand_widgets.dart';
import '../../auth/providers/auth_controller.dart';
import '../../wallet/providers/commerce_controller.dart';
import '../widgets/address_setup_sheet.dart';

/// Profile Screen styled with Stitch "Student Profile & Mess Contact" & PRD 5.6.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  void _copySupportPhone(BuildContext context, String phone) {
    Clipboard.setData(ClipboardData(text: phone));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Mess support number copied: $phone')),
    );
  }

  Future<void> _showRaiseTicketSheet(
    BuildContext context,
    WidgetRef ref, {
    required bool hasEmail,
    required String shortId,
    required String customerName,
  }) async {
    final created = await showModalBottomSheet<SupportTicket>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => _RaiseTicketSheet(
        shortId: shortId,
        customerName: customerName,
      ),
    );

    if (created != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            hasEmail
                ? 'Ticket ${created.ticketCode} (${created.category}) sent! Admin & Staff notified, and a copy was mailed to your email.'
                : 'Ticket ${created.ticketCode} (${created.category}) sent! Admin & Staff notified.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final commerce = ref.watch(commerceControllerProvider);
    final commerceLoading = commerce.isLoading;
    final rawSupportPhone = commerce.settings.supportPhone;
    final supportPhone = rawSupportPhone.trim().isNotEmpty
        ? rawSupportPhone.trim()
        : AppConstants.supportPhone;
    final session = authState.session;
    final profile = session.profile;
    final defaultAddress = session.defaultAddress;
    final activePlansCount = commerce.subscriptions
        .where((s) => s.status == SubscriptionStatus.active)
        .length;
    final initial = (profile?.firstName.isNotEmpty == true
            ? profile!.firstName[0]
            : (profile?.name.isNotEmpty == true ? profile!.name[0] : 'S'))
        .toUpperCase();
    final userId = session.userId ?? '';
    final shortId = userId.length >= 8
        ? userId.substring(0, 8).toUpperCase()
        : (userId.isEmpty ? 'STUDENT' : userId.toUpperCase());

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StitchTopBar(
            title: 'Profile',
            isRefreshing: authState.isInitializing || commerceLoading,
            onBack: () => popShellTab(ref),
            onRefresh: () async {
              await Future.wait([
                ref.read(authControllerProvider.notifier).restore(),
                ref.read(commerceControllerProvider.notifier).refreshAll(),
              ]);
            },
            onHome: () => goHomeShellTab(ref),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenPadding,
                AppSpacing.xs,
                AppSpacing.screenPadding,
                AppSpacing.lg,
              ),
              children: [
                // Stitch Profile Header Card
                Container(
                  clipBehavior: Clip.antiAlias,
                  decoration: BoxDecoration(
                    color: AppColors.cardSurface,
                    borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
                    border: Border.all(color: AppColors.border),
                    boxShadow: const [
                      BoxShadow(
                        color: AppColors.cardShadow,
                        blurRadius: 10,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      Positioned(
                        top: -36,
                        right: -36,
                        child: Container(
                          width: 112,
                          height: 112,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.primaryFixed.withValues(
                              alpha: 0.35,
                            ),
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(18),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Left: Avatar, Role Badge & Resident ID
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 72,
                                  height: 72,
                                  padding: const EdgeInsets.all(2.5),
                                  decoration: const BoxDecoration(
                                    shape: BoxShape.circle,
                                    gradient: LinearGradient(
                                      begin: Alignment.bottomLeft,
                                      end: Alignment.topRight,
                                      colors: [
                                        AppColors.primaryDark,
                                        AppColors.primary,
                                      ],
                                    ),
                                  ),
                                  child: Container(
                                    decoration: const BoxDecoration(
                                      color: AppColors.primaryTint,
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      initial,
                                      style: AppTheme.screenTitle.copyWith(
                                        color: AppColors.primaryDark,
                                        fontSize: 26,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.success
                                        .withValues(alpha: 0.10),
                                    borderRadius: BorderRadius.circular(
                                      AppSpacing.chipRadius,
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.verified_rounded,
                                        size: 13,
                                        color: AppColors.success,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        session.isAdmin
                                            ? 'Admin'
                                            : 'Verified',
                                        style: AppTheme.labelSmall.copyWith(
                                          color: AppColors.success,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 6),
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
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.badge_outlined,
                                        size: 13,
                                        color: AppColors.textSecondary,
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        'ID: PG-$shortId',
                                        style: AppTheme.labelSmall.copyWith(
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(width: 16),
                            // Right: Customer Details filling the card width
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceAlt,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: AppColors.border
                                        .withValues(alpha: 0.6),
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'CUSTOMER DETAILS',
                                      style: AppTheme.labelSmall.copyWith(
                                        color: AppColors.primaryDark,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      profile?.name ??
                                          session.phone ??
                                          'Your profile',
                                      style: AppTheme.sectionHeading,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 4),
                                    _CustomerDetailLine(
                                      icon: Icons.phone_outlined,
                                      text: profile?.phone ??
                                          session.phone ??
                                          'Not set',
                                    ),
                                    if (profile?.email.isNotEmpty == true) ...[
                                      const SizedBox(height: 3),
                                      _CustomerDetailLine(
                                        icon: Icons.email_outlined,
                                        text: profile!.email,
                                      ),
                                    ],
                                    const SizedBox(height: 3),
                                    _CustomerDetailLine(
                                      icon: Icons.location_on_outlined,
                                      text: defaultAddress != null
                                          ? '${defaultAddress.label.displayName}: ${defaultAddress.shortSummary}'
                                          : 'No PG address added',
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        _MiniStatPill(
                                          label:
                                              'Wallet ₹${commerce.summary.balance}',
                                          color: AppColors.primaryDark,
                                          bg: AppColors.primaryTint,
                                        ),
                                        _MiniStatPill(
                                          label:
                                              '$activePlansCount Active Plan${activePlansCount == 1 ? '' : 's'}',
                                          color: AppColors.success,
                                          bg: AppColors.success
                                              .withValues(alpha: 0.10),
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
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),

                if (session.isAdmin) ...[
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    decoration: BoxDecoration(
                      color: AppColors.primaryTint,
                      borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
                      border: Border.all(color: AppColors.primaryFixed),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: AppColors.primaryFixed,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.admin_panel_settings_rounded,
                            color: AppColors.primaryDark,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Admin Control Center',
                                style: AppTheme.cardTitle,
                              ),
                              Text(
                                'Manage menu, orders, wallets, settings & admin access.',
                                style: AppTheme.caption,
                              ),
                            ],
                          ),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: AppColors.textPrimary,
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            minimumSize: const Size(0, 36),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          onPressed: () => ref
                              .read(mainShellTabIndexProvider.notifier)
                              .state = 4,
                          child: Text(
                            'Open',
                            style: AppTheme.caption.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],

                // Hostel & Delivery Addresses Card
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              color: AppColors.surfaceContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.domain_rounded,
                              size: 18,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Hostel & Delivery',
                              style: AppTheme.cardTitle,
                            ),
                          ),
                          TextButton.icon(
                            onPressed: () =>
                                showAddressSetupSheet(context, ref),
                            icon: const Icon(
                              Icons.add_rounded,
                              size: 16,
                              color: AppColors.primaryDark,
                            ),
                            label: Text(
                              'Add',
                              style: AppTheme.labelSmall.copyWith(
                                color: AppColors.primaryDark,
                              ),
                            ),
                            style: TextButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 6,
                              ),
                              minimumSize: Size.zero,
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (session.addresses.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceAlt,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.location_off_outlined,
                                size: 18,
                                color: AppColors.textSecondary,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'No saved delivery addresses yet.',
                                  style: AppTheme.caption,
                                ),
                              ),
                              TextButton(
                                onPressed: () =>
                                    showAddressSetupSheet(context, ref),
                                child: Text(
                                  'Set Up',
                                  style: AppTheme.labelSmall.copyWith(
                                    color: AppColors.primaryDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        ...session.addresses.map(
                          (addr) => Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: addr.isDefault
                                  ? null
                                  : () => ref
                                      .read(authControllerProvider.notifier)
                                      .setDefaultAddress(addr.id),
                              child: Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceAlt,
                                  borderRadius: BorderRadius.circular(12),
                                  border: addr.isDefault
                                      ? Border.all(
                                          color: AppColors.primaryFixed,
                                        )
                                      : null,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Padding(
                                          padding: EdgeInsets.only(top: 2),
                                          child: Icon(
                                            Icons.apartment_rounded,
                                            size: 18,
                                            color: AppColors.primaryDark,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            '${addr.label.displayName} · ${addr.shortSummary}',
                                            style: AppTheme.body.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        if (addr.isDefault)
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: AppColors.primaryFixed,
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              'Default',
                                              style: AppTheme.labelSmall
                                                  .copyWith(
                                                color: AppColors.primaryDark,
                                              ),
                                            ),
                                          )
                                        else
                                          Text(
                                            'Set Default',
                                            style: AppTheme.labelSmall.copyWith(
                                              color: AppColors.primaryDark,
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Row(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Padding(
                                          padding: EdgeInsets.only(top: 1),
                                          child: Icon(
                                            Icons.local_shipping_outlined,
                                            size: 16,
                                            color: AppColors.primaryDark,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Text(
                                            addr.fullFormatted,
                                            style: AppTheme.caption,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      if (session.addresses.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        OutlinedButton.icon(
                          onPressed: () => showAddressSetupSheet(context, ref),
                          icon: const Icon(
                            Icons.add_location_alt_outlined,
                            size: 16,
                          ),
                          label: const Text('Add another address'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primaryDark,
                            side:
                                const BorderSide(color: AppColors.primaryFixed),
                            backgroundColor: AppColors.primaryTint,
                            minimumSize: const Size(double.infinity, 40),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),

                // Active Mess Provider & Service Schedule Card
                Container(
                  padding: const EdgeInsets.all(AppSpacing.sm),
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: AppColors.primaryFixed,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.restaurant_rounded,
                              size: 18,
                              color: AppColors.primaryDark,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'YOUR MESS PROVIDER',
                                  style: AppTheme.labelSmall.copyWith(
                                    fontSize: 10,
                                    letterSpacing: 0.6,
                                  ),
                                ),
                                Text(
                                  'PG Food Mess Kitchen',
                                  style: AppTheme.cardTitle,
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      // Service Schedule Panel
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceAlt,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.schedule_rounded,
                                  size: 16,
                                  color: AppColors.textSecondary,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  'Service Schedule',
                                  style: AppTheme.caption.copyWith(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Row(
                              children: [
                                Expanded(
                                  child: _SlotChip(
                                    meal: 'Breakfast',
                                    time: '7:30-9:30 AM',
                                  ),
                                ),
                                SizedBox(width: 6),
                                Expanded(
                                  child: _SlotChip(
                                    meal: 'Lunch',
                                    time: '12:30-2:30 PM',
                                  ),
                                ),
                                SizedBox(width: 6),
                                Expanded(
                                  child: _SlotChip(
                                    meal: 'Dinner',
                                    time: '8:00-10:00 PM',
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      // Contact Actions Row
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () =>
                                  _copySupportPhone(context, supportPhone),
                              child: Container(
                                height: 44,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.surfaceContainer,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.call_rounded,
                                      size: 18,
                                      color: AppColors.primaryDark,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        'Call Support',
                                        style: AppTheme.caption.copyWith(
                                          color: AppColors.textPrimary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () =>
                                  _copySupportPhone(context, supportPhone),
                              child: Container(
                                height: 44,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.success
                                      .withValues(alpha: 0.10),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(
                                      Icons.support_agent_rounded,
                                      size: 18,
                                      color: AppColors.success,
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        supportPhone,
                                        style: AppTheme.caption.copyWith(
                                          color: AppColors.success,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),

                // Support & Account Actions Card
                Container(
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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.sm,
                          AppSpacing.sm,
                          AppSpacing.sm,
                          4,
                        ),
                        child: Text(
                          'Support & Policies',
                          style: AppTheme.cardTitle,
                        ),
                      ),
                      _ProfileActionTile(
                        icon: Icons.support_agent_rounded,
                        title: 'Mess Support',
                        subtitle: supportPhone,
                        onTap: () => _copySupportPhone(context, supportPhone),
                      ),
                      _ProfileActionTile(
                        icon: Icons.confirmation_number_outlined,
                        title: 'Raise Support Ticket',
                        subtitle: 'Report meal, delivery, or wallet issues',
                        onTap: () => _showRaiseTicketSheet(
                          context,
                          ref,
                          hasEmail:
                              (profile?.email ?? '').trim().contains('@'),
                          shortId: shortId,
                          customerName:
                              profile?.name ?? session.phone ?? 'Customer',
                        ),
                      ),
                      _ProfileActionTile(
                        icon: Icons.edit_location_alt_outlined,
                        title: 'Manage Delivery Address',
                        subtitle: 'Add or update your hostel room details',
                        onTap: () => showAddressSetupSheet(context, ref),
                      ),
                      _ProfileActionTile(
                        icon: Icons.privacy_tip_outlined,
                        title: 'Terms & Privacy Policy',
                        subtitle:
                            'FSSAI & refund policy links published before store launch',
                        onTap: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'FSSAI & refund policy details are available on launch.',
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
                if (commerce.tickets.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Container(
                    padding: const EdgeInsets.all(AppSpacing.sm),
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('My Support Tickets', style: AppTheme.cardTitle),
                        const SizedBox(height: 10),
                        ...commerce.tickets.map((ticket) {
                          final statusColor = switch (ticket.status) {
                            SupportTicketStatus.open => AppColors.warning,
                            SupportTicketStatus.inProgress =>
                              AppColors.primaryDark,
                            SupportTicketStatus.resolved => AppColors.success,
                          };
                          return Container(
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceAlt,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${ticket.ticketCode} • ${ticket.category}',
                                        style: AppTheme.body.copyWith(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    _MiniStatPill(
                                      label: ticket.status.displayName,
                                      color: statusColor,
                                      bg: statusColor.withValues(alpha: 0.12),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                SelectableText(
                                  ticket.message,
                                  style: AppTheme.caption.copyWith(
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                if (ticket.staffReply.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      color: AppColors.cardSurface,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: statusColor.withValues(
                                          alpha: 0.35,
                                        ),
                                      ),
                                    ),
                                    child: Text(
                                      'Support Reply${ticket.handlerName.isNotEmpty ? ' (${ticket.handlerName})' : ''}: ${ticket.staffReply}',
                                      style: AppTheme.caption.copyWith(
                                        color: AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.md),

                // Logout CTA
                Column(
                  children: [
                    TextButton.icon(
                      icon: const Icon(Icons.logout_rounded, size: 18),
                      label: Text(
                        'Log Out',
                        style: AppTheme.body.copyWith(
                          color: AppColors.error,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.error,
                        minimumSize: const Size(48, 48),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 10,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                      onPressed: () async {
                        await ref
                            .read(authControllerProvider.notifier)
                            .signOut();
                        if (context.mounted) {
                          context.go(AppRoutes.login);
                        }
                      },
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${AppConstants.appName} • Student App',
                      style: AppTheme.caption.copyWith(
                        color: AppColors.textSecondary.withValues(alpha: 0.7),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SlotChip extends StatelessWidget {
  const _SlotChip({required this.meal, required this.time});

  final String meal;
  final String time;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(
            meal,
            style: AppTheme.labelSmall.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            time,
            style: AppTheme.labelSmall.copyWith(
              color: AppColors.textPrimary,
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class _ProfileActionTile extends StatelessWidget {
  const _ProfileActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.sm,
          vertical: 12,
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: AppColors.surfaceContainer,
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                size: 19,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AppTheme.body.copyWith(fontWeight: FontWeight.w600),
                  ),
                  Text(subtitle, style: AppTheme.caption),
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: AppColors.border,
            ),
          ],
        ),
      ),
    );
  }
}

class _CustomerDetailLine extends StatelessWidget {
  const _CustomerDetailLine({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 13, color: AppColors.textSecondary),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: AppTheme.caption.copyWith(color: AppColors.textSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }
}

class _MiniStatPill extends StatelessWidget {
  const _MiniStatPill({
    required this.label,
    required this.color,
    required this.bg,
  });

  final String label;
  final Color color;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
      ),
      child: Text(
        label,
        style: AppTheme.labelSmall.copyWith(color: color),
      ),
    );
  }
}

class _RaiseTicketSheet extends ConsumerStatefulWidget {
  const _RaiseTicketSheet({
    required this.shortId,
    required this.customerName,
  });

  final String shortId;
  final String customerName;

  @override
  ConsumerState<_RaiseTicketSheet> createState() => _RaiseTicketSheetState();
}

class _RaiseTicketSheetState extends ConsumerState<_RaiseTicketSheet> {
  static const _categories = [
    'Meal Quality',
    'Late / Missing Delivery',
    'Wallet / Recharge',
    'Subscription / Skip',
    'Other',
  ];

  String _selectedCategory = _categories.first;
  final TextEditingController _detailsCtrl = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _detailsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.screenPadding,
        16,
        AppSpacing.screenPadding,
        MediaQuery.of(context).viewInsets.bottom + AppSpacing.md,
      ),
      child: SingleChildScrollView(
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
            Text('Raise Support Ticket', style: AppTheme.sectionHeading),
            const SizedBox(height: 4),
            Text(
              'For ${widget.customerName} (ID: PG-${widget.shortId}) • No character limit — Admin & Staff are notified immediately.',
              style: AppTheme.caption,
            ),
            const SizedBox(height: 12),
            Text('Issue Category', style: AppTheme.labelSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: _categories.map((cat) {
                final selected = _selectedCategory == cat;
                return ChoiceChip(
                  label: Text(cat),
                  selected: selected,
                  onSelected: (_) => setState(() => _selectedCategory = cat),
                  selectedColor: AppColors.primary,
                  backgroundColor: AppColors.surfaceAlt,
                  checkmarkColor: AppColors.textPrimary,
                  side: const BorderSide(color: AppColors.border),
                  labelStyle: AppTheme.caption.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _detailsCtrl,
              minLines: 4,
              maxLines: 8,
              maxLength: null,
              keyboardType: TextInputType.multiline,
              decoration: InputDecoration(
                labelText: 'Describe your issue (any length)',
                hintText:
                    'Write as much detail as needed — meal slot, order date, or issue details...',
                alignLabelWithHint: true,
                filled: true,
                fillColor: AppColors.surfaceAlt,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
              ),
            ),
            const SizedBox(height: 14),
            PrimaryButton(
              label: 'Submit Ticket',
              icon: Icons.confirmation_number_outlined,
              isLoading: _isSubmitting,
              onPressed: _isSubmitting
                  ? null
                  : () async {
                      final note = _detailsCtrl.text.trim();
                      if (note.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Please enter a description for your ticket.',
                            ),
                          ),
                        );
                        return;
                      }
                      setState(() => _isSubmitting = true);
                      final ticket = await ref
                          .read(commerceControllerProvider.notifier)
                          .createSupportTicket(
                            category: _selectedCategory,
                            message: note,
                          );
                      if (!context.mounted) return;
                      if (ticket != null) {
                        Navigator.of(context).pop(ticket);
                      } else {
                        setState(() => _isSubmitting = false);
                        final err = ref
                                .read(commerceControllerProvider)
                                .errorMessage ??
                            'Could not submit support ticket.';
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(err)),
                        );
                      }
                    },
            ),
          ],
        ),
      ),
    );
  }
}
