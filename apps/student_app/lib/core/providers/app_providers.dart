import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pg_food_shared/pg_food_shared.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _supabaseTokenKey = 'pg_food_supabase_session_token_v1';

final mainShellTabIndexProvider = StateProvider<int>((ref) => 0);

final supabaseSessionStoreProvider = Provider<SupabaseSessionStore>((ref) {
  return SupabaseSessionStore(
    onLoadToken: () async {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_supabaseTokenKey);
    },
    onSaveToken: (token) async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_supabaseTokenKey, token);
    },
    onClearToken: () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_supabaseTokenKey);
    },
  );
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return SupabaseAuthRepository(
    Supabase.instance.client,
    ref.watch(supabaseSessionStoreProvider),
  );
});

final menuRepositoryProvider = Provider<MenuRepository>((ref) {
  return SupabaseMenuRepository(Supabase.instance.client);
});

final walletRepositoryProvider = Provider<WalletRepository>((ref) {
  return SupabaseWalletRepository(
    Supabase.instance.client,
    ref.watch(supabaseSessionStoreProvider),
  );
});

final subscriptionRepositoryProvider = Provider<SubscriptionRepository>((ref) {
  return SupabaseSubscriptionRepository(
    Supabase.instance.client,
    ref.watch(supabaseSessionStoreProvider),
  );
});

final orderRepositoryProvider = Provider<OrderRepository>((ref) {
  return SupabaseOrderRepository(
    Supabase.instance.client,
    ref.watch(supabaseSessionStoreProvider),
  );
});

final adminRepositoryProvider = Provider<AdminRepository>((ref) {
  return SupabaseAdminRepository(
    Supabase.instance.client,
    ref.watch(supabaseSessionStoreProvider),
  );
});
