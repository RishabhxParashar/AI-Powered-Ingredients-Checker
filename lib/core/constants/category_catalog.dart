import 'package:material_ui/material_ui.dart';

import '../../data/models/product_category.dart';
import '../../data/models/product_mode.dart';

/// Master catalog of Food and Cosmetic categories.
/// Keep IDs stable so Part 3 (local classifier/rule engine) and Part 4 (SQLite)
/// can map directly to category-specific scoring rules.
class CategoryCatalog {
  const CategoryCatalog._();

  static const List<ProductCategory> foodCategories = [
    ProductCategory(
      id: 'food_snacks_chips',
      label: 'Snacks & Chips',
      shortHint: 'Sodium, fats & oils',
      mode: ProductMode.food,
      icon: Icons.fastfood_rounded,
    ),
    ProductCategory(
      id: 'food_beverages',
      label: 'Beverages',
      shortHint: 'Sugars & sweeteners',
      mode: ProductMode.food,
      icon: Icons.local_drink_rounded,
    ),
    ProductCategory(
      id: 'food_dairy_alternatives',
      label: 'Dairy & Alt.',
      shortHint: 'Gums & added sugar',
      mode: ProductMode.food,
      icon: Icons.local_cafe_rounded,
    ),
    ProductCategory(
      id: 'food_baby_food',
      label: 'Baby Food',
      shortHint: 'Infant safety rules',
      mode: ProductMode.food,
      icon: Icons.child_care_rounded,
    ),
    ProductCategory(
      id: 'food_biscuits_bakery',
      label: 'Biscuits & Bakery',
      shortHint: 'Flour & palm oil',
      mode: ProductMode.food,
      icon: Icons.cookie_rounded,
    ),
    ProductCategory(
      id: 'food_sauces_condiments',
      label: 'Sauces & Dips',
      shortHint: 'Preservatives & MSG',
      mode: ProductMode.food,
      icon: Icons.soup_kitchen_rounded,
    ),
    ProductCategory(
      id: 'food_packaged_meals',
      label: 'Packaged Meals',
      shortHint: 'Additives & sodium',
      mode: ProductMode.food,
      icon: Icons.takeout_dining_rounded,
    ),
    ProductCategory(
      id: 'food_health_supplements',
      label: 'Supplements',
      shortHint: 'Fillers, dyes & dose',
      mode: ProductMode.food,
      icon: Icons.medication_rounded,
    ),
  ];

  static const List<ProductCategory> cosmeticCategories = [
    ProductCategory(
      id: 'cosmetic_skincare_serums',
      label: 'Skincare',
      shortHint: 'Actives & fragrance',
      mode: ProductMode.cosmetic,
      icon: Icons.spa_rounded,
    ),
    ProductCategory(
      id: 'cosmetic_haircare_shampoo',
      label: 'Haircare',
      shortHint: 'Sulfates & silicones',
      mode: ProductMode.cosmetic,
      icon: Icons.soap_rounded,
    ),
    ProductCategory(
      id: 'cosmetic_sunscreen',
      label: 'Sunscreen',
      shortHint: 'UV filters & safety',
      mode: ProductMode.cosmetic,
      icon: Icons.wb_sunny_rounded,
    ),
    ProductCategory(
      id: 'cosmetic_makeup',
      label: 'Makeup',
      shortHint: 'Pigments & talc',
      mode: ProductMode.cosmetic,
      icon: Icons.auto_awesome_rounded,
    ),
    ProductCategory(
      id: 'cosmetic_body_care',
      label: 'Body Care',
      shortHint: 'Phthalates & washes',
      mode: ProductMode.cosmetic,
      icon: Icons.clean_hands_rounded,
    ),
    ProductCategory(
      id: 'cosmetic_baby_care',
      label: 'Baby Care',
      shortHint: 'Gentle baby rules',
      mode: ProductMode.cosmetic,
      icon: Icons.baby_changing_station_rounded,
    ),
  ];

  static List<ProductCategory> forMode(ProductMode mode) {
    return switch (mode) {
      ProductMode.food => foodCategories,
      ProductMode.cosmetic => cosmeticCategories,
    };
  }

  static ProductCategory findByIdOrDefault(ProductMode mode, String? id) {
    final list = forMode(mode);
    if (id == null) return list.first;
    return list.firstWhere(
      (cat) => cat.id == id,
      orElse: () => list.first,
    );
  }
}
