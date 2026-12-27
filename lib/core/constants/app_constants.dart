/// App-wide constants, spacing tokens, and corner radii for PureCheck.
class AppConstants {
  const AppConstants._();

  static const String appName = 'PureCheck';
  static const String appTagline = '100% Offline Ingredient Scanner';
  static const String appVersion = '1.0.0';

  // Local storage keys (SharedPreferences).
  static const String prefThemeMode = 'purecheck_theme_mode';
  static const String prefSelectedMode = 'purecheck_selected_mode';
  static const String prefLastFoodCategory = 'purecheck_last_food_category';
  static const String prefLastCosmeticCategory = 'purecheck_last_cosmetic_category';
  static const String prefPersonalAvoidIds = 'purecheck_personal_avoid_ids';
  static const String prefCustomAvoidKeywords = 'purecheck_custom_avoid_keywords';
  static const String prefOnboardingCompleted = 'purecheck_onboarding_completed';
  static const String databaseLabel = 'Database v1.0';

  // Spacing scale.
  static const double spaceXs = 4;
  static const double spaceSm = 8;
  static const double spaceMd = 12;
  static const double spaceLg = 16;
  static const double spaceXl = 24;
  static const double spaceXxl = 32;

  // Border radii for soft rounded UI surfaces.
  static const double radiusSm = 12;
  static const double radiusMd = 16;
  static const double radiusLg = 20;
  static const double radiusXl = 24;
  static const double radiusPill = 999;

  // Animation durations.
  static const Duration animFast = Duration(milliseconds: 180);
  static const Duration animMedium = Duration(milliseconds: 280);
}
