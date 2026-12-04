enum MealType {
  breakfast('Breakfast'),
  lunch('Lunch'),
  dinner('Dinner');

  const MealType(this.displayName);
  final String displayName;

  static MealType fromString(String? value) {
    return MealType.values.firstWhere(
      (type) => type.name.toLowerCase() == value?.toLowerCase(),
      orElse: () => MealType.breakfast,
    );
  }
}

class MenuItem {
  const MenuItem({
    required this.id,
    required this.name,
    required this.mealType,
    required this.isVeg,
    required this.servingQty,
    required this.calories,
    required this.proteinG,
    required this.price,
    this.carbsG = 0,
    this.fatG = 0,
    this.imageUrl,
    this.isAvailable = true,
    this.sortOrder = 0,
  });

  final String id;
  final String name;
  final MealType mealType;
  final bool isVeg;
  final String servingQty;
  final int calories;
  final int proteinG;
  final int carbsG;
  final int fatG;
  final int price;
  final String? imageUrl;
  final bool isAvailable;
  final int sortOrder;

  MenuItem copyWith({
    String? id,
    String? name,
    MealType? mealType,
    bool? isVeg,
    String? servingQty,
    int? calories,
    int? proteinG,
    int? carbsG,
    int? fatG,
    int? price,
    String? imageUrl,
    bool? isAvailable,
    int? sortOrder,
  }) {
    return MenuItem(
      id: id ?? this.id,
      name: name ?? this.name,
      mealType: mealType ?? this.mealType,
      isVeg: isVeg ?? this.isVeg,
      servingQty: servingQty ?? this.servingQty,
      calories: calories ?? this.calories,
      proteinG: proteinG ?? this.proteinG,
      carbsG: carbsG ?? this.carbsG,
      fatG: fatG ?? this.fatG,
      price: price ?? this.price,
      imageUrl: imageUrl ?? this.imageUrl,
      isAvailable: isAvailable ?? this.isAvailable,
      sortOrder: sortOrder ?? this.sortOrder,
    );
  }

  factory MenuItem.fromJson(Map<String, dynamic> json) {
    return MenuItem(
      id: json['id'] as String,
      name: (json['name'] as String?) ?? '',
      mealType: MealType.fromString(json['meal_type'] as String?),
      isVeg: (json['is_veg'] as bool?) ?? true,
      servingQty: (json['serving_qty'] as String?) ?? '',
      calories: (json['calories'] as num?)?.toInt() ?? 0,
      proteinG: (json['protein_g'] as num?)?.toInt() ?? 0,
      carbsG: (json['carbs_g'] as num?)?.toInt() ?? 0,
      fatG: (json['fat_g'] as num?)?.toInt() ?? 0,
      price: (json['price'] as num?)?.toInt() ?? 0,
      imageUrl: json['image_url'] as String?,
      isAvailable: (json['is_available'] as bool?) ?? true,
      sortOrder: (json['sort_order'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'meal_type': mealType.name,
      'is_veg': isVeg,
      'serving_qty': servingQty,
      'calories': calories,
      'protein_g': proteinG,
      'carbs_g': carbsG,
      'fat_g': fatG,
      'price': price,
      'image_url': imageUrl,
      'is_available': isAvailable,
      'sort_order': sortOrder,
    };
  }
}

