import 'package:flutter/foundation.dart';

import '../../../core/constants/category_catalog.dart';
import '../../../data/models/product_category.dart';
import '../../../data/models/product_mode.dart';
import '../../../data/models/scan_request.dart';
import '../../../data/repositories/preferences_repository.dart';

/// Manages the active product mode (Food / Cosmetics) and remembers the
/// selected category per mode offline so switching tabs or modes feels seamless.
class HomeProvider extends ChangeNotifier {
  HomeProvider(this._preferences)
      : _selectedMode = _preferences.loadSelectedMode(),
        _selectedFoodCategory = CategoryCatalog.findByIdOrDefault(
          ProductMode.food,
          _preferences.loadLastCategoryId(ProductMode.food),
        ),
        _selectedCosmeticCategory = CategoryCatalog.findByIdOrDefault(
          ProductMode.cosmetic,
          _preferences.loadLastCategoryId(ProductMode.cosmetic),
        );

  final PreferencesRepository _preferences;

  ProductMode _selectedMode;
  ProductCategory _selectedFoodCategory;
  ProductCategory _selectedCosmeticCategory;

  ProductMode get selectedMode => _selectedMode;

  List<ProductCategory> get availableCategories =>
      CategoryCatalog.forMode(_selectedMode);

  ProductCategory get selectedCategory => _selectedMode == ProductMode.food
      ? _selectedFoodCategory
      : _selectedCosmeticCategory;

  ScanRequest buildScanRequest() => ScanRequest(
        mode: _selectedMode,
        category: selectedCategory,
      );

  Future<void> setMode(ProductMode mode) async {
    if (_selectedMode == mode) return;
    _selectedMode = mode;
    notifyListeners();
    await _preferences.saveSelectedMode(mode);
  }

  Future<void> selectCategory(ProductCategory category) async {
    if (category.mode != _selectedMode) {
      _selectedMode = category.mode;
    }

    if (category.mode == ProductMode.food) {
      if (_selectedFoodCategory == category) return;
      _selectedFoodCategory = category;
    } else {
      if (_selectedCosmeticCategory == category) return;
      _selectedCosmeticCategory = category;
    }

    notifyListeners();
    await _preferences.saveSelectedMode(_selectedMode);
    await _preferences.saveLastCategoryId(category.mode, category.id);
  }
}
