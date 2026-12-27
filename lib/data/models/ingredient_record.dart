import 'package:flutter/foundation.dart';

import '../../core/widgets/semantic_badge.dart';
import 'product_mode.dart';

/// Rating tier stored in SQLite `ingredients.rating` and returned by the
/// hybrid scoring pipeline.
enum IngredientRating {
  good(dbValue: 'good', label: 'Good'),
  moderate(dbValue: 'moderate', label: 'Moderate'),
  bad(dbValue: 'bad', label: 'Avoid'),
  unknown(dbValue: 'unknown', label: 'Unlisted');

  const IngredientRating({
    required this.dbValue,
    required this.label,
  });

  final String dbValue;
  final String label;

  static IngredientRating fromDbValue(String? value) {
    return switch (value?.toLowerCase().trim()) {
      'good' || 'safe' => IngredientRating.good,
      'moderate' || 'caution' => IngredientRating.moderate,
      'bad' || 'avoid' => IngredientRating.bad,
      _ => IngredientRating.unknown,
    };
  }

  SafetyLevel? toSafetyLevel() {
    return switch (this) {
      IngredientRating.good => SafetyLevel.safe,
      IngredientRating.moderate => SafetyLevel.caution,
      IngredientRating.bad => SafetyLevel.avoid,
      IngredientRating.unknown => null,
    };
  }
}

/// How an ingredient was scored inside the hybrid pipeline.
enum MatchSource {
  exactDictionary(label: 'Exact match'),
  fuzzyDictionary(label: 'Close match'),
  mlClassifier(label: 'AI estimate'),
  fallbackUnknown(label: 'Needs review');

  const MatchSource({required this.label});
  final String label;
}

/// Row model matching the SQLite `ingredients` table.
@immutable
class IngredientRecord {
  const IngredientRecord({
    this.id,
    required this.name,
    required this.aliases,
    required this.type,
    required this.rating,
    required this.scoreImpact,
    required this.shortReason,
    required this.concerns,
  });

  final int? id;
  final String name;

  /// Comma-separated alternative names, INCI terms, or E/INS numbers.
  final String aliases;
  final ProductMode type;
  final IngredientRating rating;

  /// Signed base score weight (positive for good, negative for moderate/bad).
  final double scoreImpact;
  final String shortReason;

  /// Comma-separated tags (e.g., `preservative`, `added_sugar`, `fragrance`).
  final String concerns;

  List<String> get aliasList => aliases
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .toList(growable: false);

  List<String> get concernTags => concerns
      .split(',')
      .map((s) => s.trim().toLowerCase())
      .where((s) => s.isNotEmpty)
      .toList(growable: false);

  Map<String, Object?> toMap() => {
        if (id != null) 'id': id,
        'name': name,
        'aliases': aliases,
        'type': type.storageKey,
        'rating': rating.dbValue,
        'score_impact': scoreImpact,
        'short_reason': shortReason,
        'concerns': concerns,
      };

  factory IngredientRecord.fromMap(Map<String, Object?> map) {
    return IngredientRecord(
      id: map['id'] as int?,
      name: (map['name'] as String?) ?? '',
      aliases: (map['aliases'] as String?) ?? '',
      type: ProductMode.fromStorageKey(map['type'] as String?),
      rating: IngredientRating.fromDbValue(map['rating'] as String?),
      scoreImpact: (map['score_impact'] as num?)?.toDouble() ?? 0.0,
      shortReason: (map['short_reason'] as String?) ?? '',
      concerns: (map['concerns'] as String?) ?? '',
    );
  }
}
