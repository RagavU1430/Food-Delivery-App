import 'dart:convert';

import '../models/address.dart';
import '../models/menu_item.dart';
import '../models/user_profile.dart';
import '../utils/auth_security.dart';
import 'auth_repository.dart';
import 'menu_repository.dart';

/// Local preview repository used when USE_MOCK_BACKEND=true (before Supabase setup).
/// Supports optional persistence callbacks so login survives app restarts.
class MockAuthRepository implements AuthRepository {
  MockAuthRepository({
    this.onLoadSession,
    this.onSaveSession,
    this.onClearSession,
  });

  static const demoOtp = '123456';

  final Future<String?> Function()? onLoadSession;
  final Future<void> Function(String sessionJson)? onSaveSession;
  final Future<void> Function()? onClearSession;

  String? _activePhone;
  UserProfile? _profile;
  final List<DeliveryAddress> _addresses = [];
  final Map<String, String> _passwordDigests = {};
  final Map<String, String> _resetCodeHashes = {};

  @override
  Future<AuthSessionState> restoreSession() async {
    await Future<void>.delayed(const Duration(milliseconds: 350));
    if (_activePhone == null && onLoadSession != null) {
      final raw = await onLoadSession!();
      if (raw != null && raw.isNotEmpty) {
        try {
          final map = jsonDecode(raw) as Map<String, dynamic>;
          _activePhone = map['phone'] as String?;
          final profileMap = map['profile'] as Map<String, dynamic>?;
          _profile =
              profileMap != null ? UserProfile.fromJson(profileMap) : null;
          final addrList = (map['addresses'] as List<dynamic>?) ?? const [];
          _addresses
            ..clear()
            ..addAll(
              addrList.map(
                (a) => DeliveryAddress.fromJson(a as Map<String, dynamic>),
              ),
            );
        } catch (_) {
          _activePhone = null;
          _profile = null;
          _addresses.clear();
        }
      }
    }
    if (_activePhone == null) {
      return const AuthSessionState(isAuthenticated: false);
    }
    return AuthSessionState(
      isAuthenticated: true,
      userId: 'demo-user-001',
      phone: _activePhone,
      profile: _profile,
      addresses: List.unmodifiable(_addresses),
    );
  }

  Future<void> _persist() async {
    if (onSaveSession == null || _activePhone == null) return;
    final payload = jsonEncode({
      'phone': _activePhone,
      'profile': _profile?.toJson(),
      'addresses': _addresses.map((a) => a.toJson()).toList(),
    });
    await onSaveSession!(payload);
  }

  @override
  Future<AuthSessionState> signInWithPhonePassword({
    required String phoneE164,
    required String password,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (password.length < 6) {
      throw Exception('Wrong number or password');
    }
    // Hash credentials with SHA-256 even in mock mode so no plaintext secret is stored.
    final digest = AuthSecurity.hashLoginCredentials(
      phoneE164: phoneE164,
      password: password,
    );
    final existingDigest = _passwordDigests[phoneE164];
    if (existingDigest != null && existingDigest != digest) {
      throw Exception('Wrong number or password');
    }
    _passwordDigests[phoneE164] = digest;
    _activePhone = phoneE164;

    if (phoneE164 == '+91123456789' && password == 'delivery') {
      _profile = UserProfile(
        id: 'delivery-staff-001',
        name: 'Delivery Partner',
        phone: phoneE164,
        email: '',
        role: UserRole.staff,
      );
    } else if (phoneE164.endsWith('99999') && _profile == null) {
      _profile = UserProfile(
        id: 'demo-user-001',
        name: 'Aarav Sharma',
        phone: phoneE164,
        email: '',
      );
      _addresses
        ..clear()
        ..add(
          const DeliveryAddress(
            id: 'addr-1',
            userId: 'demo-user-001',
            label: AddressLabel.pg,
            pgName: 'Sri Sai Residency PG',
            roomNo: '304',
            street: '4th Cross, Koramangala 6th Block',
            area: 'Koramangala',
            landmark: 'Opposite Metro Pillar 42',
            pincode: '560095',
            lat: 12.9352,
            lng: 77.6245,
            isDefault: true,
          ),
        );
    }

    await _persist();
    return AuthSessionState(
      isAuthenticated: true,
      userId: 'demo-user-001',
      phone: _activePhone,
      profile: _profile,
      addresses: List.unmodifiable(_addresses),
    );
  }

  @override
  Future<AuthSessionState> signUpWithPhonePassword({
    required String phoneE164,
    required String password,
  }) =>
      signInWithPhonePassword(phoneE164: phoneE164, password: password);

  @override
  Future<AuthSessionState> completeRegistration({
    required String name,
    required String email,
    required String phoneE164,
    required DeliveryAddress address,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 450));
    _activePhone = phoneE164;
    _profile = UserProfile(
      id: 'demo-user-001',
      name: name.trim(),
      phone: phoneE164,
      email: email.trim(),
    );
    _addresses
      ..clear()
      ..add(
        address.copyWith(
          id: 'addr-${DateTime.now().millisecondsSinceEpoch}',
          userId: 'demo-user-001',
          isDefault: true,
        ),
      );
    await _persist();
    return AuthSessionState(
      isAuthenticated: true,
      userId: 'demo-user-001',
      phone: _activePhone,
      profile: _profile,
      addresses: List.unmodifiable(_addresses),
    );
  }

