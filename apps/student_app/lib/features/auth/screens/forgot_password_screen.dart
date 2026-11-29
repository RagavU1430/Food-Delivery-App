import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_animations.dart';
import '../../../widgets/app_buttons.dart';
import '../../../widgets/app_text_field.dart';
import '../providers/auth_controller.dart';

/// Email-OTP Forgot Password flow (Figma node 1:28):
/// Step 0: Enter registered mobile number + email -> sends 6-digit code from ragavkrr14@gmail.com
/// Step 1: Enter 6-digit code + new password + confirm password (resets ONLY if code matches)
/// Step 2: Success screen with animated confirmation
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _requestFormKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();

  final _resetFormKey = GlobalKey<FormState>();
  final _codeController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscureNew = true;
  bool _obscureConfirm = true;

  /// 0 = request email code, 1 = verify code & set password, 2 = success
  int _step = 0;

  String _verifiedPhone = '';
  String _targetEmail = '';
  bool _isBusy = false;
  String? _error;

  @override
  void dispose() {
    _phoneController.dispose();
    _emailController.dispose();
    _codeController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _sendResetCode() async {
    if (!(_requestFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isBusy = true;
      _error = null;
    });

    final phone = '${AppConstants.countryCode}${_phoneController.text.trim()}';
    final email = _emailController.text.trim().toLowerCase();

    final ok = await ref
        .read(authControllerProvider.notifier)
        .requestPasswordResetCode(phoneE164: phone, email: email);

    if (!mounted) return;
    setState(() => _isBusy = false);

    if (ok) {
      setState(() {
        _verifiedPhone = phone;
        _targetEmail = email;
        _step = 1;
      });
    } else {
      final authErr = ref.read(authControllerProvider).errorMessage;
      setState(() => _error = authErr ?? 'Could not send verification code.');
    }
  }

  Future<void> _resendCode() async {
    setState(() {
      _isBusy = true;
      _error = null;
    });
    final ok = await ref
        .read(authControllerProvider.notifier)
        .requestPasswordResetCode(
          phoneE164: _verifiedPhone,
          email: _targetEmail,
        );
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('New verification code sent to $_targetEmail')),
      );
    } else {
      final authErr = ref.read(authControllerProvider).errorMessage;
      setState(() => _error = authErr ?? 'Could not resend code.');
    }
  }

  Future<void> _verifyAndResetPassword() async {
    if (!(_resetFormKey.currentState?.validate() ?? false)) return;
    setState(() {
      _isBusy = true;
      _error = null;
    });

    final ok = await ref
        .read(authControllerProvider.notifier)
        .verifyCodeAndChangePassword(
          phoneE164: _verifiedPhone,
          code: _codeController.text.trim(),
          newPassword: _newPasswordController.text,
        );

    if (!mounted) return;
    setState(() => _isBusy = false);

    if (ok) {
      setState(() => _step = 2);
    } else {
      final authErr = ref.read(authControllerProvider).errorMessage;
      setState(
        () => _error = authErr ?? 'Invalid verification code. Please try again.',
      );
    }
  }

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
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () {
                      if (_step == 1) {
                        setState(() {
                          _step = 0;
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
                            ? 'Verify Email Code'
                            : 'Password Changed',
                    style: AppTheme.sectionHeading,
                  ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.screenPadding),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 280),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeInCubic,
                  transitionBuilder: (child, animation) {
                    return FadeTransition(
                      opacity: animation,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0.04, 0),
                          end: Offset.zero,
                        ).animate(animation),
                        child: child,
                      ),
                    );
                  },
                  child: _step == 0
                      ? _buildRequestStep(key: const ValueKey(0))
                      : _step == 1
                          ? _buildVerifyStep(key: const ValueKey(1))
                          : _buildSuccessStep(key: const ValueKey(2)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRequestStep({Key? key}) {
    return FadeSlideIn(
      key: key,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: AppColors.primaryTint,
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(
                Icons.mark_email_read_outlined,
                size: 36,
                color: AppColors.primaryDark,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Reset via Email Code',
            style: AppTheme.cardTitle.copyWith(fontSize: 20),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            'We will send a 6-digit verification code from ragavkrr14@gmail.com to your email.',
            style: AppTheme.caption,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.cardSurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
              boxShadow: const [
                BoxShadow(
                  color: AppColors.cardShadow,
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: Form(
              key: _requestFormKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTextField(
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
                  const SizedBox(height: 14),
                  AppTextField(
                    label: 'Email address',
                    controller: _emailController,
                    hint: 'student@gmail.com',
                    prefixIcon: Icons.email_outlined,
                    keyboardType: TextInputType.emailAddress,
                    validator: AuthValidators.validateEmail,
                    textInputAction: TextInputAction.done,
                    onChanged: (_) => setState(() => _error = null),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    _ErrorBanner(message: _error!),
                  ],
                  const SizedBox(height: 18),
                  PrimaryButton(
                    label: 'Send Verification Code',
                    icon: Icons.send_rounded,
                    isLoading: _isBusy,
                    onPressed: _sendResetCode,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerifyStep({Key? key}) {
    return FadeSlideIn(
      key: key,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                    Icons.mail_outline_rounded,
                    size: 16,
                    color: AppColors.primaryDark,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      _targetEmail,
                      style: AppTheme.caption.copyWith(
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.w700,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Enter 6-digit email code',
            style: AppTheme.cardTitle.copyWith(fontSize: 20),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 6),
          Text(
            'Sent from ragavkrr14@gmail.com. Password resets only if the code matches.',
            style: AppTheme.caption,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: AppColors.cardSurface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.border),
              boxShadow: const [
                BoxShadow(
                  color: AppColors.cardShadow,
                  blurRadius: 10,
                  offset: Offset(0, 3),
                ),
              ],
            ),
            child: Form(
              key: _resetFormKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTextField(
                    label: '6-digit verification code',
                    controller: _codeController,
                    hint: '123456',
                    prefixIcon: Icons.pin_outlined,
                    keyboardType: TextInputType.number,
                    maxLength: 6,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    validator: AuthValidators.validateOtp,
                    onChanged: (_) => setState(() => _error = null),
                  ),
                  const SizedBox(height: 14),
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
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    _ErrorBanner(message: _error!),
                  ],
                  const SizedBox(height: 18),
                  PrimaryButton(
                    label: 'Verify Code & Reset Password',
                    icon: Icons.verified_user_outlined,
                    isLoading: _isBusy,
                    onPressed: _verifyAndResetPassword,
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _isBusy ? null : _resendCode,
                    child: Text(
                      'Resend verification code',
                      style: AppTheme.caption.copyWith(
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSuccessStep({Key? key}) {
    return FadeSlideIn(
      key: key,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 20),
          Center(
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.7, end: 1.0),
              duration: const Duration(milliseconds: 420),
              curve: Curves.elasticOut,
              builder: (_, scale, child) =>
                  Transform.scale(scale: scale, child: child),
              child: Container(
                width: 84,
                height: 84,
                decoration: BoxDecoration(
                  color: AppColors.success.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: const Icon(
                  Icons.check_circle_rounded,
                  size: 46,
                  color: AppColors.success,
                ),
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
            'Your password has been changed in Supabase. Sign in with your new password.',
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
