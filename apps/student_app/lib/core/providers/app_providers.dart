import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pg_food_shared/pg_food_shared.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

final mainShellTabIndexProvider = StateProvider<int>((ref) => 0);

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return SupabaseAuthRepository(Supabase.instance.client);
});

final menuRepositoryProvider = Provider<MenuRepository>((ref) {
  return SupabaseMenuRepository(Supabase.instance.client);
});

final walletRepositoryProvider = Provider<WalletRepository>((ref) {
  return SupabaseWalletRepository(Supabase.instance.client);
});

final subscriptionRepositoryProvider = Provider<SubscriptionRepository>((ref) {
  return SupabaseSubscriptionRepository(Supabase.instance.client);
});

final orderRepositoryProvider = Provider<OrderRepository>((ref) {
  return SupabaseOrderRepository(Supabase.instance.client);
});

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return SupabaseAdminRepository(Supabase.instance.client);
});
