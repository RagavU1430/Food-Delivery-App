import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pg_food_shared/pg_food_shared.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../constants/app_constants.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  if (AppEnv.useMockBackend) {
    return MockAuthRepository();
  }
  return SupabaseAuthRepository(Supabase.instance.client);
});

final menuRepositoryProvider = Provider<MenuRepository>((ref) {
  if (AppEnv.useMockBackend) {
    return MockMenuRepository();
  }
  return SupabaseMenuRepository(Supabase.instance.client);
});

