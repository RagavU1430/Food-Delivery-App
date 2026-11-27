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
  final _phoneFormKey = GlobalKey<FormState>();
  final _otpFormKey = GlobalKey<FormState>();
  final _phoneController = TextEditingController();
  final _otpController = TextEditingController();

  @override
  void dispose() {
    _phoneController.dispose();
    _otpController.dispose();
    super.dispose();
  }

  Future<void> _onSendOtp() async {
    ref.read(authControllerProvider.notifier).clearError();
    if (!(_phoneFormKey.currentState?.validate() ?? false)) return;

    final ok = await ref
        .read(authControllerProvider.notifier)
        .sendOtp(_phoneController.text);
    if (ok && mounted) {
      _otpController.clear();
    }
  }

  Future<void> _onVerifyOtp() async {
    ref.read(authControllerProvider.notifier).clearError();
    if (!(_otpFormKey.currentState?.validate() ?? false)) return;

    final session = await ref
        .read(authControllerProvider.notifier)
        .verifyOtp(_otpController.text);
    if (!mounted || session == null) return;

    if (session.needsRegistration) {
      context.go(AppRoutes.register);
    } else {
      context.go(AppRoutes.menu);
    }
  }

  String _formatTimer(int totalSeconds) {
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.screenPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: AppSpacing.md),
              const Center(
                child: PgFoodLogo(size: 72, showSubtitle: true),
              ),
              const SizedBox(height: AppSpacing.lg),
              if (AppEnv.useMockBackend) _buildPreviewBanner(),
              if (!authState.otpSent)
                _buildPhoneStep(authState)
              else
                _buildOtpStep(authState),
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
    );
  }

  Widget _buildPreviewBanner() {
    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.sm),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.primaryTint,
        borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
        border: Border.all(color: AppColors.primary.withValues(alpha: 0.5)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline_rounded,
              size: 18, color: AppColors.primaryDark),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Local preview mode: use OTP 123456. Numbers ending in 99999 act as a returning student; any other number opens Registration.',
              style: AppTheme.caption.copyWith(color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPhoneStep(AuthUiState authState) {
    return Form(
      key: _phoneFormKey,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Student login', style: AppTheme.sectionHeading),
            const SizedBox(height: 4),
            Text(
              'Enter your 10-digit mobile number to receive a 6-digit OTP.',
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
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: AuthValidators.validatePhone,
              textInputAction: TextInputAction.done,
              onChanged: (_) =>
                  ref.read(authControllerProvider.notifier).clearError(),
            ),
            const SizedBox(height: AppSpacing.md),
            PrimaryButton(
              label: 'Send OTP',
              isLoading: authState.isBusy,
              onPressed: _onSendOtp,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOtpStep(AuthUiState authState) {
    return Form(
      key: _otpFormKey,
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: AppColors.background,
          borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
          border: Border.all(color: AppColors.border),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text('Verify OTP', style: AppTheme.sectionHeading),
                ),
                TextButton(
                  onPressed: authState.isBusy
                      ? null
                      : () => ref
                          .read(authControllerProvider.notifier)
                          .editPhoneNumber(),
                  child: Text(
                    'Change number',
                    style: AppTheme.caption.copyWith(
                      color: AppColors.primaryDark,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            Text(
              'Sent to ${authState.pendingPhone ?? ''}',
              style: AppTheme.body.copyWith(color: AppColors.textSecondary),
            ),
            const SizedBox(height: AppSpacing.sm),
            AppTextField(
              label: '6-digit OTP',
              controller: _otpController,
              hint: '••••••',
              prefixIcon: Icons.lock_outline_rounded,
              keyboardType: TextInputType.number,
              maxLength: AppConstants.otpLength,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              validator: AuthValidators.validateOtp,
              textInputAction: TextInputAction.done,
              onChanged: (_) =>
                  ref.read(authControllerProvider.notifier).clearError(),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  authState.isOtpExpired
                      ? 'OTP expired'
                      : 'Expires in ${_formatTimer(authState.otpExpirySecondsLeft)}',
                  style: AppTheme.caption.copyWith(
                    color: authState.isOtpExpired
                        ? AppColors.error
                        : AppColors.textSecondary,
                  ),
                ),
                TextButton(
                  onPressed: authState.canResendOtp
                      ? () => ref
                          .read(authControllerProvider.notifier)
                          .sendOtp(_phoneController.text)
                      : null,
                  child: Text(
                    authState.canResendOtp
                        ? 'Resend OTP'
                        : 'Resend in ${authState.resendSecondsLeft}s',
                    style: AppTheme.caption.copyWith(
                      color: authState.canResendOtp
                          ? AppColors.primaryDark
                          : AppColors.textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            PrimaryButton(
              label: 'Verify & Continue',
              isLoading: authState.isBusy,
              onPressed: _onVerifyOtp,
            ),
          ],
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

