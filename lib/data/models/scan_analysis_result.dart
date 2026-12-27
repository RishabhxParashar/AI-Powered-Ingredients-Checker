import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/widgets/semantic_badge.dart';
import 'ingredient_record.dart';
import 'product_mode.dart';

/// Prediction returned by a quantized local ML text classifier (TFLite / ONNX)
/// for ingredients not matched in SQLite.
@immutable
class ClassifierPrediction {
  const ClassifierPrediction({
    required this.rating,
    required this.scoreImpact,
    required this.confidence,
    required this.shortReason,
    this.concerns = const [],
    this.isModelAvailable = false,
  });

  final IngredientRating rating;
  final double scoreImpact;

  /// Confidence between 0.0 and 1.0.
  final double confidence;
  final String shortReason;
  final List<String> concerns;

  /// `false` when returned by the safe stub (no bundled `.tflite`/`.onnx` yet).
  final bool isModelAvailable;

  static const ClassifierPrediction neutralFallback = ClassifierPrediction(
    rating: IngredientRating.unknown,
    scoreImpact: 0.0,
    confidence: 0.0,
    shortReason:
        'Not in local dictionary yet; scored neutrally until ML model is bundled.',
    isModelAvailable: false,
  );
}

/// Scored result for a single ingredient from the OCR-cleaned list.
@immutable
class ScoredIngredient {
  const ScoredIngredient({
    required this.originalText,
    required this.displayName,
    required this.rating,
    required this.baseImpact,
    required this.adjustedImpact,
    required this.categoryMultiplier,
    required this.shortReason,
    required this.concerns,
    required this.matchSource,
    required this.confidence,
    this.matchedName,
    this.categoryNote,
  });

  final String originalText;
  final String displayName;
  final IngredientRating rating;
  final double baseImpact;
  final double adjustedImpact;
  final double categoryMultiplier;
  final String shortReason;
  final List<String> concerns;
  final MatchSource matchSource;
  final double confidence;
  final String? matchedName;
  final String? categoryNote;

  Map<String, Object?> toJson() => {
        'originalText': originalText,
        'displayName': displayName,
        'rating': rating.dbValue,
        'baseImpact': baseImpact,
        'adjustedImpact': adjustedImpact,
        'categoryMultiplier': categoryMultiplier,
        'shortReason': shortReason,
        'concerns': concerns,
        'matchSource': matchSource.name,
        'confidence': confidence,
        'matchedName': matchedName,
        'categoryNote': categoryNote,
      };

