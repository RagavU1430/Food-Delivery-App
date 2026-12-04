import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pg_food_shared/pg_food_shared.dart';
import 'package:pg_food_student/core/providers/app_providers.dart';
import 'package:pg_food_student/core/router/app_router.dart';
import 'package:pg_food_student/core/theme/app_theme.dart';
import 'package:pg_food_student/features/admin/providers/admin_controller.dart';
import 'package:pg_food_student/features/auth/providers/auth_controller.dart';
import 'package:pg_food_student/features/auth/screens/forgot_password_screen.dart';
import 'package:pg_food_student/features/auth/screens/login_screen.dart';
import 'package:pg_food_student/features/delivery/screens/delivery_screen.dart';
import 'package:pg_food_student/features/menu/screens/menu_screen.dart';
import 'package:pg_food_student/features/navigation/main_shell_screen.dart';
import 'package:pg_food_student/features/wallet/providers/commerce_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _TestAdminRepository implements AdminRepository {
  _TestAdminRepository({
    required List<MenuItem> initialMenu,
    required LocalCommerceEngine engine,
  })  : _menu = List.of(initialMenu),
        _engine = engine;

  final List<MenuItem> _menu;
  final LocalCommerceEngine _engine;
  final List<AdminAllowlistEntry> _allowlist = [
    AdminAllowlistEntry(
      phone: '+919360376757',
      note: 'Primary Root Admin',
      isRoot: true,
      createdAt: DateTime(2026, 1, 1),
    ),
    AdminAllowlistEntry(
      phone: '+919965681054',
      note: 'Secondary Root Admin',
      isRoot: true,
      createdAt: DateTime(2026, 1, 1),
    ),
  ];

  final List<AdminUserSummary> _users = [
    AdminUserSummary(
      id: 'admin-1',
      name: 'PG Food Admin',
      phone: '+919360376757',
      email: 'admin@pgfood.in',
      role: UserRole.admin,
      isActive: true,
      balance: 0,
      activeSubscriptions: 0,
      isRootAdmin: true,
      createdAt: DateTime(2026, 1, 1),
    ),
    AdminUserSummary(
      id: 'student-1',
      name: 'Ragav M',
      phone: '+919876543210',
      email: 'ragav@college.edu',
      role: UserRole.customer,
      isActive: true,
      balance: 250,
      activeSubscriptions: 1,
      isRootAdmin: false,
      createdAt: DateTime(2026, 1, 2),
    ),
  ];

  final List<AdminOrderView> _deliveryOrders = [
    AdminOrderView(
      order: MealOrder(
        id: 'ord-del-1',
        userId: 'student-1',
        menuItemId: 'm1',
        itemName: 'Podi Idli',
        isVeg: true,
        mealType: MealType.breakfast,
        unitPrice: 45,
        total: 45,
        orderDate: DateTime.now(),
        status: MealOrderStatus.confirmed,
        confirmedAt: DateTime.now(),
        createdAt: DateTime.now(),
      ),
      userName: 'Ragav M',
      userPhone: '+919876543210',
      addressSummary: 'Sri Sai PG, Room 304',
    ),
  ];

  @override
  Future<List<AdminOrderView>> fetchDeliveryOrders() async =>
      List.of(_deliveryOrders);

  @override
  Future<AdminDashboardSnapshot> fetchDashboard() async {
    return AdminDashboardSnapshot(
      users: List.of(_users),
      allowlist: List.of(_allowlist),
      menuItems: List.of(_menu),
      settings: _engine.settings,
      supportPhone: _engine.settings.supportPhone,
    );
  }

  @override
  Future<void> addAdminPhone({required String phone, String note = ''}) async {
    final normalized = phone.startsWith('+91') ? phone : '+91${phone.trim()}';
    _allowlist.add(
      AdminAllowlistEntry(
        phone: normalized,
        note: note,
        isRoot: false,
        createdAt: DateTime.now(),
      ),
    );
  }

  @override
  Future<void> removeAdminPhone(String phone) async {
    _allowlist.removeWhere((e) => e.phone == phone && !e.isRoot);
  }

  @override
  Future<int> adjustUserWallet({
    required String userId,
    required int amount,
    required String note,
  }) async =>
      amount;

  @override
  Future<void> approvePayment(String paymentId) async {}

  @override
  Future<void> deleteMenuItem(String itemId) async {
    _menu.removeWhere((m) => m.id == itemId);
  }

  @override
  Future<int> generateDailyOrders({required DateTime targetDate}) async => 1;

  @override
  Future<MenuItem> saveMenuItem({
    String? id,
    required String name,
    required MealType mealType,
    required bool isVeg,
    required String servingQty,
    required int calories,
    required int proteinG,
    required int carbsG,
    required int fatG,
    required int price,
    String? imageUrl,
    required bool isAvailable,
    required int sortOrder,
  }) async {
    final item = MenuItem(
      id: id ?? 'new-${_menu.length + 1}',
      name: name,
      mealType: mealType,
      isVeg: isVeg,
      servingQty: servingQty,
      calories: calories,
      proteinG: proteinG,
      carbsG: carbsG,
      fatG: fatG,
      price: price,
      imageUrl: imageUrl,
      isAvailable: isAvailable,
      sortOrder: sortOrder,
    );
    _menu.add(item);
    return item;
  }

  @override
  Future<void> setSubscriptionStatus({
    required String subscriptionId,
    required SubscriptionStatus status,
  }) async {}

  @override
  Future<void> setUserRole({
    required String userId,
    required UserRole role,
  }) async {}

  @override
  Future<void> toggleMenuAvailability({
    required String itemId,
    required bool isAvailable,
  }) async {}

  @override
  Future<void> toggleUserActive({
    required String userId,
    required bool isActive,
  }) async {}

  @override
  Future<void> updateOrderStatus({
    required String orderId,
    required MealOrderStatus status,
  }) async {
    final idx = _deliveryOrders.indexWhere((o) => o.order.id == orderId);
    if (idx >= 0) {
      final view = _deliveryOrders[idx];
      final now = DateTime.now();
      _deliveryOrders[idx] = AdminOrderView(
        order: view.order.copyWith(
          status: status,
          dispatchedAt: status == MealOrderStatus.dispatched
              ? now
              : view.order.dispatchedAt,
          deliveredAt: status == MealOrderStatus.delivered
              ? now
              : view.order.deliveredAt,
        ),
        userName: view.userName,
        userPhone: view.userPhone,
        addressSummary: view.addressSummary,
      );
    }
  }

  @override
  Future<void> updateSettings({
    required int cutoffHours,
    required int minTopUp,
    required int maxTopUp,
    required String supportPhone,
  }) async {
    _engine.updateSettings(
      _engine.settings.copyWith(
        cutoffHours: cutoffHours,
        topUpLimits: TopUpLimits(min: minTopUp, max: maxTopUp),
        supportPhone: supportPhone.trim(),
      ),
    );
  }

  @override
  Future<List<SupportTicket>> fetchSupportTickets() async =>
      List.of(_engine.allTickets);

  @override
  Future<SupportTicket> updateSupportTicket({
    required String ticketId,
    required SupportTicketStatus status,
    String staffReply = '',
  }) =>
      _engine.updateSupportTicket(
        ticketId: ticketId,
        status: status,
        staffReply: staffReply,
      );
}