  @override
  Future<void> saveAddress(DeliveryAddress address) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (address.isDefault) {
      for (var i = 0; i < _addresses.length; i++) {
        _addresses[i] = _addresses[i].copyWith(isDefault: false);
      }
    }
    _addresses.add(
      address.copyWith(
        id: 'addr-${DateTime.now().millisecondsSinceEpoch}',
        userId: 'demo-user-001',
      ),
    );
    await _persist();
  }

  @override
  Future<void> setDefaultAddress(String addressId) async {
    for (var i = 0; i < _addresses.length; i++) {
      _addresses[i] =
          _addresses[i].copyWith(isDefault: _addresses[i].id == addressId);
    }
    await _persist();
  }

  @override
  Future<void> signOut() async {
    _activePhone = null;
    _profile = null;
    _addresses.clear();
    if (onClearSession != null) {
      await onClearSession!();
    }
  }

  @override
  Future<void> requestPasswordResetCode({
    required String phoneE164,
    required String email,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 200));
    if (phoneE164 == '+910000000000') {
      throw Exception('Mobile number is not registered');
    }
    _resetCodeHashes[phoneE164] = AuthSecurity.sha256Hex(demoOtp);
  }

  @override
  Future<void> verifyCodeAndChangePassword({
    required String phoneE164,
    required String code,
    required String newPassword,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final expectedHash = _resetCodeHashes[phoneE164];
    final providedHash = AuthSecurity.sha256Hex(code.trim());
    if (expectedHash == null || expectedHash != providedHash) {
      throw Exception('Invalid verification code');
    }
    if (newPassword.trim().length < 6) {
      throw Exception('Password must be at least 6 characters');
    }
    _resetCodeHashes.remove(phoneE164);
    _passwordDigests[phoneE164] = AuthSecurity.hashLoginCredentials(
      phoneE164: phoneE164,
      password: newPassword,
    );
  }
}

