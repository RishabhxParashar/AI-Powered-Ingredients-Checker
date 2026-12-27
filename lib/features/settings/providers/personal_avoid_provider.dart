import 'package:flutter/foundation.dart';

import '../../../data/repositories/preferences_repository.dart';

/// Persists and broadcasts the user's Personal Allergen & Avoid List plus
/// user-defined custom avoid keywords.
class PersonalAvoidProvider extends ChangeNotifier {
  PersonalAvoidProvider(this._preferences)
      : _activeIds = _preferences.loadPersonalAvoidIds(),
        _customKeywords = _preferences.loadCustomAvoidKeywords();

  final PreferencesRepository _preferences;
  final Set<String> _activeIds;
  final List<String> _customKeywords;

  Set<String> get activeIds => Set<String>.unmodifiable(_activeIds);
  List<String> get customKeywords => List<String>.unmodifiable(_customKeywords);
  int get activeCount => _activeIds.length + _customKeywords.length;

  bool isEnabled(String id) => _activeIds.contains(id);

  Future<void> toggle(String id) async {
    if (_activeIds.contains(id)) {
      _activeIds.remove(id);
    } else {
      _activeIds.add(id);
    }
    notifyListeners();
    await _preferences.savePersonalAvoidIds(_activeIds);
  }

  Future<void> addCustomKeyword(String raw) async {
    final cleaned = raw.trim();
    if (cleaned.isEmpty) return;
    final exists =
        _customKeywords.any((k) => k.toLowerCase() == cleaned.toLowerCase());
    if (exists) return;
    _customKeywords.add(cleaned);
    notifyListeners();
    await _preferences.saveCustomAvoidKeywords(_customKeywords);
  }

  Future<void> removeCustomKeyword(String keyword) async {
    _customKeywords.removeWhere((k) => k.toLowerCase() == keyword.toLowerCase());
    notifyListeners();
    await _preferences.saveCustomAvoidKeywords(_customKeywords);
  }

  Future<void> clearAll() async {
    if (_activeIds.isEmpty && _customKeywords.isEmpty) return;
    _activeIds.clear();
    _customKeywords.clear();
    notifyListeners();
    await _preferences.savePersonalAvoidIds(_activeIds);
    await _preferences.saveCustomAvoidKeywords(_customKeywords);
  }
}
