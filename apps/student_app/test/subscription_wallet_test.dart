import 'package:flutter_test/flutter_test.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

void main() {
  MenuItem makeMeal({
    required String id,
    required String name,
    required MealType mealType,
    required int price,
  }) {
    return MenuItem(
      id: id,
      name: name,
      mealType: mealType,
      isVeg: true,
      servingQty: '1 regular meal',
      calories: 350,
      proteinG: 12,
      price: price,
      isAvailable: true,
    );
  }

  group('Subscription & Prepaid Wallet Engine (All 12 Scenarios)', () {
    test('1-7: ₹0 start, ₹1000 recharge, Breakfast sub, single debit, cancel tomorrow without deduction, Day 4 resumes',
        () async {
      final engine = LocalCommerceEngine();
      final walletRepo = LocalWalletRepository(engine);
      final subRepo = LocalSubscriptionRepository(engine);
      final orderRepo = LocalOrderRepository(engine);
      const userId = 'student-1';

      final breakfast = makeMeal(
        id: 'b-1',
        name: 'Podi Idli',
        mealType: MealType.breakfast,
        price: 50,
      );

      // 1. New user starts with ₹0 wallet
      var summary = await walletRepo.fetchWalletSummary(userId: userId);
      expect(summary.balance, 0);

      // 2. User adds ₹1,000 successfully (verified on backend)
      final payment = await walletRepo.createRechargeOrder(
        userId: userId,
        amount: 1000,
        method: PaymentMethod.upi,
      );
      summary = await walletRepo.verifyRechargePayment(
        userId: userId,
        paymentId: payment.id,
        gatewaySuccess: true,
      );
      expect(summary.balance, 1000);

      // 3-5. Activate Breakfast subscription -> Day 1 order confirmed, ₹0 deducted until delivered
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final sub = await subRepo.activateSubscription(
        userId: userId,
        item: breakfast,
        startDate: today,
      );
      expect(sub.status, SubscriptionStatus.active);

      summary = await walletRepo.fetchWalletSummary(userId: userId);
      expect(summary.balance, 1000);

      // Mark Day 1 delivered -> ₹50 deducted once -> ₹950
      var orders = await orderRepo.fetchOrders(userId: userId);
      final day1Order = orders.firstWhere(
        (o) =>
            o.orderDate.year == today.year &&
            o.orderDate.month == today.month &&
            o.orderDate.day == today.day,
      );
      await orderRepo.markOrderDelivered(orderId: day1Order.id);
      summary = await walletRepo.fetchWalletSummary(userId: userId);
      expect(summary.balance, 950);

      // Simulate Day 2 automatic generation + delivery -> ₹900
      final day2 = today.add(const Duration(days: 1));
      await orderRepo.runDailyOrderGeneration(userId: userId, targetDate: day2);
      orders = await orderRepo.fetchOrders(userId: userId);
      final day2Order = orders.firstWhere(
        (o) =>
            o.orderDate.year == day2.year &&
            o.orderDate.month == day2.month &&
            o.orderDate.day == day2.day,
      );
      await orderRepo.markOrderDelivered(orderId: day2Order.id);
      summary = await walletRepo.fetchWalletSummary(userId: userId);
      expect(summary.balance, 900);

      // 6-7. Cancel Day 3 (day+2) breakfast before cutoff -> ₹0 deduction & sub remains active
      final day3 = today.add(const Duration(days: 2));
      await orderRepo.runDailyOrderGeneration(userId: userId, targetDate: day3);
      orders = await orderRepo.fetchOrders(userId: userId);
      final day3Order = orders.firstWhere(
        (o) =>
            o.orderDate.year == day3.year &&
            o.orderDate.month == day3.month &&
            o.orderDate.day == day3.day,
      );
      await orderRepo.cancelOrder(
        userId: userId,
        orderId: day3Order.id,
        reason: 'Going out',
        nowOverride: day3.subtract(const Duration(hours: 6)),
      );
      summary = await walletRepo.fetchWalletSummary(userId: userId);
      expect(summary.balance, 900); // Net ₹0 deduction for Day 3!

      // Subscription is still active on Day 4; delivered -> ₹850
      final day4 = today.add(const Duration(days: 3));
      await orderRepo.runDailyOrderGeneration(userId: userId, targetDate: day4);
      orders = await orderRepo.fetchOrders(userId: userId);
      final day4Order = orders.firstWhere(
        (o) =>
            o.orderDate.year == day4.year &&
            o.orderDate.month == day4.month &&
            o.orderDate.day == day4.day,
      );
      await orderRepo.markOrderDelivered(orderId: day4Order.id);
      summary = await walletRepo.fetchWalletSummary(userId: userId);
      expect(summary.balance, 850);
    });

    test('8: Independent Breakfast, Lunch, Dinner subscriptions & custom ₹350 recharge example',
        () async {
      final engine = LocalCommerceEngine();
      final walletRepo = LocalWalletRepository(engine);
      final subRepo = LocalSubscriptionRepository(engine);
      final orderRepo = LocalOrderRepository(engine);
      const userId = 'student-multi';

      final pay = await walletRepo.createRechargeOrder(
        userId: userId,
        amount: 350,
        method: PaymentMethod.upi,
      );
      await walletRepo.verifyRechargePayment(
        userId: userId,
        paymentId: pay.id,
        gatewaySuccess: true,
      );

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      final bSub = await subRepo.activateSubscription(
        userId: userId,
        item: makeMeal(
          id: 'b',
          name: 'Idli',
          mealType: MealType.breakfast,
          price: 40,
        ),
        startDate: today,
      );
      final lSub = await subRepo.activateSubscription(
        userId: userId,
        item: makeMeal(
          id: 'l',
          name: 'Thali',
          mealType: MealType.lunch,
          price: 70,
        ),
        startDate: today,
      );
      await subRepo.activateSubscription(
        userId: userId,
        item: makeMeal(
          id: 'd',
          name: 'Phulka',
          mealType: MealType.dinner,
          price: 60,
        ),
        startDate: today,
      );

      // Confirmed only: balance still ₹350 until meals are marked delivered
      var summary = await walletRepo.fetchWalletSummary(userId: userId);
      expect(summary.balance, 350);

      // Mark all 3 today's meals delivered -> 40 + 70 + 60 = 170 -> Remaining: 180
      final todayOrders = (await orderRepo.fetchOrders(userId: userId)).where(
        (o) =>
            o.orderDate.year == today.year &&
            o.orderDate.month == today.month &&
            o.orderDate.day == today.day,
      );
      for (final o in todayOrders) {
        await orderRepo.markOrderDelivered(orderId: o.id);
      }
      summary = await walletRepo.fetchWalletSummary(userId: userId);
      expect(summary.balance, 180);

      // Pause lunch independently; breakfast & dinner remain active
      final pausedLunch = await subRepo.pauseSubscription(
        userId: userId,
        subscriptionId: lSub.id,
      );
      expect(pausedLunch.status, SubscriptionStatus.paused);
      final subs = await subRepo.fetchSubscriptions(userId: userId);
      expect(
        subs.firstWhere((s) => s.id == bSub.id).status,
        SubscriptionStatus.active,
      );
    });

    test('9: Insufficient wallet balance prevents order confirmation and resumes after recharge',
        () async {
      final engine = LocalCommerceEngine();
      final walletRepo = LocalWalletRepository(engine);
      final subRepo = LocalSubscriptionRepository(engine);
      final orderRepo = LocalOrderRepository(engine);
      const userId = 'student-low';

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);

      await subRepo.activateSubscription(
        userId: userId,
        item: makeMeal(
          id: 'l1',
          name: 'Veg Thali',
          mealType: MealType.lunch,
          price: 95,
        ),
        startDate: today,
      );

      // Balance is ₹0 -> order must fail, ₹0 deducted, notification logged
      final summary1 = await walletRepo.fetchWalletSummary(userId: userId);
      expect(summary1.balance, 0);
      var orders = await orderRepo.fetchOrders(userId: userId);
      final todayOrder = orders.firstWhere(
        (o) =>
            o.orderDate.year == today.year &&
            o.orderDate.month == today.month &&
            o.orderDate.day == today.day,
      );
      expect(todayOrder.status, MealOrderStatus.failed);

      final notifications =
          await walletRepo.fetchNotifications(userId: userId);
      expect(
        notifications.any(
          (n) => n.type == AppNotificationType.insufficientBalance,
        ),
        isTrue,
      );

      // User recharges ₹200 -> future day order confirms normally
      final pay = await walletRepo.createRechargeOrder(
        userId: userId,
        amount: 200,
        method: PaymentMethod.card,
      );
      await walletRepo.verifyRechargePayment(
        userId: userId,
        paymentId: pay.id,
        gatewaySuccess: true,
      );

      final tomorrow = today.add(const Duration(days: 1));
      await orderRepo.runDailyOrderGeneration(
        userId: userId,
        targetDate: tomorrow,
      );
      orders = await orderRepo.fetchOrders(userId: userId);
      final tomorrowOrder = orders.firstWhere(
        (o) =>
            o.orderDate.year == tomorrow.year &&
            o.orderDate.month == tomorrow.month &&
            o.orderDate.day == tomorrow.day,
      );
      expect(tomorrowOrder.status, MealOrderStatus.confirmed);
      await orderRepo.markOrderDelivered(orderId: tomorrowOrder.id);
      final summary2 = await walletRepo.fetchWalletSummary(userId: userId);
      expect(summary2.balance, 105);
    });

    test('10-11: Duplicate daily orders/debits prevented & failed payment credits ₹0',
        () async {
      final engine = LocalCommerceEngine();
      final walletRepo = LocalWalletRepository(engine);
      final subRepo = LocalSubscriptionRepository(engine);
      final orderRepo = LocalOrderRepository(engine);
      const userId = 'student-dup';

      // 11. Failed payment does NOT credit wallet
      final failedPay = await walletRepo.createRechargeOrder(
        userId: userId,
        amount: 500,
        method: PaymentMethod.upi,
      );
      var summary = await walletRepo.verifyRechargePayment(
        userId: userId,
        paymentId: failedPay.id,
        gatewaySuccess: false,
      );
      expect(summary.balance, 0);

      // Successful recharge; calling verify twice does not double-credit
      final okPay = await walletRepo.createRechargeOrder(
        userId: userId,
        amount: 500,
        method: PaymentMethod.upi,
      );
      await walletRepo.verifyRechargePayment(
        userId: userId,
        paymentId: okPay.id,
        gatewaySuccess: true,
        razorpayPaymentId: 'rzp_unique_123',
      );
      summary = await walletRepo.verifyRechargePayment(
        userId: userId,
        paymentId: okPay.id,
        gatewaySuccess: true,
        razorpayPaymentId: 'rzp_unique_123',
      );
      expect(summary.balance, 500);

      // 10. Running daily order generation multiple times for same date never duplicates order or debit
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      await subRepo.activateSubscription(
        userId: userId,
        item: makeMeal(
          id: 'b1',
          name: 'Podi Idli',
          mealType: MealType.breakfast,
          price: 50,
        ),
        startDate: today,
      );
      await orderRepo.runDailyOrderGeneration(userId: userId, targetDate: today);
      await orderRepo.runDailyOrderGeneration(userId: userId, targetDate: today);

      final ordersToday = (await orderRepo.fetchOrders(userId: userId))
          .where((o) =>
              o.orderDate.year == today.year &&
              o.orderDate.month == today.month &&
              o.orderDate.day == today.day)
          .toList();
      expect(ordersToday.length, 1);
      summary = await walletRepo.fetchWalletSummary(userId: userId);
      expect(summary.balance, 500);

      // Marking delivered twice deducts ₹50 only once
      await orderRepo.markOrderDelivered(orderId: ordersToday.first.id);
      await orderRepo.markOrderDelivered(orderId: ordersToday.first.id);
      summary = await walletRepo.fetchWalletSummary(userId: userId);
      expect(summary.balance, 450);
    });

    test('12: Users cannot access or modify another user\'s wallet, subscriptions, or orders',
        () async {
      final engine = LocalCommerceEngine();
      final walletRepo = LocalWalletRepository(engine);
      final subRepo = LocalSubscriptionRepository(engine);
      final orderRepo = LocalOrderRepository(engine);

      const userA = 'student-a';
      const userB = 'student-b';

      final payA = await walletRepo.createRechargeOrder(
        userId: userA,
        amount: 500,
        method: PaymentMethod.upi,
      );
      await walletRepo.verifyRechargePayment(
        userId: userA,
        paymentId: payA.id,
        gatewaySuccess: true,
      );

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final subA = await subRepo.activateSubscription(
        userId: userA,
        item: makeMeal(
          id: 'b1',
          name: 'Podi Idli',
          mealType: MealType.breakfast,
          price: 50,
        ),
        startDate: today,
      );
      final ordersA = await orderRepo.fetchOrders(userId: userA);

      // User B sees ₹0 and 0 orders
      expect((await walletRepo.fetchWalletSummary(userId: userB)).balance, 0);
      expect(await orderRepo.fetchOrders(userId: userB), isEmpty);

      // User B cannot verify User A's payment, pause User A's subscription, or cancel User A's order
      await expectLater(
        () => walletRepo.verifyRechargePayment(
          userId: userB,
          paymentId: payA.id,
          gatewaySuccess: true,
        ),
        throwsStateError,
      );
      await expectLater(
        () => subRepo.pauseSubscription(
          userId: userB,
          subscriptionId: subA.id,
        ),
        throwsStateError,
      );
      await expectLater(
        () => orderRepo.cancelOrder(
          userId: userB,
          orderId: ordersA.first.id,
          reason: 'Malicious cancel',
          nowOverride: today.subtract(const Duration(days: 1)),
        ),
        throwsStateError,
      );
    });

    test('Cutoff time prevents late cancellation', () async {
      final engine = LocalCommerceEngine();
      final walletRepo = LocalWalletRepository(engine);
      final subRepo = LocalSubscriptionRepository(engine);
      final orderRepo = LocalOrderRepository(engine);
      const userId = 'student-cutoff';

      final pay = await walletRepo.createRechargeOrder(
        userId: userId,
        amount: 500,
        method: PaymentMethod.upi,
      );
      await walletRepo.verifyRechargePayment(
        userId: userId,
        paymentId: pay.id,
        gatewaySuccess: true,
      );

      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      await subRepo.activateSubscription(
        userId: userId,
        item: makeMeal(
          id: 'b1',
          name: 'Podi Idli',
          mealType: MealType.breakfast,
          price: 50,
        ),
        startDate: today,
      );

      final orders = await orderRepo.fetchOrders(userId: userId);
      final todayOrder = orders.firstWhere(
        (o) =>
            o.orderDate.year == today.year &&
            o.orderDate.month == today.month &&
            o.orderDate.day == today.day,
      );
      // 1 hour before 08:00 AM breakfast slot (cutoff is 2h) -> must fail
      final oneHourBefore = DateTime(today.year, today.month, today.day, 7, 0);
      await expectLater(
        () => orderRepo.cancelOrder(
          userId: userId,
          orderId: todayOrder.id,
          reason: 'Too late',
          nowOverride: oneHourBefore,
        ),
        throwsStateError,
      );
    });
  });
}
