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
    this.otpSent = false,
    this.otpExpirySecondsLeft = 0,
    this.resendSecondsLeft = 0,
    this.errorMessage,
  });

  final bool isInitializing;
  final bool isBusy;
  final AuthSessionState session;
  final String? pendingPhone;
  final bool otpSent;
  final int otpExpirySecondsLeft;
  final int resendSecondsLeft;
  final String? errorMessage;

  bool get canResendOtp => resendSecondsLeft <= 0 && !isBusy;
  bool get isOtpExpired => otpSent && otpExpirySecondsLeft <= 0;

  AuthUiState copyWith({
    bool? isInitializing,
    bool? isBusy,
    AuthSessionState? session,
    String? pendingPhone,
    bool clearPendingPhone = false,
    bool? otpSent,
    int? otpExpirySecondsLeft,
    int? resendSecondsLeft,
    String? errorMessage,
    bool clearError = false,
  }) {
    return AuthUiState(
      isInitializing: isInitializing ?? this.isInitializing,
      isBusy: isBusy ?? this.isBusy,
      session: session ?? this.session,
      pendingPhone:
          clearPendingPhone ? null : (pendingPhone ?? this.pendingPhone),
      otpSent: otpSent ?? this.otpSent,
      otpExpirySecondsLeft: otpExpirySecondsLeft ?? this.otpExpirySecondsLeft,
      resendSecondsLeft: resendSecondsLeft ?? this.resendSecondsLeft,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

class AuthController extends StateNotifier<AuthUiState> {
  AuthController(this._repository) : super(const AuthUiState()) {
    restore();
  }

  final AuthRepository _repository;
  Timer? _otpTimer;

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

  Future<bool> sendOtp(String tenDigitPhone) async {
    final normalized = '${AppConstants.countryCode}${tenDigitPhone.trim()}';
    state = state.copyWith(isBusy: true, clearError: true);
    try {
      await _repository.sendOtp(phoneE164: normalized);
      _startOtpTimers();
      state = state.copyWith(
        isBusy: false,
        pendingPhone: normalized,
        otpSent: true,
        otpExpirySecondsLeft: AppConstants.otpExpirySeconds,
        resendSecondsLeft: AppConstants.otpResendCooldownSeconds,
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

  Future<AuthSessionState?> verifyOtp(String otp) async {
    final phone = state.pendingPhone;
    if (phone == null) {
      state = state.copyWith(
        errorMessage: 'Please enter your phone number first.',
      );
      return null;
    }
    if (state.isOtpExpired) {
      state = state.copyWith(
        errorMessage: 'OTP has expired. Please tap Resend OTP.',
      );
      return null;
    }

    state = state.copyWith(isBusy: true, clearError: true);
    try {
      final session = await _repository.verifyOtp(
        phoneE164: phone,
        otp: otp.trim(),
      );
      _otpTimer?.cancel();
      state = state.copyWith(
        isBusy: false,
        session: session,
        otpSent: false,
      );
      return session;
    } catch (e) {
      state = state.copyWith(
        isBusy: false,
        errorMessage: _cleanError(e),
      );
      return null;
    }
  }

  void editPhoneNumber() {
    _otpTimer?.cancel();
    state = state.copyWith(
      otpSent: false,
      clearError: true,
      otpExpirySecondsLeft: 0,
      resendSecondsLeft: 0,
    );
  }

  Future<bool> completeRegistration({
    required String name,
    required String email,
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

  Future<void> signOut() async {
    _otpTimer?.cancel();
    await _repository.signOut();
    state = const AuthUiState(isInitializing: false);
  }

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(clearError: true);
    }
  }

  void _startOtpTimers() {
    _otpTimer?.cancel();
    _otpTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final nextExpiry = state.otpExpirySecondsLeft - 1;
      final nextResend = state.resendSecondsLeft - 1;
      if (nextExpiry <= 0 && nextResend <= 0) {
        timer.cancel();
      }
      state = state.copyWith(
        otpExpirySecondsLeft: nextExpiry < 0 ? 0 : nextExpiry,
        resendSecondsLeft: nextResend < 0 ? 0 : nextResend,
      );
    });
  }

  String _cleanError(Object error) {
    return error.toString().replaceFirst('Exception: ', '');
  }

  @override
  void dispose() {
    _otpTimer?.cancel();
    super.dispose();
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
    if (!RegExp(r'^[6-9]\d{9}$').hasMatch(digits)) {
      return 'Enter a valid 10-digit Indian mobile number';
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