  factory ScoredIngredient.fromJson(Map<String, Object?> json) {
    return ScoredIngredient(
      originalText: (json['originalText'] as String?) ?? '',
      displayName: (json['displayName'] as String?) ?? '',
      rating: IngredientRating.fromDbValue(json['rating'] as String?),
      baseImpact: (json['baseImpact'] as num?)?.toDouble() ?? 0.0,
      adjustedImpact: (json['adjustedImpact'] as num?)?.toDouble() ?? 0.0,
      categoryMultiplier:
          (json['categoryMultiplier'] as num?)?.toDouble() ?? 1.0,
      shortReason: (json['shortReason'] as String?) ?? '',
      concerns: (json['concerns'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(growable: false),
      matchSource: MatchSource.values.firstWhere(
        (m) => m.name == json['matchSource'],
        orElse: () => MatchSource.fallbackUnknown,
      ),
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0.0,
      matchedName: json['matchedName'] as String?,
      categoryNote: json['categoryNote'] as String?,
    );
  }
}

/// Complete output of [ScoringEngine.analyze] and serialized row for
/// the SQLite `scan_history` table.
@immutable
class ScanAnalysisResult {
  const ScanAnalysisResult({
    this.id,
    this.productName,
    required this.mode,
    required this.categoryId,
    required this.categoryLabel,
    required this.safetyScore,
    required this.grade,
    required this.verdict,
    required this.rawText,
    required this.allIngredients,
    required this.topGoodIngredients,
    required this.topBadIngredients,
    required this.moderateIngredients,
    required this.unknownIngredients,
    required this.timestamp,
    this.allergenNotice,
  });

  final int? id;
  final String? productName;
  final ProductMode mode;
  final String categoryId;
  final String categoryLabel;

  /// Overall score clamped to 0..100.
  final int safetyScore;

  /// Letter grade aligned with verdict:
  /// A (85-100 Safe), B (70-84 Safe), C (50-69 Moderate),
  /// D (35-49 Avoid), E (0-34 Avoid).
  final String grade;

  /// Overall verdict: Safe (70-100), Moderate (50-69), Avoid (0-49).
  final SafetyLevel verdict;
  final String rawText;
  final List<ScoredIngredient> allIngredients;
  final List<ScoredIngredient> topGoodIngredients;
  final List<ScoredIngredient> topBadIngredients;
  final List<ScoredIngredient> moderateIngredients;
  final List<ScoredIngredient> unknownIngredients;
  final DateTime timestamp;
  final String? allergenNotice;

  String get verdictLabel => switch (verdict) {
        SafetyLevel.safe => 'Safe',
        SafetyLevel.caution => 'Moderate',
        SafetyLevel.avoid => 'Avoid',
      };

  String encodeResultsJson() {
    return jsonEncode({
      'categoryId': categoryId,
      'categoryLabel': categoryLabel,
      'verdict': verdict.name,
      if (allergenNotice != null && allergenNotice!.isNotEmpty)
        'allergenNotice': allergenNotice,
      'allIngredients': allIngredients.map((i) => i.toJson()).toList(),
      'topGoodIngredients': topGoodIngredients.map((i) => i.toJson()).toList(),
      'topBadIngredients': topBadIngredients.map((i) => i.toJson()).toList(),
      'moderateIngredients':
          moderateIngredients.map((i) => i.toJson()).toList(),
      'unknownIngredients': unknownIngredients.map((i) => i.toJson()).toList(),
    });
  }

  Map<String, Object?> toHistoryMap() => {
        if (id != null) 'id': id,
        'product_name': productName,
        'mode': mode.storageKey,
        'category': categoryLabel,
        'safety_score': safetyScore,
        'grade': grade,
        'raw_text': rawText,
        'results_json': encodeResultsJson(),
        'timestamp': timestamp.millisecondsSinceEpoch,
      };

  ScanAnalysisResult copyWith({
    int? id,
    String? productName,
    String? allergenNotice,
  }) {
    return ScanAnalysisResult(
      id: id ?? this.id,
      productName: productName ?? this.productName,
      mode: mode,
      categoryId: categoryId,
      categoryLabel: categoryLabel,
      safetyScore: safetyScore,
      grade: grade,
      verdict: verdict,
      rawText: rawText,
      allIngredients: allIngredients,
      topGoodIngredients: topGoodIngredients,
      topBadIngredients: topBadIngredients,
      moderateIngredients: moderateIngredients,
      unknownIngredients: unknownIngredients,
      timestamp: timestamp,
      allergenNotice: allergenNotice ?? this.allergenNotice,
    );
  }

  factory ScanAnalysisResult.fromHistoryMap(Map<String, Object?> map) {
    final decoded =
        jsonDecode((map['results_json'] as String?) ?? '{}') as Map<String, Object?>;

    List<ScoredIngredient> readList(String key) {
      final raw = decoded[key] as List<dynamic>? ?? const [];
      return raw
          .whereType<Map<String, Object?>>()
          .map(ScoredIngredient.fromJson)
          .toList(growable: false);
    }

    final score = (map['safety_score'] as num?)?.toInt() ?? 50;
    final verdictName = decoded['verdict'] as String?;
    final verdict = SafetyLevel.values.firstWhere(
      (v) => v.name == verdictName,
      orElse: () => score >= 80
          ? SafetyLevel.safe
          : score >= 50
              ? SafetyLevel.caution
              : SafetyLevel.avoid,
    );

    return ScanAnalysisResult(
      id: map['id'] as int?,
      productName: map['product_name'] as String?,
      mode: ProductMode.fromStorageKey(map['mode'] as String?),
      categoryId: (decoded['categoryId'] as String?) ?? '',
      categoryLabel:
          (decoded['categoryLabel'] as String?) ?? (map['category'] as String? ?? ''),
      safetyScore: score,
      grade: (map['grade'] as String?) ?? 'C',
      verdict: verdict,
      rawText: (map['raw_text'] as String?) ?? '',
      allIngredients: readList('allIngredients'),
      topGoodIngredients: readList('topGoodIngredients'),
      topBadIngredients: readList('topBadIngredients'),
      moderateIngredients: readList('moderateIngredients'),
      unknownIngredients: readList('unknownIngredients'),
      timestamp: DateTime.fromMillisecondsSinceEpoch(
        (map['timestamp'] as num?)?.toInt() ?? 0,
      ),
      allergenNotice: decoded['allergenNotice'] as String?,
    );
  }
}
