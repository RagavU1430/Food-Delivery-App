import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pg_food_shared/pg_food_shared.dart';

import '../../../core/providers/app_providers.dart';

final selectedMealTabProvider =
    StateProvider<MealType>((ref) => MealType.breakfast);

final menuItemsProvider = FutureProvider<List<MenuItem>>((ref) async {
  final repository = ref.watch(menuRepositoryProvider);
  return repository.fetchMenuItems();
});

final filteredMenuItemsProvider =
    Provider<AsyncValue<List<MenuItem>>>((ref) {
  final selectedTab = ref.watch(selectedMealTabProvider);
  final allItems = ref.watch(menuItemsProvider);

  return allItems.whenData(
    (items) => items.where((item) => item.mealType == selectedTab).toList(),
  );
});
