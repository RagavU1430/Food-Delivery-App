import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/providers/app_providers.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_theme.dart';
import '../admin/screens/admin_screen.dart';
import '../auth/providers/auth_controller.dart';
import '../menu/screens/menu_screen.dart';
import '../orders/screens/orders_screen.dart';
import '../profile/screens/profile_screen.dart';
import '../wallet/screens/wallet_screen.dart';

/// Bottom Navigation Shell (adds Admin tab automatically for admin accounts).
class MainShellScreen extends ConsumerWidget {
  const MainShellScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isAdmin = ref.watch(authControllerProvider).session.isAdmin;
    final rawIndex = ref.watch(mainShellTabIndexProvider);
    final history = ref.watch(mainShellTabHistoryProvider);
    final pages = [
      const MenuScreen(),
      const OrdersScreen(),
      const WalletScreen(),
      const ProfileScreen(),
      if (isAdmin) const AdminScreen(),
    ];
    final selectedIndex = rawIndex >= pages.length ? 0 : rawIndex;

    return PopScope(
      canPop: history.isEmpty && selectedIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          popShellTab(ref);
        }
      },
      child: Scaffold(
      backgroundColor: AppColors.background,
      body: IndexedStack(
        index: selectedIndex,
        children: pages,
      ),
      bottomNavigationBar: Container(
        decoration: const BoxDecoration(
          color: AppColors.cardSurface,
          border: Border(top: BorderSide(color: AppColors.border)),
          boxShadow: [
            BoxShadow(
              color: AppColors.cardShadow,
              blurRadius: 12,
              offset: Offset(0, -2),
            ),
          ],
        ),
        child: BottomNavigationBar(
          currentIndex: selectedIndex,
          onTap: (index) => selectShellTab(ref, index),
          type: BottomNavigationBarType.fixed,
          backgroundColor: AppColors.cardSurface,
          elevation: 0,
          selectedItemColor: AppColors.textPrimary,
          unselectedItemColor: AppColors.textSecondary,
          selectedLabelStyle: AppTheme.caption.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
          unselectedLabelStyle: AppTheme.caption,
          items: [
            const BottomNavigationBarItem(
              icon: Icon(Icons.lunch_dining_outlined),
              activeIcon: Icon(
                Icons.lunch_dining_rounded,
                color: AppColors.primary,
              ),
              label: 'Home',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.receipt_long_outlined),
              activeIcon: Icon(
                Icons.receipt_long_rounded,
                color: AppColors.primary,
              ),
              label: 'Orders',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.account_balance_wallet_outlined),
              activeIcon: Icon(
                Icons.account_balance_wallet_rounded,
                color: AppColors.primary,
              ),
              label: 'Wallet',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.person_outline_rounded),
              activeIcon: Icon(
                Icons.person_rounded,
                color: AppColors.primary,
              ),
              label: 'Profile',
            ),
            if (isAdmin)
              const BottomNavigationBarItem(
                icon: Icon(Icons.admin_panel_settings_outlined),
                activeIcon: Icon(
                  Icons.admin_panel_settings_rounded,
                  color: AppColors.primary,
                ),
                label: 'Admin',
              ),
          ],
        ),
      ),
    ),
    );
  }
}
