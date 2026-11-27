import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

import '../../../core/router/app_router.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_buttons.dart';
import '../../../widgets/app_text_field.dart';
import '../providers/auth_controller.dart';

class RegistrationScreen extends ConsumerStatefulWidget {
  const RegistrationScreen({super.key});

  @override
  ConsumerState<RegistrationScreen> createState() => _RegistrationScreenState();
}

class _RegistrationScreenState extends ConsumerState<RegistrationScreen> {
  final _detailsFormKey = GlobalKey<FormState>();
  final _addressFormKey = GlobalKey<FormState>();

  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _phoneController;

  late final TextEditingController _roomController;
  late final TextEditingController _pgNameController;
  late final TextEditingController _streetController;
  late final TextEditingController _areaController;
  late final TextEditingController _landmarkController;
  late final TextEditingController _pincodeController;

  int _stepIndex = 0;
  bool _acceptedPolicies = true;
  AddressLabel _selectedLabel = AddressLabel.pg;
  double? _lat;
  double? _lng;
  bool _isLocating = false;
  String? _locationNotice;

  @override
  void initState() {
    super.initState();
    final session = ref.read(authControllerProvider).session;
    _nameController = TextEditingController(text: session.profile?.name ?? '');
    _emailController =
        TextEditingController(text: session.profile?.email ?? '');
    _phoneController = TextEditingController(
      text:
          session.phone ?? ref.read(authControllerProvider).pendingPhone ?? '',
    );

    _roomController = TextEditingController();
    _pgNameController = TextEditingController();
    _streetController = TextEditingController();
    _areaController = TextEditingController();
    _landmarkController = TextEditingController();
    _pincodeController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _roomController.dispose();
    _pgNameController.dispose();
    _streetController.dispose();
    _areaController.dispose();
    _landmarkController.dispose();
    _pincodeController.dispose();
    super.dispose();
  }