List<Override> _testOverrides() {
  final engine = LocalCommerceEngine();
  final authRepo = MockAuthRepository(
    onLoadSession: () async {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString('pg_food_mock_session_v1');
    },
    onSaveSession: (json) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('pg_food_mock_session_v1', json);
    },
    onClearSession: () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('pg_food_mock_session_v1');
    },
  );
  final adminRepo = _TestAdminRepository(
    engine: engine,
    initialMenu: const [
      MenuItem(
        id: 'b-1',
        name: 'Podi Idli',
        mealType: MealType.breakfast,
        isVeg: true,
        servingQty: '3 mini idlis + chutney',
        calories: 180,
        proteinG: 6,
        price: 45,
        isAvailable: true,
      ),
    ],
  );

  return [
    authRepositoryProvider.overrideWithValue(authRepo),
    menuRepositoryProvider.overrideWithValue(MockMenuRepository()),
    walletRepositoryProvider.overrideWithValue(LocalWalletRepository(engine)),
    subscriptionRepositoryProvider
        .overrideWithValue(LocalSubscriptionRepository(engine)),
    orderRepositoryProvider.overrideWithValue(LocalOrderRepository(engine)),
    adminRepositoryProvider.overrideWithValue(adminRepo),
  ];
}

class _FailingSignInAuthRepository extends MockAuthRepository {
  @override
  Future<AuthSessionState> signInWithPhonePassword({
    required String phoneE164,
    required String password,
  }) async {
    throw Exception(
      'PostgrestException(message: invalid credentials hash mismatch, code: P0001, details: stack trace)',
    );
  }
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AuthSecurity', () {
    test('hashes login credentials with deterministic SHA-256 hex', () {
      final hash1 = AuthSecurity.hashLoginCredentials(
        phoneE164: '+919876543210',
        password: 'secret123',
      );
      final hash2 = AuthSecurity.hashLoginCredentials(
        phoneE164: '+919876543210',
        password: 'secret123',
      );
      expect(hash1, hash2);
      expect(hash1.length, 64);
      expect(hash1.contains('secret123'), isFalse);
    });
  });

  group('AuthValidators', () {
    test('validates 10-digit Indian mobile numbers', () {
      expect(AuthValidators.validatePhone('9876543210'), isNull);
      expect(AuthValidators.validatePhone('1234567890'), isNotNull);
      expect(AuthValidators.validatePhone('98765'), isNotNull);
    });

    test('validates 6-digit OTP and pincode', () {
      expect(AuthValidators.validateOtp('123456'), isNull);
      expect(AuthValidators.validateOtp('12345'), isNotNull);
      expect(AuthValidators.validatePincode('560095'), isNull);
      expect(AuthValidators.validatePincode('56009'), isNotNull);
    });

    test('validates full name length and email format', () {
      expect(AuthValidators.validateName('A'), isNotNull);
      expect(AuthValidators.validateName('Aarav Sharma'), isNull);
      expect(AuthValidators.validateEmail('bad-email'), isNotNull);
      expect(AuthValidators.validateEmail('aarav@college.edu'), isNull);
    });
  });

  testWidgets('LoginScreen shows mobile + password login without OTP', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: _testOverrides(),
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const LoginScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.text('Student login'), findsOneWidget);
    expect(find.text('Send OTP'), findsNothing);
    expect(find.text('Email address'), findsNothing);
    expect(find.text('Sign In'), findsWidgets);
    expect(find.text('Create Account'), findsOneWidget);
    expect(find.text('Forgot password?'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_back_rounded), findsNothing);
    expect(find.byIcon(Icons.refresh_rounded), findsNothing);
    expect(find.byIcon(Icons.home_outlined), findsNothing);

    await tester.ensureVisible(find.text('Sign In').last);
    await tester.tap(find.text('Sign In').last);
    await tester.pump();

    expect(
      find.text('Enter a valid 10-digit Indian mobile number'),
      findsOneWidget,
    );
    expect(
      find.text('Password must be at least 6 characters'),
      findsOneWidget,
    );

    // Switch to Create Account mode and confirm still mobile + password only (no email)
    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();
    expect(find.text('Mobile number'), findsOneWidget);
    expect(find.text('Email address'), findsNothing);
    expect(find.text('Forgot password?'), findsNothing);
    expect(find.byIcon(Icons.arrow_back_rounded), findsNothing);
    expect(find.byIcon(Icons.refresh_rounded), findsNothing);
    expect(find.byIcon(Icons.home_outlined), findsNothing);
  });

  testWidgets('LoginScreen shows concise Wrong number or password on Sign In error',
      (tester) async {
    final overrides = _testOverrides();
    overrides[0] = authRepositoryProvider.overrideWithValue(
      _FailingSignInAuthRepository(),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const LoginScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, '9876543210');
    await tester.enterText(find.byType(TextFormField).last, 'wrongpass');
    await tester.ensureVisible(find.text('Sign In').last);
    await tester.tap(find.text('Sign In').last);
    await tester.pumpAndSettle();

    expect(find.text('Wrong number or password'), findsOneWidget);
    expect(find.textContaining('PostgrestException'), findsNothing);
  });

  testWidgets('Returning logged-in user skips login and goes directly to homepage',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'pg_food_mock_session_v1': jsonEncode({
        'phone': '+919876543210',
        'profile': {
          'id': 'demo-user-001',
          'name': 'Ragav M',
          'phone': '+919876543210',
          'email': 'ragav@college.edu',
          'role': 'customer',
          'is_active': true,
        },
        'addresses': [
          {
            'id': 'addr-1',
            'user_id': 'demo-user-001',
            'label': 'PG',
            'pg_name': 'Hostel Block B',
            'room_no': '304',
            'street': 'Campus Road',
            'area': 'Pilani',
            'pincode': '333031',
            'is_default': true,
          },
        ],
      }),
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: _testOverrides(),
        child: Consumer(
          builder: (context, ref, _) {
            return MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: ref.watch(appRouterProvider),
            );
          },
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    await tester.pump(const Duration(milliseconds: 750));
    await tester.pumpAndSettle();

    expect(find.text('Student login'), findsNothing);
    await tester.tap(find.text('Breakfast'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Podi Idli'),
      200,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ).last,
    );
    expect(find.text('Podi Idli').first, findsOneWidget);
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Admin'), findsNothing);
  });

  testWidgets('Admin user (+919360376757) accesses Admin Panel and manages admins',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'pg_food_mock_session_v1': jsonEncode({
        'phone': '+919360376757',
        'profile': {
          'id': 'admin-1',
          'name': 'PG Food Admin',
          'phone': '+919360376757',
          'email': 'admin@pgfood.in',
          'role': 'admin',
          'is_active': true,
        },
        'addresses': [],
      }),
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: _testOverrides(),
        child: Consumer(
          builder: (context, ref, _) {
            return MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: ref.watch(appRouterProvider),
            );
          },
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 750));
    await tester.pumpAndSettle();

    // Admin skips registration even with empty addresses and sees Admin tab
    expect(find.text('Admin'), findsOneWidget);
    await tester.tap(find.text('Admin'));
    await tester.pumpAndSettle();

    expect(find.text('Admin Panel'), findsOneWidget);
    expect(find.text('Daily Kitchen Order Run'), findsOneWidget);

    await tester.tap(find.text('Admins'));
    await tester.pumpAndSettle();

    expect(find.text('Grant Admin by Mobile Number'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('+919965681054'),
      200,
      scrollable: find
          .ancestor(
            of: find.text('Grant Admin by Mobile Number'),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text('+919360376757'), findsWidgets);
    expect(find.text('+919965681054'), findsOneWidget);
  });

  testWidgets('MenuScreen de-congested Stitch layout has no horizontal swipe & supports tomorrow cancel',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'pg_food_mock_session_v1': jsonEncode({
        'phone': '+919876543210',
        'profile': {
          'id': 'demo-user-001',
          'name': 'Ragav M',
          'phone': '+919876543210',
          'email': 'ragav@college.edu',
          'role': 'customer',
          'is_active': true,
        },
        'addresses': [
          {
            'id': 'addr-1',
            'user_id': 'demo-user-001',
            'label': 'pg',
            'pg_name': 'Green Nest PG',
            'room_no': '204',
            'street': '4th Cross',
            'area': 'Koramangala',
            'pincode': '560034',
            'is_default': true,
          },
        ],
      }),
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: _testOverrides(),
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const Scaffold(body: MenuScreen()),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Breakfast'));
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.arrow_back_rounded), findsNothing);
    expect(find.byIcon(Icons.refresh_rounded), findsNothing);
    expect(find.byIcon(Icons.home_outlined), findsNothing);
    expect(find.text('Breakfast'), findsOneWidget);
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('Dinner'), findsOneWidget);
    expect(find.text('Subscribe to Breakfast · ₹45/day'), findsOneWidget);
    expect(find.text('Swipe Breakfast Meals'), findsNothing);
    expect(find.text('Podi Idli').first, findsOneWidget);
    expect(find.text('Macro Split'), findsOneWidget);

    // Tapping Subscribe to Breakfast opens fixed-menu confirmation directly (no dish picker)
    await tester.tap(find.text('Subscribe to Breakfast · ₹45/day'));
    await tester.pumpAndSettle();
    expect(
      find.text('Choose your default daily breakfast dish. You can change or cancel individual days anytime.'),
      findsNothing,
    );
    expect(find.text('Activate Breakfast Subscription'), findsOneWidget);
    // Back to Menu may be below viewport in test harness - use ensureVisible before tap
    await tester.ensureVisible(find.text('Back to Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back to Menu'), warnIfMissed: false);
    await tester.pumpAndSettle();

    // "Currently unavailable" is in the menu list; scroll down if needed
    final scrollables = find.byType(Scrollable);
    if (scrollables.evaluate().isNotEmpty) {
      await tester.scrollUntilVisible(
        find.text('Currently unavailable'),
        200,
        scrollable: scrollables.first,
      );
    }
    expect(find.text('Currently unavailable'), findsOneWidget);

    // Switch to Dinner tab and confirm sticky Subscribe to Dinner button
    await tester.tap(find.text('Dinner'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Subscribe to Dinner'), findsOneWidget);

    // Switch to Lunch tab and confirm sticky Subscribe to Lunch button + detail
    await tester.tap(find.text('Lunch'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Subscribe to Lunch'), findsOneWidget);
    expect(find.text('Homestyle Veg Thali').first, findsOneWidget);

    // Open Stitch Meal Detail screen
    await tester.tap(find.text('Macro Split'));
    await tester.pumpAndSettle();
    expect(find.text('Lunch Nutrition'), findsOneWidget);
    expect(find.text('Balanced Fuel'), findsOneWidget);
  });

  testWidgets('Insufficient balance warning disappears after adding sufficient money',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'pg_food_mock_session_v1': jsonEncode({
        'phone': '+919876543210',
        'profile': {
          'id': 'demo-user-001',
          'name': 'Ragav M',
          'phone': '+919876543210',
          'email': 'ragav@college.edu',
          'role': 'customer',
          'is_active': true,
        },
        'addresses': [],
      }),
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: _testOverrides(),
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const MainShellScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MainShellScreen)),
    );
    final controller = container.read(commerceControllerProvider.notifier);

    // Activate Breakfast ₹45/day on ₹0 balance -> creates failed order & shows warning
    final now = DateTime.now();
    await controller.activateSubscription(
      item: const MenuItem(
        id: 'b-1',
        name: 'Podi Idli',
        mealType: MealType.breakfast,
        isVeg: true,
        servingQty: '3 pcs + chutney',
        calories: 380,
        proteinG: 12,
        price: 45,
        isAvailable: true,
      ),
      startDate: DateTime(now.year, now.month, now.day),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Breakfast'));
    await tester.pumpAndSettle();

    expect(find.text('Insufficient Wallet Balance'), findsOneWidget);

    final menuCancelFinder = find.descendant(
      of: find.byType(MenuScreen),
      matching: find.text('Cancel Food'),
    );
    final menuListFinder = find.descendant(
      of: find.byType(MenuScreen),
      matching: find.byType(ListView),
    );
    await tester.drag(menuListFinder.first, const Offset(0, -320));
    await tester.pumpAndSettle();
    expect(find.text('Skip Tomorrow\'s Food'), findsWidgets);
    expect(find.text('Cancel Food'), findsWidgets);
    await tester.tap(menuCancelFinder);
    await tester.pumpAndSettle();
    expect(find.text('Cancel Tomorrow\'s Food'), findsOneWidget);
    await tester.ensureVisible(find.text('Confirm Cancellation (Save ₹45)'));
    await tester.tap(find.text('Confirm Cancellation (Save ₹45)'));
    await tester.pumpAndSettle();
    expect(find.text('Tomorrow\'s Breakfast Skipped'), findsOneWidget);

    // Recharge ₹250 (>= ₹45/day) -> insufficient balance warning must clear on Home & Wallet
    final payment = await controller.rechargeWallet(
      amount: 250,
      method: PaymentMethod.upi,
      gatewaySuccess: true,
    );
    expect(payment?.status, PaymentStatus.paid);
    await tester.pumpAndSettle();

    expect(find.text('Insufficient Wallet Balance'), findsNothing);
    expect(container.read(commerceControllerProvider).hasInsufficientBalanceIssue, isFalse);

    await tester.tap(find.text('Wallet'));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Wallet balance is too low for upcoming confirmed meals. Add money so future orders confirm automatically.',
      ),
      findsNothing,
    );
  });

  testWidgets('MainShellScreen shows ₹0 wallet, quick recharge buttons, and Orders & Plans',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: _testOverrides(),
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const MainShellScreen(),
        ),
      ),
    );

    await tester.pump(const Duration(milliseconds: 800));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Orders'));
    await tester.pumpAndSettle();
    expect(find.text('Orders & Plans'), findsOneWidget);
    expect(find.text('My Subscriptions'), findsOneWidget);

    await tester.tap(find.text('Wallet'));
    await tester.pumpAndSettle();
    expect(find.text('Wallet & Ledger'), findsOneWidget);
    expect(find.text('₹0.00'), findsOneWidget);

    // Open flexible recharge sheet and verify quick buttons + custom amount
    await tester.tap(find.text('Add Money'));
    await tester.pumpAndSettle();
    expect(find.text('₹100'), findsOneWidget);
    expect(find.text('₹250'), findsOneWidget);
    expect(find.text('₹500'), findsOneWidget);
    expect(find.text('₹1000'), findsOneWidget);
    expect(find.text('Custom Amount (₹)'), findsOneWidget);
  });

  testWidgets('ForgotPasswordScreen sends email OTP and resets only when code matches',
      (tester) async {
    final mockAuth = MockAuthRepository();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ..._testOverrides(),
          authRepositoryProvider.overrideWithValue(mockAuth),
        ],
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const ForgotPasswordScreen(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    expect(find.text('Forgot Password'), findsOneWidget);
    expect(find.text('Reset via Email Code'), findsOneWidget);

    final step0Fields = find.byType(TextFormField);
    await tester.enterText(step0Fields.at(0), '9876543210');
    await tester.enterText(step0Fields.at(1), 'student@gmail.com');
    await tester.ensureVisible(find.text('Send Verification Code'));
    await tester.tap(find.text('Send Verification Code'));
    await tester.pumpAndSettle();

    expect(find.text('Enter 6-digit email code'), findsOneWidget);
    expect(find.text('student@gmail.com'), findsOneWidget);

    // Wrong code must NOT reset password
    final step1Fields = find.byType(TextFormField);
    await tester.enterText(step1Fields.at(0), '999999');
    await tester.enterText(step1Fields.at(1), 'newpass123');
    await tester.enterText(step1Fields.at(2), 'newpass123');
    await tester.ensureVisible(find.text('Verify Code & Reset Password'));
    await tester.tap(find.text('Verify Code & Reset Password'));
    await tester.pumpAndSettle();

    expect(find.text('Invalid verification code'), findsOneWidget);
    expect(find.text('Password updated!'), findsNothing);

    // Matching code resets password
    await tester.enterText(step1Fields.at(0), MockAuthRepository.demoOtp);
    await tester.ensureVisible(find.text('Verify Code & Reset Password'));
    await tester.tap(find.text('Verify Code & Reset Password'));
    await tester.pumpAndSettle();

    expect(find.text('Password updated!'), findsOneWidget);
    expect(find.text('Go to Sign In'), findsOneWidget);

    // Verify new password works and old password is rejected
    await tester.runAsync(() async {
      final session = await mockAuth.signInWithPhonePassword(
        phoneE164: '+919876543210',
        password: 'newpass123',
      );
      expect(session.isAuthenticated, isTrue);

      await expectLater(
        () => mockAuth.signInWithPhonePassword(
          phoneE164: '+919876543210',
          password: 'wrongoldpassword',
        ),
        throwsException,
      );
    });
  });

  testWidgets(
      'Delivery Partner (123456789 / delivery) logs in & dispatches/delivers orders',
      (tester) async {
    final mockAuth = MockAuthRepository();
    await tester.runAsync(() async {
      final session = await mockAuth.signInWithPhonePassword(
        phoneE164: '+91123456789',
        password: 'delivery',
      );
      expect(session.isStaff, isTrue);
      expect(session.needsRegistration, isFalse);
    });
    expect(AuthValidators.validatePhone('123456789'), isNull);

    await tester.pumpWidget(
      ProviderScope(
        overrides: _testOverrides(),
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const DeliveryScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Delivery Partner'), findsOneWidget);
    expect(find.text('Podi Idli • Breakfast'), findsOneWidget);
    expect(find.text('Order Dispatched'), findsOneWidget);
    expect(find.text('Delivered'), findsWidgets);

    await tester.tap(find.text('Order Dispatched'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Dispatched '), findsWidgets);

    await tester.tap(find.widgetWithText(ElevatedButton, 'Delivered'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm Delivery'), findsOneWidget);
    await tester.tap(find.text('Yes, Delivered'));
    await tester.pumpAndSettle();
  });

  testWidgets(
      'Admin updates Mess Support phone and user ProfileScreen shows updated phone',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: _testOverrides(),
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const MainShellScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MainShellScreen)),
    );

    // Update Mess Support phone via AdminController
    await tester.runAsync(() async {
      final ok = await container.read(adminControllerProvider.notifier).updateSettings(
            cutoffHours: 2,
            minTopUp: 50,
            maxTopUp: 10000,
            supportPhone: '+919876501234',
          );
      expect(ok, isTrue);
    });
    await tester.pumpAndSettle();

    // Switch to Profile tab
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Mess Support'),
      200,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ).last,
    );
    expect(find.text('Mess Support'), findsOneWidget);
    expect(find.text('+919876501234'), findsNWidgets(2));
  });

  testWidgets(
      'Customer raises long support ticket, notifies immediately, and Admin/Staff resolves it',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: _testOverrides(),
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const MainShellScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MainShellScreen)),
    );

    final longMessage = List.filled(25, 'Breakfast dosa was cold and delayed. ').join();

    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Raise Support Ticket'),
      200,
      scrollable: find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ).last,
    );
    await tester.drag(
      find.descendant(
        of: find.byType(ListView),
        matching: find.byType(Scrollable),
      ).last,
      const Offset(0, -250),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Raise Support Ticket'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Raise Support Ticket'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), longMessage);
    await tester.ensureVisible(find.text('Submit Ticket'));
    await tester.tap(find.text('Submit Ticket'));
    await tester.pumpAndSettle();

    final commerce = container.read(commerceControllerProvider);
    expect(commerce.tickets.length, 1);
    expect(commerce.tickets.first.message, longMessage.trim());
    expect(
      commerce.notifications.any((n) => n.type == AppNotificationType.supportTicket),
      isTrue,
    );

    // Admin/Staff resolves the ticket
    await tester.runAsync(() async {
      await container.read(adminControllerProvider.notifier).refresh();
      final ok = await container.read(adminControllerProvider.notifier).updateSupportTicket(
            ticketId: commerce.tickets.first.id,
            status: SupportTicketStatus.resolved,
            staffReply: 'Hot replacement sent and ₹60 refunded.',
          );
      expect(ok, isTrue);
    });
    expect(
      container.read(adminControllerProvider).tickets.first.status,
      SupportTicketStatus.resolved,
    );
  });

  testWidgets('User can add another delivery address from Menu address picker',
      (tester) async {
    SharedPreferences.setMockInitialValues({
      'pg_food_mock_session_v1': jsonEncode({
        'phone': '+919876543210',
        'profile': {
          'id': 'demo-user-001',
          'name': 'Ragav M',
          'phone': '+919876543210',
          'email': 'ragav@college.edu',
          'role': 'customer',
          'is_active': true,
        },
        'addresses': [
          {
            'id': 'addr-1',
            'user_id': 'demo-user-001',
            'label': 'PG',
            'pg_name': 'Hostel Block B',
            'room_no': '304',
            'street': 'Campus Road',
            'area': 'Pilani',
            'pincode': '333031',
            'is_default': true,
          },
        ],
      }),
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: _testOverrides(),
        child: Consumer(
          builder: (context, ref, _) {
            return MaterialApp.router(
              theme: AppTheme.lightTheme,
              routerConfig: ref.watch(appRouterProvider),
            );
          },
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pumpAndSettle();

    final container = ProviderScope.containerOf(
      tester.element(find.byType(MainShellScreen)),
    );
    expect(container.read(authControllerProvider).session.addresses.length, 1);

    // Open "Delivering to" address picker -> tap "Add another address"
    await tester.tap(find.textContaining('Hostel Block B, Room 304').first);
    await tester.pumpAndSettle();

    expect(find.text('Add another address'), findsOneWidget);
    await tester.tap(find.text('Add another address'));
    await tester.pumpAndSettle();

    // Select Home label and enter second address fields
    await tester.tap(find.widgetWithText(ChoiceChip, 'Home'));
    await tester.pumpAndSettle();

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), '12B');
    await tester.enterText(fields.at(1), 'Lakshmi Residency');
    await tester.enterText(fields.at(2), '4th Cross Road');
    await tester.enterText(fields.at(3), 'HSR Layout');
    await tester.enterText(fields.at(4), 'Near BDA Complex');
    await tester.enterText(fields.at(5), '560102');

    await tester.ensureVisible(find.text('Save address'));
    await tester.tap(find.text('Save address'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpAndSettle();

    final updatedSession = container.read(authControllerProvider).session;
    expect(updatedSession.addresses.length, 2);
    expect(updatedSession.defaultAddress?.pgName, 'Lakshmi Residency');
    expect(updatedSession.defaultAddress?.label, AddressLabel.home);
  });
}
