import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/brand_widgets.dart';
import '../providers/auth_controller.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  bool _navigated = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkAndRoute());
  }

  Future<void> _checkAndRoute() async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted || _navigated) return;

    final authState = ref.read(authControllerProvider);
    if (!authState.isInitializing) {
      _routeForState(authState);
    }
  }

  void _routeForState(AuthUiState authState) {
    if (_navigated || !mounted) return;
    _navigated = true;

    if (!authState.session.isAuthenticated) {
      context.go(AppRoutes.login);
    } else if (authState.session.isStaff) {
      context.go(AppRoutes.delivery);
    } else if (authState.session.needsRegistration) {
      context.go(AppRoutes.register);
    } else {
      context.go(AppRoutes.menu);
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<AuthUiState>(authControllerProvider, (_, next) {
      if (!next.isInitializing) {
        _routeForState(next);
      }
    });

    return const Scaffold(
      backgroundColor: AppColors.primary,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              PgFoodLogo(
                size: 88,
                showSubtitle: true,
                invertForMustardBg: true,
              ),
              SizedBox(height: AppSpacing.lg),
              SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

