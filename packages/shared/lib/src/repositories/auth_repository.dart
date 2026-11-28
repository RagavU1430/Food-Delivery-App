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

  bool get needsRegistration =>
      isAuthenticated &&
      !isAdmin &&
      (profile == null || profile!.name.trim().isEmpty || addresses.isEmpty);

  DeliveryAddress? get defaultAddress {
    if (addresses.isEmpty) return null;
    return addresses.firstWhere(
      (a) => a.isDefault,
      orElse: () => addresses.first,
    );
  }
}

abstract class AuthRepository {
  Future<AuthSessionState> restoreSession();

  Future<void> sendOtp({required String phoneE164});

  Future<AuthSessionState> verifyOtp({
    required String phoneE164,
    required String otp,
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
}

