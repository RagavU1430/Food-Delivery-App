import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

import '../../../core/providers/app_providers.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_buttons.dart';
import '../../../widgets/brand_widgets.dart';
import '../providers/commerce_controller.dart';

/// Flexible Prepaid Wallet Screen:
/// - Initial ₹0 balance state
/// - Quick recharge buttons (₹100, ₹250, ₹500, ₹1,000, ₹2,000) + Custom Amount
/// - Payment method selection + confirmation dialog + backend verification
/// - Active Tiffin Pass summary card (no Pause button)
/// - Transaction history (topups, meal deductions, refunds) & payment status records
class WalletScreen extends ConsumerWidget {
  const WalletScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final commerce = ref.watch(commerceControllerProvider);
    final summary = commerce.summary;
    final activeSubs = commerce.subscriptions
        .where((s) => s.status == SubscriptionStatus.active)
        .toList();

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          StitchTopBar(
            title: 'Wallet & Ledger',
            isRefreshing: commerce.isLoading,
            onBack: () => popShellTab(ref),
            onRefresh: () =>
                ref.read(commerceControllerProvider.notifier).refreshAll(),
            onHome: () => goHomeShellTab(ref),
          ),
          Expanded(
            child: RefreshIndicator(
              color: AppColors.primaryDark,
              backgroundColor: AppColors.cardSurface,
              onRefresh: () =>
                  ref.read(commerceControllerProvider.notifier).refreshAll(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screenPadding,
                  12,
                  AppSpacing.screenPadding,
                  28,
                ),
                children: [
                  // Title / Header Meta Area
                  Row(
                    children: [
                      const Icon(
                        Icons.stars_rounded,
                        size: 18,
                        color: AppColors.primaryDark,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'FLEXIBLE PREPAID WALLET',
                        style: AppTheme.labelSmall.copyWith(
                          color: AppColors.primaryDark,
                          letterSpacing: 0.6,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text('Wallet & Tiffin Pass', style: AppTheme.screenTitle),
                  const SizedBox(height: 16),

                  // Student Digital Wallet Card
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          AppColors.primaryFixed.withValues(alpha: 0.45),
                          AppColors.surfaceAlt,
                          AppColors.surfaceContainer,
                        ],
                      ),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: AppColors.primaryFixed.withValues(alpha: 0.75),
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: AppColors.cardShadow,
                          blurRadius: 12,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.cardSurface
                                    .withValues(alpha: 0.88),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Container(
                                    width: 7,
                                    height: 7,
                                    decoration: BoxDecoration(
                                      color: summary.balance > 0
                                          ? AppColors.success
                                          : AppColors.warning,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    summary.balance > 0
                                        ? 'No negative balance'
                                        : 'Add money to start',
                                    style: AppTheme.labelSmall.copyWith(
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.cardSurface
                                    .withValues(alpha: 0.88),
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    Icons.verified_user_rounded,
                                    size: 13,
                                    color: AppColors.textSecondary,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '₹${summary.limits.min} - ₹${summary.limits.max}',
                                    style: AppTheme.labelSmall,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Text(
                          'Available Campus Balance',
                          style: AppTheme.caption.copyWith(
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '₹${summary.balance}.00',
                          style: AppTheme.screenTitle.copyWith(
                            fontSize: 32,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: _WalletMiniBox(
                                label: 'Active Daily Plans',
                                value: '₹${commerce.activeDailyBurn}/day',
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _WalletMiniBox(
                                label: 'Upcoming Scheduled',
                                value: '₹${summary.reservedAmount}',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        PrimaryButton(
                          label: 'Add Money',
                          icon: Icons.add_circle_rounded,
                          isLoading: commerce.isMutating,
                          onPressed: () =>
                              _openRechargeSheet(context, ref, summary.limits),
                        ),
                      ],
                    ),
                  ),

                  if (commerce.hasInsufficientBalanceIssue) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppColors.errorContainer.withValues(alpha: 0.55),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.error.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.error_outline_rounded,
                            color: AppColors.error,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              'Wallet balance is too low for upcoming confirmed meals. Add money so future orders confirm automatically.',
                              style: AppTheme.caption.copyWith(
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (activeSubs.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    _ActiveTiffinPassCard(
                      activeSubs: activeSubs,
                      dailyBurn: commerce.activeDailyBurn,
                    ),
                  ],

                  const SizedBox(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Transaction History', style: AppTheme.sectionHeading),
                      if (commerce.transactions.isNotEmpty)
                        Text(
                          '${commerce.transactions.length} entries',
                          style: AppTheme.labelSmall.copyWith(
                            color: AppColors.primaryDark,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (commerce.transactions.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.cardSurface,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.border.withValues(alpha: 0.55),
                        ),
                      ),
                      child: Text(
                        'No wallet transactions yet. Top-ups, daily meal deductions, and refunds will appear here.',
                        style: AppTheme.caption,
                      ),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.cardSurface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.border.withValues(alpha: 0.5),
                        ),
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
                          for (var i = 0; i < commerce.transactions.length; i++)
                            _TxRow(tx: commerce.transactions[i]),
                        ],
                      ),
                    ),

                  if (commerce.payments.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text('Payment Attempts', style: AppTheme.sectionHeading),
                    const SizedBox(height: 10),
                    Container(
                      decoration: BoxDecoration(
                        color: AppColors.cardSurface,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: AppColors.border.withValues(alpha: 0.5),
                        ),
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
                          for (var i = 0; i < commerce.payments.length; i++) ...[
                            if (i > 0)
                              Divider(
                                height: 1,
                                color: AppColors.border.withValues(alpha: 0.4),
                              ),
                            _PaymentRow(payment: commerce.payments[i]),
                          ],
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 18),
                  // Hostel Security Trust Banner
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: const BoxDecoration(
                            color: AppColors.surfaceContainerHigh,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.home_work_rounded,
                            size: 20,
                            color: AppColors.primaryDark,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Campus Escrow Protected',
                                style: AppTheme.body.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Server-verified payments only: balance is credited strictly after backend verification. No negative balances allowed.',
                                style: AppTheme.caption,
                              ),
                            ],
                          ),
                        ),
                      ],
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

  void _openRechargeSheet(
    BuildContext context,
    WidgetRef ref,
    TopUpLimits limits,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.cardSurface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _RechargeSheetBody(
        limits: limits,
        parentContext: context,
      ),
    );
  }
}

class _ActiveTiffinPassCard extends StatelessWidget {
  const _ActiveTiffinPassCard({
    required this.activeSubs,
    required this.dailyBurn,
  });

  final List<MealSubscription> activeSubs;
  final int dailyBurn;

  @override
  Widget build(BuildContext context) {
    final mealNames = activeSubs.map((s) => s.mealType.displayName).join(' • ');

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.cardSurface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border.withValues(alpha: 0.5)),
        boxShadow: const [
          BoxShadow(
            color: AppColors.cardShadow,
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: AppColors.primaryFixed.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.card_membership_rounded,
                  size: 22,
                  color: AppColors.primaryDark,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Active Tiffin Pass', style: AppTheme.cardTitle),
                    const SizedBox(height: 2),
                    Text(mealNames, style: AppTheme.caption),
                  ],
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.successLight.withValues(alpha: 0.25),
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  'ACTIVE',
                  style: AppTheme.labelSmall.copyWith(
                    color: AppColors.success,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.timelapse_rounded,
                      size: 16,
                      color: AppColors.primaryDark,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '${activeSubs.length} active meal ${activeSubs.length == 1 ? 'plan' : 'plans'}',
                      style: AppTheme.body.copyWith(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
                Text(
                  '₹$dailyBurn/day',
                  style: AppTheme.cardTitle.copyWith(fontSize: 14),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RechargeSheetBody extends ConsumerStatefulWidget {
  const _RechargeSheetBody({
    required this.limits,
    required this.parentContext,
  });

  final TopUpLimits limits;
  final BuildContext parentContext;

  @override
  ConsumerState<_RechargeSheetBody> createState() => _RechargeSheetBodyState();
}

class _RechargeSheetBodyState extends ConsumerState<_RechargeSheetBody> {
  final _formKey = GlobalKey<FormState>();
  final _amountController = TextEditingController(text: '500');
  PaymentMethod _method = PaymentMethod.upi;

  static const _quickAmounts = [100, 250, 500, 1000, 2000];

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _continueToPayment() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final amount = int.parse(_amountController.text.trim());

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dlgCtx) => AlertDialog(
        backgroundColor: AppColors.cardSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text('Confirm Wallet Recharge', style: AppTheme.sectionHeading),
        content: Text(
          'Amount: ₹$amount\n'
          'Payment Method: ${_method.displayName}\n\n'
          'Your wallet will be credited only after backend verification succeeds.',
          style: AppTheme.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dlgCtx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.textPrimary,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () => Navigator.of(dlgCtx).pop(true),
            child: const Text('Proceed to Pay'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final payment =
        await ref.read(commerceControllerProvider.notifier).rechargeWallet(
              amount: amount,
              method: _method,
              gatewaySuccess: true,
            );

    if (!mounted) return;
    Navigator.of(context).pop();

    if (widget.parentContext.mounted) {
      final err = ref.read(commerceControllerProvider).errorMessage;
      final String message;
      if (payment == null) {
        message = err ?? 'Could not create payment order.';
      } else if (payment.status == PaymentStatus.paid) {
        message = '₹${payment.amount} added to your wallet!';
      } else {
        message = 'Payment failed. Wallet was not credited.';
      }
      ScaffoldMessenger.of(widget.parentContext).showSnackBar(
        SnackBar(content: Text(message)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final limits = widget.limits;
    final currentAmount = int.tryParse(_amountController.text.trim());
    final isMutating = ref.watch(commerceControllerProvider).isMutating;

    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.screenPadding,
          12,
          AppSpacing.screenPadding,
          MediaQuery.of(context).viewInsets.bottom + AppSpacing.sm,
        ),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(99),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Text('Add Money to Wallet', style: AppTheme.sectionHeading),
                const SizedBox(height: 4),
                Text(
                  'Choose a quick amount or enter any custom amount (₹${limits.min} – ₹${limits.max}).',
                  style: AppTheme.caption,
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _quickAmounts.map((amt) {
                    final selected = currentAmount == amt;
                    return ChoiceChip(
                      label: Text(
                        '₹$amt',
                        style: AppTheme.body.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      selected: selected,
                      onSelected: (_) {
                        setState(() {
                          _amountController.text = '$amt';
                        });
                      },
                      selectedColor: AppColors.primaryFixed,
                      backgroundColor: AppColors.surfaceAlt,
                      side: BorderSide(
                        color: selected
                            ? AppColors.primary
                            : AppColors.border.withValues(alpha: 0.6),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(99),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),
                TextFormField(
                  controller: _amountController,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) => setState(() {}),
                  decoration: const InputDecoration(
                    labelText: 'Custom Amount (₹)',
                    prefixText: '₹ ',
                    hintText: 'Enter any amount',
                  ),
                  validator: (val) {
                    final parsed = int.tryParse((val ?? '').trim());
                    if (parsed == null) {
                      return 'Enter a valid whole rupee amount';
                    }
                    if (parsed < limits.min || parsed > limits.max) {
                      return 'Amount must be between ₹${limits.min} and ₹${limits.max}';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 14),
                Text('PAYMENT METHOD', style: AppTheme.labelSmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: PaymentMethod.values.map((m) {
                    final selected = _method == m;
                    return ChoiceChip(
                      label: Text(
                        m.displayName,
                        style: AppTheme.body.copyWith(
                          color: AppColors.textPrimary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      selected: selected,
                      onSelected: (_) => setState(() => _method = m),
                      selectedColor: AppColors.primaryFixed,
                      backgroundColor: AppColors.surfaceAlt,
                      side: BorderSide(
                        color: selected
                            ? AppColors.primary
                            : AppColors.border.withValues(alpha: 0.6),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(99),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                PrimaryButton(
                  label: 'Continue to Payment',
                  isLoading: isMutating,
                  onPressed: _continueToPayment,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _WalletMiniBox extends StatelessWidget {
  const _WalletMiniBox({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.cardSurface.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTheme.labelSmall),
          const SizedBox(height: 2),
          Text(
            value,
            style: AppTheme.cardTitle.copyWith(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _TxRow extends StatelessWidget {
  const _TxRow({required this.tx});

  final WalletTransaction tx;

  @override
  Widget build(BuildContext context) {
    final isCredit = tx.isCredit;
    final icon = switch (tx.type) {
      WalletTransactionType.topup => Icons.account_balance_wallet_rounded,
      WalletTransactionType.debit => Icons.restaurant_rounded,
      WalletTransactionType.refund => Icons.replay_rounded,
      WalletTransactionType.adjustment => Icons.tune_rounded,
    };

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: isCredit
              ? AppColors.successLight.withValues(alpha: 0.22)
              : AppColors.surfaceContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          icon,
          size: 20,
          color: isCredit ? AppColors.success : AppColors.textPrimary,
        ),
      ),
      title: Text(
        tx.note,
        style: AppTheme.body.copyWith(fontWeight: FontWeight.w600),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(_formatTimestamp(tx.createdAt), style: AppTheme.caption),
      trailing: Text(
        '${isCredit ? '+' : '-'}₹${tx.amount.abs()}',
        style: AppTheme.cardTitle.copyWith(
          color: isCredit ? AppColors.success : AppColors.textPrimary,
        ),
      ),
    );
  }
}

class _PaymentRow extends StatelessWidget {
  const _PaymentRow({required this.payment});

  final PaymentRecord payment;

  @override
  Widget build(BuildContext context) {
    final (label, color, bg) = switch (payment.status) {
      PaymentStatus.paid => (
          'Verified',
          AppColors.success,
          AppColors.successLight.withValues(alpha: 0.2),
        ),
      PaymentStatus.failed => (
          'Failed',
          AppColors.error,
          AppColors.errorContainer.withValues(alpha: 0.7),
        ),
      PaymentStatus.created => (
          'Pending',
          AppColors.warning,
          AppColors.primaryFixed.withValues(alpha: 0.55),
        ),
    };

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      leading: Icon(Icons.payments_outlined, color: color),
      title: Text(
        '₹${payment.amount} • ${payment.method.displayName}',
        style: AppTheme.body.copyWith(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        payment.failureReason ?? _formatTimestamp(payment.createdAt),
        style: AppTheme.caption,
      ),
      trailing: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(99),
        ),
        child: Text(
          label,
          style: AppTheme.labelSmall.copyWith(color: color),
        ),
      ),
    );
  }
}

String _formatTimestamp(DateTime dt) {
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final hour = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final min = dt.minute.toString().padLeft(2, '0');
  final ampm = dt.hour >= 12 ? 'PM' : 'AM';
  return '${dt.day} ${months[dt.month - 1]}, $hour:$min $ampm';
}
