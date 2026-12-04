import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_theme.dart';
import '../../../widgets/app_buttons.dart';
import '../../auth/providers/auth_controller.dart';

Future<void> showAddressSetupSheet(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.cardSurface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => const _AddressSetupSheet(),
  );
}

class _AddressSetupSheet extends ConsumerStatefulWidget {
  const _AddressSetupSheet();

  @override
  ConsumerState<_AddressSetupSheet> createState() => _AddressSetupSheetState();
}

class _AddressSetupSheetState extends ConsumerState<_AddressSetupSheet> {
  final _formKey = GlobalKey<FormState>();
  final _room = TextEditingController();
  final _pg = TextEditingController();
  final _street = TextEditingController();
  final _area = TextEditingController();
  final _landmark = TextEditingController();
  final _pincode = TextEditingController();
  AddressLabel _label = AddressLabel.pg;
  bool _setAsDefault = true;

  @override
  void dispose() {
    _room.dispose();
    _pg.dispose();
    _street.dispose();
    _area.dispose();
    _landmark.dispose();
    _pincode.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final session = ref.read(authControllerProvider).session;
    final userId = session.userId;
    if (userId == null) return;
    final landmarkText = _landmark.text.trim();
    await ref.read(authControllerProvider.notifier).saveAddress(
          DeliveryAddress(
            id: '',
            userId: userId,
            label: _label,
            pgName: _pg.text.trim(),
            roomNo: _room.text.trim(),
            street: _street.text.trim(),
            area: _area.text.trim(),
            landmark: landmarkText.isEmpty ? null : landmarkText,
            pincode: _pincode.text.trim(),
            isDefault: _setAsDefault || session.addresses.isEmpty,
          ),
        );
    if (mounted && ref.read(authControllerProvider).errorMessage == null) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final isBusy = authState.isBusy;
    final hasAddresses = authState.session.addresses.isNotEmpty;
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          AppSpacing.screenPadding,
          16,
          AppSpacing.screenPadding,
          MediaQuery.of(context).viewInsets.bottom + AppSpacing.screenPadding,
        ),
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  hasAddresses ? 'Add another address' : 'Add your PG address',
                  style: AppTheme.sectionHeading,
                ),
                const SizedBox(height: 4),
                Text(
                  'We use this only to route your meal deliveries.',
                  style: AppTheme.body.copyWith(color: AppColors.textSecondary),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: AddressLabel.values.map((lbl) {
                    return ChoiceChip(
                      label: Text(lbl.displayName),
                      selected: _label == lbl,
                      onSelected: (_) => setState(() => _label = lbl),
                      selectedColor: AppColors.primary,
                      backgroundColor: AppColors.surfaceAlt,
                      checkmarkColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.border),
                      labelStyle: AppTheme.caption.copyWith(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                _AddressField(controller: _room, label: 'Room / Flat number'),
                _AddressField(
                  controller: _pg,
                  label: _label == AddressLabel.pg
                      ? 'PG or hostel name'
                      : 'Building / House name',
                ),
                _AddressField(controller: _street, label: 'Street and area'),
                _AddressField(controller: _area, label: 'Locality'),
                _AddressField(
                  controller: _landmark,
                  label: 'Landmark (optional)',
                  validator: (_) => null,
                ),
                _AddressField(
                  controller: _pincode,
                  label: 'Pincode',
                  keyboardType: TextInputType.number,
                  validator: (value) => RegExp(r'^\d{6}$').hasMatch(value ?? '')
                      ? null
                      : 'Enter a 6-digit pincode',
                ),
                if (hasAddresses)
                  CheckboxListTile(
                    value: _setAsDefault,
                    onChanged: (v) => setState(() => _setAsDefault = v ?? true),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    activeColor: AppColors.primaryDark,
                    title: Text(
                      'Set as default delivery address',
                      style: AppTheme.body,
                    ),
                  ),
                const SizedBox(height: 8),
                PrimaryButton(
                  label: 'Save address',
                  icon: Icons.location_on_outlined,
                  isLoading: isBusy,
                  onPressed: _save,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddressField extends StatelessWidget {
  const _AddressField({
    required this.controller,
    required this.label,
    this.keyboardType,
    this.validator,
  });

  final TextEditingController controller;
  final String label;
  final TextInputType? keyboardType;
  final String? Function(String?)? validator;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        textInputAction: TextInputAction.next,
        decoration: InputDecoration(labelText: label),
        validator: validator ??
            (value) => (value == null || value.trim().isEmpty)
                ? '$label is required'
                : null,
      ),
    );
  }
}
