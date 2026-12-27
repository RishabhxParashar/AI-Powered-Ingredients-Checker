import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/constants/app_constants.dart';
import '../models/product_mode.dart';

/// Offline key-value repository wrapping [SharedPreferences].
/// Stores UI preferences (Light/Dark/System theme, active mode, last category,
/// and Personal Allergen & Avoid list).
class PreferencesRepository {
  PreferencesRepository(this._prefs);

  final SharedPreferences _prefs;

  ThemeMode loadThemeMode() {
    final raw = _prefs.getString(AppConstants.prefThemeMode);
    return switch (raw) {
      'dark' => ThemeMode.dark,
      'system' => ThemeMode.system,
      _ => ThemeMode.light, // Default to Light mode.
    };
  }

  Future<void> saveThemeMode(ThemeMode mode) async {
    final value = switch (mode) {
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
      ThemeMode.light => 'light',
    };
    await _prefs.setString(AppConstants.prefThemeMode, value);
  }

  ProductMode loadSelectedMode() {
    return ProductMode.fromStorageKey(
      _prefs.getString(AppConstants.prefSelectedMode),
    );
  }

  Future<void> saveSelectedMode(ProductMode mode) async {
    await _prefs.setString(AppConstants.prefSelectedMode, mode.storageKey);
  }

  String? loadLastCategoryId(ProductMode mode) {
    final key = mode == ProductMode.food
        ? AppConstants.prefLastFoodCategory
        : AppConstants.prefLastCosmeticCategory;
    return _prefs.getString(key);
  }

  Future<void> saveLastCategoryId(ProductMode mode, String categoryId) async {
    final key = mode == ProductMode.food
        ? AppConstants.prefLastFoodCategory
        : AppConstants.prefLastCosmeticCategory;
    await _prefs.setString(key, categoryId);
  }

  Set<String> loadPersonalAvoidIds() {
    return (_prefs.getStringList(AppConstants.prefPersonalAvoidIds) ?? const [])
        .toSet();
  }

  Future<void> savePersonalAvoidIds(Set<String> ids) async {
    await _prefs.setStringList(
      AppConstants.prefPersonalAvoidIds,
      ids.toList()..sort(),
    );
  }

  List<String> loadCustomAvoidKeywords() {
    return List<String>.from(
      _prefs.getStringList(AppConstants.prefCustomAvoidKeywords) ?? const [],
    );
  }

  Future<void> saveCustomAvoidKeywords(List<String> keywords) async {
    await _prefs.setStringList(
      AppConstants.prefCustomAvoidKeywords,
      keywords,
    );
  }

  bool loadOnboardingCompleted() {
    return _prefs.getBool(AppConstants.prefOnboardingCompleted) ?? false;
  }

  Future<void> saveOnboardingCompleted(bool completed) async {
    await _prefs.setBool(AppConstants.prefOnboardingCompleted, completed);
  }
}
