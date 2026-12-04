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
import '../wallet/providers/commerce_controller.dart';
import '../wallet/screens/wallet_screen.dart';

/// Bottom Navigation Shell (adds Admin tab automatically for admin accounts).
class MainShellScreen extends ConsumerStatefulWidget {
  const MainShellScreen({super.key});

  @override
  ConsumerState<MainShellScreen> createState() => _MainShellScreenState();
}

class _MainShellScreenState extends ConsumerState<MainShellScreen> {
  late final PageController _pageController;

  @override
  void initState() {
    super.initState();
    _pageController = PageController(
      initialPage: ref.read(mainShellTabIndexProvider),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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

    ref.listen<int>(mainShellTabIndexProvider, (_, nextIndex) {
      final destination = nextIndex >= pages.length ? 0 : nextIndex;
      if (destination == 3) {
        ref.read(commerceControllerProvider.notifier).refreshSettings();
      }
      if (!_pageController.hasClients ||
          _pageController.page?.round() == destination) {
        return;
      }
      _pageController.animateToPage(
        destination,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    });

    return PopScope(
      canPop: history.isEmpty && selectedIndex == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          popShellTab(ref);
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        body: PageView(
          controller: _pageController,
          physics: const NeverScrollableScrollPhysics(),
          children: pages,
        ),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            color: AppColors.background.withValues(alpha: 0.94),
            border: Border(
              top: BorderSide(
                color: AppColors.border.withValues(alpha: 0.25),
              ),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0F000000),
                blurRadius: 16,
                offset: Offset(0, -2),
              ),
            ],
          ),
          child: NavigationBarTheme(
            data: NavigationBarThemeData(
              backgroundColor: Colors.transparent,
              surfaceTintColor: Colors.transparent,
              elevation: 0,
              height: 68,
              indicatorColor: AppColors.primaryFixed,
              indicatorShape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              labelTextStyle: WidgetStateProperty.resolveWith((states) {
                final isSelected = states.contains(WidgetState.selected);
                return AppTheme.labelSmall.copyWith(
                  color: isSelected
                      ? AppColors.primaryDark
                      : AppColors.onSurfaceVariant,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                );
              }),
              iconTheme: WidgetStateProperty.resolveWith((states) {
                final isSelected = states.contains(WidgetState.selected);
                return IconThemeData(
                  size: 24,
                  color: isSelected
                      ? AppColors.onPrimaryFixed
                      : AppColors.onSurfaceVariant,
                );
              }),
            ),
            child: NavigationBar(
              selectedIndex: selectedIndex,
              onDestinationSelected: (index) => selectShellTab(ref, index),
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.lunch_dining_outlined),
                  selectedIcon: Icon(Icons.lunch_dining_rounded),
                  label: 'Home',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined),
                  selectedIcon: Icon(Icons.receipt_long_rounded),
                  label: 'Orders',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.account_balance_wallet_outlined),
                  selectedIcon: Icon(Icons.account_balance_wallet_rounded),
                  label: 'Wallet',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.person_outline_rounded),
                  selectedIcon: Icon(Icons.person_rounded),
                  label: 'Profile',
                ),
                if (isAdmin)
                  const NavigationDestination(
                    icon: Icon(Icons.admin_panel_settings_outlined),
                    selectedIcon: Icon(Icons.admin_panel_settings_rounded),
                    label: 'Admin',
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
