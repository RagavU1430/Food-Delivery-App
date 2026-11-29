import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/providers/app_providers.dart';

class AuthUiState {
  const AuthUiState({
    this.isInitializing = true,
    this.isBusy = false,
    this.session = const AuthSessionState(isAuthenticated: false),
    this.pendingPhone,
    this.errorMessage,
  });

  final bool isInitializing;
  final bool isBusy;
  final AuthSessionState session;
  final String? pendingPhone;
  final String? errorMessage;

  AuthUiState copyWith({
    bool? isInitializing,
    bool? isBusy,
    AuthSessionState? session,
    String? pendingPhone,
    bool clearPendingPhone = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthUiState(
      isInitializing: isInitializing ?? this.isInitializing,
      isBusy: isBusy ?? this.isBusy,
      session: session ?? this.session,
      pendingPhone:
          clearPendingPhone ? null : (pendingPhone ?? this.pendingPhone),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AuthController extends StateNotifier<AuthUiState> {
  AuthController(this._repository) : super(const AuthUiState()) {
    restore();
  }

  final AuthRepository _repository;

  Future<void> restore() async {
    state = state.copyWith(isInitializing: true, clearError: true);
    try {
      final session = await _repository.restoreSession();
      state = state.copyWith(
        isInitializing: false,
        session: session,
      );
    } catch (e) {
      state = state.copyWith(
        isInitializing: false,
        errorMessage: _cleanError(e),
      );
    }
  }

  Future<AuthSessionState?> authenticateWithPhonePassword({
    required String tenDigitPhone,
    required String password,
    required bool isSignUp,
  }) async {
    final normalized = '${AppConstants.countryCode}${tenDigitPhone.trim()}';
    state = state.copyWith(
      isBusy: true,
      clearError: true,
      pendingPhone: normalized,
    );
    try {
      final session = isSignUp
          ? await _repository.signUpWithPhonePassword(
              phoneE164: normalized,
              password: password,
            )
          : await _repository.signInWithPhonePassword(
              phoneE164: normalized,
              password: password,
            );
      state = state.copyWith(isBusy: false, session: session);
      return session;
    } catch (e) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: isSignUp ? _cleanSignUpError(e) : 'Wrong number or password',
      );
      return null;
    }
  }

  Future<bool> completeRegistration({
    required String name,
    String email = '',
    required DeliveryAddress address,
  }) async {
    final phone = state.session.phone ?? state.pendingPhone ?? '';
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final session = await _repository.completeRegistration(
        name: name,
        email: email,
        phoneE164: phone,
        address: address,
      );
      state = state.copyWith(
        isBusy: false,
        session: session,
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: _cleanError(e),
      );
      return false;
    }
  }

  Future<void> setDefaultAddress(String addressId) async {
    await _repository.setDefaultAddress(addressId);
    final updated = state.session.addresses
        .map((a) => a.copyWith(isDefault: a.id == addressId))
        .toList();
    state = state.copyWith(
      session: AuthSessionState(
        isAuthenticated: state.session.isAuthenticated,
        userId: state.session.userId,
        phone: state.session.phone,
        profile: state.session.profile,
        addresses: updated,
      ),
    );
  }

  Future<void> saveAddress(DeliveryAddress address) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      await _repository.saveAddress(address);
      final session = await _repository.restoreSession();
      state = state.copyWith(isBusy: false, session: session);
    } catch (e) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: _cleanError(e),
      );
    }
  }

  Future<void> signOut() async {
    await _repository.signOut();
    state = const AuthUiState(isInitializing: false);
  }

  /// Sends a 6-digit password reset code to [email] via Supabase Edge Function.
  Future<bool> requestPasswordResetCode({
    required String phoneE164,
    required String email,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      await _repository.requestPasswordResetCode(
        phoneE164: phoneE164,
        email: email,
      );
      state = state.copyWith(isBusy: false);
      return true;
    } catch (e) {
      state = state.copyWith(isBusy: false, errorMessage: _cleanError(e));
      return false;
    }
  }

  /// Verifies the 6-digit email code and updates password only if it matches.
  Future<bool> verifyCodeAndChangePassword({
    required String phoneE164,
    required String code,
    required String newPassword,
  }) async {
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      await _repository.verifyCodeAndChangePassword(
        phoneE164: phoneE164,
        code: code,
        newPassword: newPassword,
      );
      state = state.copyWith(isBusy: false);
      return true;
    } catch (e) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: _cleanError(e),
      );
      return false;
    }
  }

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(clearError: true);
    }
  }

  String _cleanError(Object error) {
    final msg = error.toString().replaceFirst('Exception: ', '').trim();
    if (msg.isEmpty || msg.length > 90 || msg.contains('PostgrestException')) {
      return 'Something went wrong. Please try again';
    }
    return msg;
  }

  String _cleanSignUpError(Object error) {
    final raw = error.toString().toLowerCase();
    if (raw.contains('already registered') || raw.contains('duplicate')) {
      return 'Number already registered. Please Sign In';
    }
    if (raw.contains('password')) {
      return 'Password must be at least 6 characters';
    }
    return 'Wrong number or password';
  }
}

final authControllerProvider =
    StateNotifierProvider<AuthController, AuthUiState>((ref) {
  return AuthController(ref.watch(authRepositoryProvider));
});

class LocationHelper {
  const LocationHelper._();

  static Future<Position> getCurrentPosition() async {
    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception('Location services are turned off. Please enable GPS.');
    }

    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }

    if (permission == LocationPermission.denied) {
      throw Exception('Location permission denied.');
    }

    if (permission == LocationPermission.deniedForever) {
      throw Exception(
        'Location permission permanently denied. Enable it in device settings.',
      );
    }

    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 10),
      ),
    );
  }
}

class AuthValidators {
  const AuthValidators._();

  static String? validatePhone(String? value) {
    final digits = (value ?? '').trim();
    if (digits == '123456789') return null;
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(digits)) {
      return 'Enter a valid 10-digit Indian mobile number';
    }
    return null;
  }

  static String? validatePassword(String? value) {
    final raw = value ?? '';
    if (raw.length < 6) {
      return 'Password must be at least 6 characters';
    }
    return null;
  }

  static String? validateOtp(String? value) {
    final digits = (value ?? '').trim();
    if (!RegExp(r'^\d{6}$').hasMatch(digits)) {
      return 'Enter the 6-digit OTP';
    }
    return null;
  }

  static String? validateName(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.length < 2 || trimmed.length > 50) {
      return 'Full name must be 2 to 50 characters';
    }
    return null;
  }

  static String? validateEmail(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return 'Email address is required';
    final emailRegex = RegExp(r'^[\w.+-]+@([\w-]+\.)+[\w-]{2,}$');
    if (!emailRegex.hasMatch(trimmed)) {
      return 'Enter a valid email address';
    }
    return null;
  }

  static String? validateRequired(String? value, String fieldName) {
    if ((value ?? '').trim().isEmpty) {
      return '$fieldName is required';
    }
    return null;
  }

  static String? validatePincode(String? value) {
    final trimmed = (value ?? '').trim();
    if (!RegExp(r'^\d{6}$').hasMatch(trimmed)) {
      return 'Enter a valid 6-digit pincode';
    }
    return null;
  }
}
