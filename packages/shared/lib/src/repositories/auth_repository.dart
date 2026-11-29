import '../models/address.dart';
import '../models/user_profile.dart';

class AuthSessionState {
  const AuthSessionState({
    required this.isAuthenticated,
    this.userId,
    this.phone,
    this.profile,
    this.addresses = const [],
  });

  final bool isAuthenticated;
  final String? userId;
  final String? phone;
  final UserProfile? profile;
  final List<DeliveryAddress> addresses;

  bool get isAdmin => profile?.role == UserRole.admin;

  bool get isStaff => profile?.role == UserRole.staff;

  bool get needsRegistration =>
      isAuthenticated &&
      !isAdmin &&
      !isStaff &&
      (profile == null ||
          profile!.name.trim().isEmpty ||
          profile!.name.trim() == 'New Student' ||
          addresses.isEmpty);

  DeliveryAddress? get defaultAddress {
    if (addresses.isEmpty) return null;
    return addresses.firstWhere(
      (a) => a.isDefault,
      orElse: () => addresses.first,
    );
  }
}

class SupabaseSessionStore {
  SupabaseSessionStore({
    this.onLoadToken,
    this.onSaveToken,
    this.onClearToken,
  });

  final Future<String?> Function()? onLoadToken;
  final Future<void> Function(String token)? onSaveToken;
  final Future<void> Function()? onClearToken;

  String? _token;

  Future<String?> getToken() async {
    if (_token != null && _token!.isNotEmpty) return _token;
    if (onLoadToken != null) {
      _token = await onLoadToken!();
    }
    return _token;
  }

  Future<void> setToken(String token) async {
    _token = token;
    if (onSaveToken != null) {
      await onSaveToken!(token);
    }
  }

  Future<void> clear() async {
    _token = null;
    if (onClearToken != null) {
      await onClearToken!();
    }
  }
}

abstract class AuthRepository {
  Future<AuthSessionState> restoreSession();

  Future<AuthSessionState> signInWithPhonePassword({
    required String phoneE164,
    required String password,
  });

  Future<AuthSessionState> signUpWithPhonePassword({
    required String phoneE164,
    required String password,
  });

  Future<AuthSessionState> completeRegistration({
    required String name,
    required String email,
    required String phoneE164,
    required DeliveryAddress address,
  });

  Future<void> saveAddress(DeliveryAddress address);

  Future<void> setDefaultAddress(String addressId);

  Future<void> signOut();

  /// Sends a 6-digit verification code to the user's email from ragavkrr14@gmail.com.
  Future<void> requestPasswordResetCode({
    required String phoneE164,
    required String email,
  });

  /// Verifies the 6-digit email code (SHA-256) and updates the password only if it matches.
  Future<void> verifyCodeAndChangePassword({
    required String phoneE164,
    required String code,
    required String newPassword,
  });
}