  void _goToAddressStep() {
    if (!(_detailsFormKey.currentState?.validate() ?? false)) return;
    if (!_acceptedPolicies) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please accept the Terms and Privacy Policy.'),
        ),
      );
      return;
    }
    setState(() => _stepIndex = 1);
  }

  Future<void> _useCurrentLocation() async {
    setState(() {
      _isLocating = true;
      _locationNotice = null;
    });
    try {
      final pos = await LocationHelper.getCurrentPosition();
      if (!mounted) return;
      setState(() {
        _lat = pos.latitude;
        _lng = pos.longitude;
        _isLocating = false;
        _locationNotice =
            'Pinned: ${pos.latitude.toStringAsFixed(5)}, ${pos.longitude.toStringAsFixed(5)}';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLocating = false;
        _locationNotice = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _submitRegistration() async {
    if (!(_addressFormKey.currentState?.validate() ?? false)) return;

    final address = DeliveryAddress(
      id: '',
      userId: '',
      label: _selectedLabel,
      pgName: _pgNameController.text.trim(),
      roomNo: _roomController.text.trim(),
      street: _streetController.text.trim(),
      area: _areaController.text.trim(),
      landmark: _landmarkController.text.trim().isEmpty
          ? null
          : _landmarkController.text.trim(),
      pincode: _pincodeController.text.trim(),
      lat: _lat,
      lng: _lng,
      isDefault: true,
    );

    final ok =
        await ref.read(authControllerProvider.notifier).completeRegistration(
              name: _nameController.text.trim(),
              email: _emailController.text.trim(),
              address: address,
            );
    if (ok && mounted) {
      context.go(AppRoutes.menu);
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Text(
          _stepIndex == 0 ? 'Complete your profile' : 'Delivery address',
        ),
        leading: _stepIndex == 1
            ? IconButton(
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => setState(() => _stepIndex = 0),
              )
            : null,
      ),
      body: SafeArea(
        child: Column(
          children: [
            _StepIndicator(currentStep: _stepIndex),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.screenPadding),
                child: _stepIndex == 0
                    ? _buildDetailsStep()
                    : _buildAddressStep(),
              ),
            ),
            if (authState.errorMessage != null)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.screenPadding,
                ),
                child: Text(
                  authState.errorMessage!,
                  style: AppTheme.caption.copyWith(color: AppColors.error),
                ),
              ),
            Container(
              padding: const EdgeInsets.all(AppSpacing.screenPadding),
              decoration: const BoxDecoration(
                color: AppColors.background,
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: PrimaryButton(
                label: _stepIndex == 0
                    ? 'Next: Delivery Address'
                    : 'Save & See Menu',
                isLoading: authState.isBusy,
                onPressed:
                    _stepIndex == 0 ? _goToAddressStep : _submitRegistration,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailsStep() {
    return Form(
      key: _detailsFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Tell us about yourself', style: AppTheme.sectionHeading),
          const SizedBox(height: 4),
          Text(
            'Your name and phone are used to label and deliver your meal boxes.',
            style: AppTheme.caption,
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            label: 'Full name *',
            controller: _nameController,
            hint: 'e.g. Aarav Sharma',
            prefixIcon: Icons.person_outline_rounded,
            maxLength: 50,
            textCapitalization: TextCapitalization.words,
            validator: AuthValidators.validateName,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            label: 'Email address *',
            controller: _emailController,
            hint: 'e.g. aarav@college.edu',
            prefixIcon: Icons.email_outlined,
            keyboardType: TextInputType.emailAddress,
            validator: AuthValidators.validateEmail,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            label: 'Contact number',
            controller: _phoneController,
            prefixIcon: Icons.phone_rounded,
            readOnly: true,
          ),
          const SizedBox(height: AppSpacing.sm),
          CheckboxListTile(
            value: _acceptedPolicies,
            onChanged: (val) =>
                setState(() => _acceptedPolicies = val ?? false),
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: AppColors.primary,
            checkColor: AppColors.textPrimary,
            title: Text(
              'I agree to the Terms of Service and Privacy Policy',
              style: AppTheme.caption.copyWith(color: AppColors.textPrimary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddressStep() {
    return Form(
      key: _addressFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: AppColors.surfaceAlt,
              borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: const BoxDecoration(
                        color: AppColors.primaryTint,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.location_on_rounded,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('PG / Hostel Map Pin', style: AppTheme.cardTitle),
                          Text(
                            _lat != null && _lng != null
                                ? 'Location pinned (${_lat!.toStringAsFixed(4)}, ${_lng!.toStringAsFixed(4)})'
                                : 'Drop a pin so deliveries reach the right gate',
                            style: AppTheme.caption,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SecondaryButton(
                  label: _isLocating
                      ? 'Detecting location...'
                      : 'Use current location',
                  icon: Icons.my_location_rounded,
                  onPressed: _isLocating ? null : _useCurrentLocation,
                ),
                if (_locationNotice != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    _locationNotice!,
                    style: AppTheme.caption.copyWith(
                      color:
                          _lat != null ? AppColors.success : AppColors.warning,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          AppTextField(
            label: 'Flat / Room number *',
            controller: _roomController,
            hint: 'e.g. Room 304, 3rd Floor',
            prefixIcon: Icons.door_front_door_outlined,
            validator: (v) =>
                AuthValidators.validateRequired(v, 'Flat or room number'),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            label: 'PG or Hostel name *',
            controller: _pgNameController,
            hint: 'e.g. Sri Sai Residency PG',
            prefixIcon: Icons.apartment_rounded,
            textCapitalization: TextCapitalization.words,
            validator: (v) =>
                AuthValidators.validateRequired(v, 'PG or hostel name'),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            label: 'Street & Area *',
            controller: _streetController,
            hint: 'e.g. 4th Cross, 6th Block',
            prefixIcon: Icons.signpost_outlined,
            textCapitalization: TextCapitalization.words,
            validator: (v) =>
                AuthValidators.validateRequired(v, 'Street and area'),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            label: 'Locality / Neighbourhood *',
            controller: _areaController,
            hint: 'e.g. Koramangala',
            prefixIcon: Icons.map_outlined,
            textCapitalization: TextCapitalization.words,
            validator: (v) => AuthValidators.validateRequired(v, 'Locality'),
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            label: 'Landmark (optional)',
            controller: _landmarkController,
            hint: 'e.g. Near Metro Pillar 42',
            prefixIcon: Icons.place_outlined,
          ),
          const SizedBox(height: AppSpacing.sm),
          AppTextField(
            label: 'Pincode *',
            controller: _pincodeController,
            hint: '6-digit pincode',
            prefixIcon: Icons.pin_drop_outlined,
            keyboardType: TextInputType.number,
            maxLength: 6,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            validator: AuthValidators.validatePincode,
            textInputAction: TextInputAction.done,
          ),
          const SizedBox(height: AppSpacing.sm),
          Text(
            'Save address as',
            style: AppTheme.body.copyWith(
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: AddressLabel.values.map((label) {
              final selected = _selectedLabel == label;
              return ChoiceChip(
                label: Text(label.displayName),
                selected: selected,
                onSelected: (_) => setState(() => _selectedLabel = label),
                selectedColor: AppColors.primaryTint,
                backgroundColor: AppColors.background,
                side: BorderSide(
                  color: selected ? AppColors.primary : AppColors.border,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
                ),
                labelStyle: AppTheme.body.copyWith(
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: AppColors.textPrimary,
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: AppSpacing.sm),
        ],
      ),
    );
  }
}

class _StepIndicator extends StatelessWidget {
  const _StepIndicator({required this.currentStep});

  final int currentStep;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.screenPadding,
        vertical: 12,
      ),
      decoration: const BoxDecoration(
        color: AppColors.surfaceAlt,
        border: Border(bottom: BorderSide(color: AppColors.border)),
      ),
      child: Row(
        children: [
          _StepPill(
            stepNumber: '1',
            label: 'Student Details',
            active: currentStep == 0,
            completed: currentStep > 0,
          ),
          const Expanded(
            child: Divider(
              indent: 8,
              endIndent: 8,
              color: AppColors.border,
            ),
          ),
          _StepPill(
            stepNumber: '2',
            label: 'PG Address',
            active: currentStep == 1,
            completed: false,
          ),
        ],
      ),
    );
  }
}

class _StepPill extends StatelessWidget {
  const _StepPill({
    required this.stepNumber,
    required this.label,
    required this.active,
    required this.completed,
  });

  final String stepNumber;
  final String label;
  final bool active;
  final bool completed;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        CircleAvatar(
          radius: 12,
          backgroundColor: completed
              ? AppColors.success
              : (active ? AppColors.primary : AppColors.border),
          child: completed
              ? const Icon(Icons.check, size: 14, color: AppColors.background)
              : Text(
                  stepNumber,
                  style: AppTheme.caption.copyWith(
                    color: AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: AppTheme.caption.copyWith(
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? AppColors.textPrimary : AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

