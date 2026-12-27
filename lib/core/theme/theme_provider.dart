import 'package:material_ui/material_ui.dart';

import '../../data/repositories/preferences_repository.dart';

/// Manages Light / Dark / System mode globally and persists choice offline.
/// Defaults to Light mode when no preference has been saved yet.
class ThemeProvider extends ChangeNotifier {
  ThemeProvider(this._preferences) : _themeMode = _preferences.loadThemeMode();

  final PreferencesRepository _preferences;
  ThemeMode _themeMode;

  ThemeMode get themeMode => _themeMode;

  bool isDarkEffective(BuildContext context) {
    return switch (_themeMode) {
      ThemeMode.dark => true,
      ThemeMode.light => false,
      ThemeMode.system =>
        MediaQuery.platformBrightnessOf(context) == Brightness.dark,
    };
  }

  bool get isDarkMode => _themeMode == ThemeMode.dark;

  Future<void> toggleTheme({bool? currentlyDark}) async {
    final effectiveDark = currentlyDark ?? isDarkMode;
    await setThemeMode(effectiveDark ? ThemeMode.light : ThemeMode.dark);
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    notifyListeners();
    await _preferences.saveThemeMode(mode);
  }
}
