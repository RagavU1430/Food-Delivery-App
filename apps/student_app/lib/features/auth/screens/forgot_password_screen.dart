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
import '../providers/auth_controller.dart';

// ─── Forgot-password flow ───────────────────────────────────────────────────
// Step 1 — enter registered mobile number
// Step 2 — enter new password + confirm (no OTP in dev mode; Supabase RPC
//           mobile_change_password verifies the phone exists, then hashes +
//           stores the new password)
// ─────────────────────────────────────────────────────────────────────────────

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  // Step 1 controllers
  final _phoneFormKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();

  // Step 2 controllers
  final _pwFormKey = GlobalKey<FormState>();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscureNew = true;
  bool _obscureConfirm = true;

  /// 0 = phone entry, 1 = new-password entry, 2 = success
  int _step = 0;

  String _verifiedPhone = '';

  bool _isBusy = false;
  String? _error;

  @override
  void dispose() {
    _phoneController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  // ── Step 1: verify that the phone exists ──────────────────────────────────
  Future<void> _verifyPhone() async {
    if (!(_phoneFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isBusy = true;
      _error = null;
    });

    final tenDigit = _phoneController.text.trim();
    final phone = '${AppConstants.countryCode}$tenDigit';

    final ok = await ref
        .read(authControllerProvider.notifier)
        .verifyPhoneExists(phoneE164: phone);

    if (!mounted) return;
    setState(() => _isBusy = false);

    if (ok) {
      setState(() {
        _verifiedPhone = phone;
        _step = 1;
      });
    } else {
      setState(() =>
          _error = 'Mobile number not found. Please check and try again.');
    }
  }

  // ── Step 2: set new password ───────────────────────────────────────────────
  Future<void> _setNewPassword() async {
    if (!(_pwFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isBusy = true;
      _error = null;
    });

    final ok = await ref
        .read(authControllerProvider.notifier)
        .changePassword(
          phoneE164: _verifiedPhone,
          newPassword: _newPasswordController.text,
        );

    if (!mounted) return;
    setState(() => _isBusy = false);

    if (ok) {
      setState(() => _step = 2);
    } else {
      final authErr = ref.read(authControllerProvider).errorMessage;
      setState(() =>
          _error = authErr ?? 'Could not update password. Please try again.');
    }
  }

  // ── Confirm-password validator ─────────────────────────────────────────────
  String? _validateConfirm(String? value) {
    if (value == null || value.isEmpty) return 'Please confirm your password';
    if (value != _newPasswordController.text) return 'Passwords do not match';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ── Minimal top bar with just a Back button ──────────────────
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: 8,
                vertical: 4,
              ),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () {
                      if (_step > 0 && _step < 2) {
                        setState(() {
                          _step--;
                          _error = null;
                        });
                      } else {
                        context.pop();
                      }
                    },
                    icon: const Icon(Icons.arrow_back_rounded),
                    color: AppColors.textPrimary,
                    tooltip: 'Back',
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _step == 0
                        ? 'Forgot Password'
                        : _step == 1
                            ? 'Set New Password'
                            : 'Password Changed',
                    style: AppTheme.sectionHeading,
                  ),
                ],
              ),
            ),

            // ── Body ──────────────────────────────────────────────────────
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.screenPadding),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  child: _step == 0
                      ? _buildPhoneStep(key: const ValueKey(0))
                      : _step == 1
                          ? _buildPasswordStep(key: const ValueKey(1))
                          : _buildSuccessStep(key: const ValueKey(2)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── UI: Step 0 — phone entry ───────────────────────────────────────────────
  Widget _buildPhoneStep({Key? key}) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Icon badge
        Center(
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppColors.primaryTint,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Icon(
              Icons.lock_reset_rounded,
              size: 36,
              color: AppColors.primaryDark,
            ),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          'Reset your password',
          style: AppTheme.cardTitle.copyWith(fontSize: 20),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 6),
        Text(
          'Enter the mobile number linked to your PG Food account.',
          style: AppTheme.caption,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        Form(
          key: _phoneFormKey,
          child: AppTextField(
            label: 'Registered mobile number',
            controller: _phoneController,
            hint: '9876543210',
            prefixText: '${AppConstants.countryCode}  ',
            prefixIcon: Icons.phone_android_rounded,
            keyboardType: TextInputType.phone,
            maxLength: 10,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            validator: AuthValidators.validatePhone,
            onChanged: (_) => setState(() => _error = null),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          _ErrorBanner(message: _error!),
        ],
        const SizedBox(height: 20),
        PrimaryButton(
          label: 'Continue',
          icon: Icons.arrow_forward_rounded,
          isLoading: _isBusy,
          onPressed: _verifyPhone,
        ),
      ],
    );
  }

  // ── UI: Step 1 — new password ──────────────────────────────────────────────
  Widget _buildPasswordStep({Key? key}) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Phone badge
        Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.primaryTint,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.check_circle_rounded,
                  size: 16,
                  color: AppColors.primaryDark,
                ),
                const SizedBox(width: 6),
                Text(
                  _verifiedPhone,
                  style: AppTheme.caption.copyWith(
                    color: AppColors.primaryDark,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Create new password',
          style: AppTheme.cardTitle.copyWith(fontSize: 20),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 6),
        Text(
          'Choose a strong password with at least 6 characters.',
          style: AppTheme.caption,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        Form(
          key: _pwFormKey,
          child: Column(
            children: [
              AppTextField(
                label: 'New password',
                controller: _newPasswordController,
                hint: 'At least 6 characters',
                prefixIcon: Icons.lock_outline_rounded,
                obscureText: _obscureNew,
                validator: AuthValidators.validatePassword,
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _obscureNew = !_obscureNew),
                  icon: Icon(
                    _obscureNew
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                ),
                onChanged: (_) => setState(() => _error = null),
              ),
              const SizedBox(height: 14),
              AppTextField(
                label: 'Confirm new password',
                controller: _confirmPasswordController,
                hint: 'Re-enter password',
                prefixIcon: Icons.lock_outline_rounded,
                obscureText: _obscureConfirm,
                validator: _validateConfirm,
                textInputAction: TextInputAction.done,
                suffixIcon: IconButton(
                  onPressed: () =>
                      setState(() => _obscureConfirm = !_obscureConfirm),
                  icon: Icon(
                    _obscureConfirm
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 20,
                    color: AppColors.textSecondary,
                  ),
                ),
                onChanged: (_) => setState(() => _error = null),
              ),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          _ErrorBanner(message: _error!),
        ],
        const SizedBox(height: 20),
        PrimaryButton(
          label: 'Save New Password',
          icon: Icons.save_rounded,
          isLoading: _isBusy,
          onPressed: _setNewPassword,
        ),
      ],
    );
  }

  // ── UI: Step 2 — success ───────────────────────────────────────────────────
  Widget _buildSuccessStep({Key? key}) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 20),
        Center(
          child: Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: AppColors.success.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Icon(
              Icons.check_circle_rounded,
              size: 44,
              color: AppColors.success,
            ),
          ),
        ),
        const SizedBox(height: 20),
        Text(
          'Password updated!',
          style: AppTheme.cardTitle.copyWith(fontSize: 22),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          'Your password has been changed successfully. You can now sign in with your new password.',
          style: AppTheme.caption,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 32),
        PrimaryButton(
          label: 'Go to Sign In',
          icon: Icons.login_rounded,
          onPressed: () => context.go(AppRoutes.login),
        ),
      ],
    );
  }
}

// ─── Error banner (identical to login_screen's) ───────────────────────────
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