class MockMenuRepository implements MenuRepository {
  @override
  Future<List<MenuItem>> fetchMenuItems() async {
    await Future<void>.delayed(const Duration(milliseconds: 650));
    return const [
      MenuItem(
        id: 'm-b1',
        name: 'Podi Idli',
        mealType: MealType.breakfast,
        isVeg: true,
        servingQty: '3 mini idlis + chutney',
        calories: 180,
        proteinG: 6,
        carbsG: 30,
        fatG: 4,
        price: 45,
        imageUrl:
            'https://lh3.googleusercontent.com/aida-public/AB6AXuBJ5Rqf1AJsDtfNsBskJhTcpMLQs6KqNm4mSLsx7mOpjU02alH2C3bHYtBHOdHXXtzhHuuauXn7A1PoNz2JlfeyFhMNBLSUwEqODrE8MW2pHclIPMZMI-UfjIHi7BgQ9ySGYheoybigkAHDcFu0kDtK19to-U1UeOU1ALLeHUzZ3J4NBmiWqGyeY_QyUps9OVhXRQKa2DWG0zgho1b42l2VMzxKMq-ROHdJFu39hqU',
        isAvailable: true,
        sortOrder: 1,
      ),
      MenuItem(
        id: 'm-b2',
        name: 'Masala Dosa',
        mealType: MealType.breakfast,
        isVeg: true,
        servingQty: '1 crisp dosa + sambar',
        calories: 320,
        proteinG: 8,
        carbsG: 48,
        fatG: 10,
        price: 60,
        imageUrl:
            'https://lh3.googleusercontent.com/aida-public/AB6AXuCD5XM9F_zpBPR8Q1k_YnretyNd5w4nluUaFVGDJ4yER60Myds3aFLG7QZ8stD8q2p8N0J0zl4SlemLmzN5VFd-Ok3S0BiHdQ2XwddG74tlNHD2FB9IVBXVrMJZtdmgIwrBxiLdf4fYoj1Fpa4ebLgxMPGQGmBdYoHcyAsyhBVbYsgKyvEzlRHvuyO4HxXoGQ03DFdh-AUwdyv_vUv7XR6kpEPiVx9LOPTqhdqIQJ0',
        isAvailable: true,
        sortOrder: 2,
      ),
      MenuItem(
        id: 'm-b3',
        name: 'Egg Bhurji & 2 Pav',
        mealType: MealType.breakfast,
        isVeg: false,
        servingQty: '2 eggs + 2 toasted pav',
        calories: 390,
        proteinG: 18,
        carbsG: 36,
        fatG: 18,
        price: 75,
        imageUrl:
            'https://lh3.googleusercontent.com/aida-public/AB6AXuACCJaq7ehoSUbsQT_sZC9WXwnW-K81YTL1N8_ayxncVWBDQjU58Xu9FzBVGfSV7-hRFgGU00UcfVgMRCasysyAbM10J6IG1tt3Q5GizXIHkvUsrc5G9rpyfmDJR2CgKYsVlQXu-_JfJkbILOybydUcHO1wOFuxAK6i0GsxnUgdm_kTcg1ngU6lns9hVt3EutYO6V9vN1WXWiFNdF51Ev_d18iMN7YC_ha3G9ayfJU',
        isAvailable: true,
        sortOrder: 3,
      ),
      MenuItem(
        id: 'm-b4',
        name: 'Aloo Paratha Combo',
        mealType: MealType.breakfast,
        isVeg: true,
        servingQty: '2 parathas + curd & pickle',
        calories: 440,
        proteinG: 11,
        carbsG: 62,
        fatG: 15,
        price: 70,
        isAvailable: false,
        sortOrder: 4,
      ),
      MenuItem(
        id: 'm-l1',
        name: 'Homestyle Veg Thali',
        mealType: MealType.lunch,
        isVeg: true,
        servingQty: '2 rotis, rice, dal, sabzi, curd',
        calories: 620,
        proteinG: 19,
        carbsG: 86,
        fatG: 20,
        price: 95,
        imageUrl:
            'https://lh3.googleusercontent.com/aida-public/AB6AXuCM5_xwKRPnzn5FbMQPwH17ojDxjlone2m-F4FbFcb9qlYw4DJ2vlw91Bvfsqkpz2lYwMVkJYnA7W9HVn5u0MuPcQFd739LE-RuNrBXeu7_AiP3iwCPlhjHX7BDOROnrlZn7CjD3FUcPouup69Z_IppehVZ_MFR5d0d6F0KkY1BgvO6YhAH1WYOQ5YKYwvTtZsCLsmxTVYa188rn_GZL3wbn_XBW_Sea1TGULSs_uE',
        isAvailable: true,
        sortOrder: 5,
      ),
      MenuItem(
        id: 'm-l2',
        name: 'Rajma Chawal Bowl',
        mealType: MealType.lunch,
        isVeg: true,
        servingQty: '400 g bowl + salad',
        calories: 510,
        proteinG: 17,
        carbsG: 78,
        fatG: 12,
        price: 85,
        isAvailable: true,
        sortOrder: 6,
      ),
      MenuItem(
        id: 'm-l3',
        name: 'Chicken Curry Rice Box',
        mealType: MealType.lunch,
        isVeg: false,
        servingQty: '200 g curry + steamed rice',
        calories: 640,
        proteinG: 34,
        carbsG: 68,
        fatG: 22,
        price: 130,
        isAvailable: true,
        sortOrder: 7,
      ),
      MenuItem(
        id: 'm-d1',
        name: 'Paneer Bhurji & 3 Phulkas',
        mealType: MealType.dinner,
        isVeg: true,
        servingQty: '150 g paneer + 3 phulkas',
        calories: 540,
        proteinG: 24,
        carbsG: 56,
        fatG: 22,
        price: 110,
        imageUrl:
            'https://lh3.googleusercontent.com/aida-public/AB6AXuDvS7MsgP9R_9qDH12PSKhLhAJ2GwQe-dPs58miyiuzhauA-HeST83gaqY7rEe1SOQLf7W5wMM8BRRRfqLGoi9RE-Nf2UayNe7ZStMum1_N7QOOy0QfwgIO0l-mSOgGpSjoMzYVDHILyNVM_WNpv_5VdrEqmNVzP1TjSR31PnUgTCudY2UcHNfxRVCYL33RG4ToK8TsL0WZUvZGET8Wrx5gYR9KVpNB3M2sLfxO23U',
        isAvailable: true,
        sortOrder: 8,
      ),
      MenuItem(
        id: 'm-d2',
        name: 'Dal Tadka & Jeera Rice',
        mealType: MealType.dinner,
        isVeg: true,
        servingQty: '380 g combo + onion salad',
        calories: 470,
        proteinG: 15,
        carbsG: 72,
        fatG: 12,
        price: 80,
        isAvailable: true,
        sortOrder: 9,
      ),
      MenuItem(
        id: 'm-d3',
        name: 'Grilled Chicken & Herb Rice',
        mealType: MealType.dinner,
        isVeg: false,
        servingQty: '180 g breast + 200 g rice',
        calories: 560,
        proteinG: 38,
        carbsG: 58,
        fatG: 14,
        price: 145,
        isAvailable: false,
        sortOrder: 10,
      ),
    ];
  }
}

