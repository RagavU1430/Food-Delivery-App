import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers/app_providers.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_buttons.dart';
import '../../../widgets/brand_widgets.dart';
import '../../auth/providers/auth_controller.dart';
import '../../wallet/providers/commerce_controller.dart';

/// Profile Screen styled with Stitch "Student Profile & Mess Contact" & PRD 5.6.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authControllerProvider);
    final commerceLoading =
        ref.watch(commerceControllerProvider.select((s) => s.isLoading));
    final rawSupportPhone = ref.watch(
      commerceControllerProvider.select((s) => s.settings.supportPhone),
    );
    final supportPhone = rawSupportPhone.trim().isNotEmpty
        ? rawSupportPhone.trim()
        : AppConstants.supportPhone;
    final session = authState.session;
    final profile = session.profile;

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
              padding: const EdgeInsets.all(AppSpacing.screenPadding),
              children: [
          // Stitch Profile Header Card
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
              children: [
                CircleAvatar(
                  radius: 34,
                  backgroundColor: AppColors.primary,
                  child: Text(
                    (profile?.firstName.isNotEmpty == true
                            ? profile!.firstName[0]
                            : 'S')
                        .toUpperCase(),
                    style: AppTheme.screenTitle,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      profile?.name ?? session.phone ?? 'Your profile',
                      style: AppTheme.sectionHeading,
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.success.withValues(alpha: 0.12),
                        borderRadius:
                            BorderRadius.circular(AppSpacing.chipRadius),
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
                            session.isAdmin ? 'Admin' : 'Verified',
                            style: AppTheme.labelSmall.copyWith(
                              color: AppColors.success,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  profile?.phone ?? session.phone ?? '',
                  style: AppTheme.body.copyWith(color: AppColors.textSecondary),
                ),
                if (profile?.email.isNotEmpty == true)
                  Text(profile!.email, style: AppTheme.caption),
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
                  const Icon(
                    Icons.admin_panel_settings_rounded,
                    color: AppColors.primaryDark,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Admin Control Center', style: AppTheme.cardTitle),
                        Text(
                          'Manage menu, orders, wallets, settings & admin access.',
                          style: AppTheme.caption,
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () =>
                        ref.read(mainShellTabIndexProvider.notifier).state = 4,
                    child: Text(
                      'Open',
                      style: AppTheme.caption.copyWith(
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
          ],
          // PG & Saved Addresses Card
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
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: AppColors.primaryTint,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.apartment_rounded,
                        size: 18,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text('Delivery Addresses', style: AppTheme.cardTitle),
                  ],
                ),
                const SizedBox(height: 12),
                if (session.addresses.isEmpty)
                  Text('No saved addresses.', style: AppTheme.caption)
                else
                  ...session.addresses.map(
                    (addr) => Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceAlt,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Text(
                                '${addr.label.displayName} · ${addr.shortSummary}',
                                style: AppTheme.body.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              if (addr.isDefault) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.primaryFixed,
                                    borderRadius: BorderRadius.circular(
                                      AppSpacing.chipRadius,
                                    ),
                                  ),
                                  child: Text(
                                    'Default',
                                    style: AppTheme.labelSmall.copyWith(
                                      color: AppColors.primaryDark,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(addr.fullFormatted, style: AppTheme.caption),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          // Stitch Service Schedule Card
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
                  children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: AppColors.primaryTint,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.schedule_rounded,
                        size: 18,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text('Meal Delivery Schedule', style: AppTheme.cardTitle),
                  ],
                ),
                const SizedBox(height: 12),
                const Row(
                  children: [
                    Expanded(
                      child: _SlotChip(
                        meal: 'Breakfast',
                        time: '7:30-9:30 AM',
                      ),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: _SlotChip(
                        meal: 'Lunch',
                        time: '12:30-2:30 PM',
                      ),
                    ),
                    SizedBox(width: 8),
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
          const SizedBox(height: AppSpacing.sm),
          // Support & Policies
          Container(
            decoration: BoxDecoration(
              color: AppColors.cardSurface,
              borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(
                    Icons.support_agent_rounded,
                    color: AppColors.primaryDark,
                  ),
                  title: Text('Mess Support', style: AppTheme.body),
                  subtitle: Text(
                    supportPhone,
                    style: AppTheme.caption,
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(
                    Icons.privacy_tip_outlined,
                    color: AppColors.textSecondary,
                  ),
                  title: Text('Terms & Privacy Policy', style: AppTheme.body),
                  subtitle: Text(
                    'FSSAI & refund policy links published before store launch',
                    style: AppTheme.caption,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Align(
            alignment: Alignment.center,
            child: TextButton.icon(
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: const Text('Log out'),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.textSecondary,
                minimumSize: const Size(48, 48),
              ),
              onPressed: () async {
                await ref.read(authControllerProvider.notifier).signOut();
                if (context.mounted) {
                  context.go(AppRoutes.login);
                }
              },
            ),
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
        color: AppColors.surfaceAlt,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        children: [
          Text(meal, style: AppTheme.labelSmall),
          const SizedBox(height: 2),
          Text(
            time,
            style: AppTheme.labelSmall.copyWith(
              color: AppColors.textPrimary,
              fontSize: 10,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}
