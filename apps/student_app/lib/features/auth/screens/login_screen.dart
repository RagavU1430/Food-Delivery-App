import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_buttons.dart';
import '../../../widgets/app_text_field.dart';
import '../../../widgets/brand_widgets.dart';
import '../providers/auth_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isSignUp = false;
  bool _obscurePassword = true;

  @override
  void dispose() {
    _phoneController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _onSubmit() async {
    ref.read(authControllerProvider.notifier).clearError();
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final session = await ref
        .read(authControllerProvider.notifier)
        .authenticateWithPhonePassword(
          tenDigitPhone: _phoneController.text,
          password: _passwordController.text,
          isSignUp: _isSignUp,
        );
    if (!mounted || session == null) return;

    if (session.needsRegistration) {
      context.go(AppRoutes.register);
    } else {
      context.go(AppRoutes.menu);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          children: [
            StitchTopBar(
              title: _isSignUp ? 'Create Account' : 'PG Food',
              isRefreshing: authState.isInitializing,
              onBack: () {
                if (_isSignUp) {
                  setState(() => _isSignUp = false);
                }
                ref.read(authControllerProvider.notifier).clearError();
              },
              onRefresh: () {
                _phoneController.clear();
                _passwordController.clear();
                ref.read(authControllerProvider.notifier).clearError();
              },
              onHome: () {
                setState(() => _isSignUp = false);
                ref.read(authControllerProvider.notifier).clearError();
              },
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.screenPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Center(
                      child: PgFoodLogo(size: 58, showSubtitle: true),
                    ),
                    const SizedBox(height: AppSpacing.sm),
              Form(
                key: _formKey,
                child: Container(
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
                      Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: _ModeTab(
                                label: 'Sign In',
                                selected: !_isSignUp,
                                onTap: () {
                                  ref
                                      .read(authControllerProvider.notifier)
                                      .clearError();
                                  setState(() => _isSignUp = false);
                                },
                              ),
                            ),
                            Expanded(
                              child: _ModeTab(
                                label: 'Create Account',
                                selected: _isSignUp,
                                onTap: () {
                                  ref
                                      .read(authControllerProvider.notifier)
                                      .clearError();
                                  setState(() => _isSignUp = true);
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      Text(
                        _isSignUp ? 'Create account' : 'Student login',
                        style: AppTheme.sectionHeading,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        _isSignUp
                            ? 'Register with your 10-digit mobile number and set a password.'
                            : 'Sign in with your 10-digit mobile number and password.',
                        style: AppTheme.caption,
                      ),
                      const SizedBox(height: AppSpacing.sm),
                      AppTextField(
                        label: 'Mobile number',
                        controller: _phoneController,
                        hint: '9876543210',
                        prefixText: '${AppConstants.countryCode}  ',
                        prefixIcon: Icons.phone_android_rounded,
                        keyboardType: TextInputType.phone,
                        maxLength: 10,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                        ],
                        validator: AuthValidators.validatePhone,
                        onChanged: (_) => ref
                            .read(authControllerProvider.notifier)
                            .clearError(),
                      ),
                      const SizedBox(height: 12),
                      AppTextField(
                        label: 'Password',
                        controller: _passwordController,
                        hint: 'Minimum 6 characters',
                        prefixIcon: Icons.lock_outline_rounded,
                        obscureText: _obscurePassword,
                        validator: AuthValidators.validatePassword,
                        textInputAction: TextInputAction.done,
                        suffixIcon: IconButton(
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                          icon: Icon(
                            _obscurePassword
                                ? Icons.visibility_outlined
                                : Icons.visibility_off_outlined,
                            size: 20,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        onChanged: (_) => ref
                            .read(authControllerProvider.notifier)
                            .clearError(),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      PrimaryButton(
                        label: _isSignUp ? 'Create Account' : 'Sign In',
                        isLoading: authState.isBusy,
                        onPressed: _onSubmit,
                      ),
                    ],
                  ),
                ),
              ),
              if (authState.errorMessage != null) ...[
                const SizedBox(height: AppSpacing.sm),
                _ErrorBanner(message: authState.errorMessage!),
              ],
              const SizedBox(height: AppSpacing.md),
              Text(
                'By continuing, you agree to PG Food\'s Terms of Service and Privacy Policy.',
                style: AppTheme.caption,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
          ],
        ),
      ),
    );
  }
}

class _ModeTab extends StatelessWidget {
  const _ModeTab({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary : Colors.transparent,
          borderRadius: BorderRadius.circular(8),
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

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.error.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        border: Border.all(color: AppColors.error.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded,
              size: 18, color: AppColors.error),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: AppTheme.caption.copyWith(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
  }
}
