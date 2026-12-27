import 'dart:convert';

import 'package:flutter/services.dart';

import '../models/ingredient_record.dart';

/// Offline curated ingredient dictionary loaded from the bundled JSON asset
/// (`assets/data/ingredients_seed.json`).
///
/// Keeping the dictionary as a versioned JSON asset instead of a 1,000+ line
/// Dart literal lets the dataset scale cleanly without bloating compilation or
/// code reviews.
class IngredientSeedData {
  const IngredientSeedData._();

  static const String assetPath = 'assets/data/ingredients_seed.json';

  static List<IngredientRecord>? _cache;
  static String _version = '2.0.0';

  /// Loaded curated dictionary version from the JSON asset.
  static String get version => _version;

  /// Cached curated records. Empty until [load] or [loadFromJsonString] runs.
  static List<IngredientRecord> get all => _cache ?? const [];

  /// Loads and caches the bundled JSON asset (idempotent).
  static Future<List<IngredientRecord>> load() async {
    final existing = _cache;
    if (existing != null) return existing;

    final raw = await rootBundle.loadString(assetPath);
    return loadFromJsonString(raw);
  }

  /// Parses and caches curated records directly from a JSON string.
  /// Useful in headless unit tests where `rootBundle` may not be active.
  static List<IngredientRecord> loadFromJsonString(String rawJson) {
    final decoded = jsonDecode(rawJson) as Map<String, Object?>;
    final ver = decoded['version'] as String?;
    if (ver != null && ver.isNotEmpty) {
      _version = ver;
    }

    final rawList = decoded['records'] as List<dynamic>? ?? const [];
    final records = rawList
        .whereType<Map<String, Object?>>()
        .map(IngredientRecord.fromMap)
        .toList(growable: false);
    _cache = records;
    return records;
  }

  /// Clears the in-memory cache (primarily for tests).
  static void clearCache() {
    _cache = null;
  }
}
