import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../core/widgets/semantic_badge.dart';
import '../models/ingredient_record.dart';
import '../models/parsed_scan_payload.dart';
import '../models/scan_analysis_result.dart';
import '../models/scan_request.dart';
import 'category_rule_weights.dart';
import 'continuous_learning_service.dart';
import 'fallback_classifier_service.dart';
import 'ingredient_parser.dart';
import 'pipeline_interfaces.dart';

/// Hybrid offline ingredient scoring engine:
/// 1. Exact & alias dictionary lookup in SQLite (includes silently learned items)
/// 2. Levenshtein fuzzy matching for minor OCR typos
/// 3. On-device adaptive prototype memory (continuous learning overlay)
/// 4. Quantized local ML classifier fallback for unseen ingredients
/// 5. Silent background continuous learning hook for unseen non-noise items
class ScoringEngine {
  ScoringEngine({
    required this._lookupSource,
    LocalClassifierService? classifierService,
    this._historyRepository,
    this._learningService,
  }) : _classifierService =
            classifierService ?? const FallbackClassifierService();

  final IngredientLookupSource _lookupSource;
  final LocalClassifierService _classifierService;
  final LocalHistoryRepository? _historyRepository;
  final ContinuousLearningService? _learningService;

  /// Baseline neutral score before positive/negative ingredient impacts.
  static const double _baselineScore = 76.0;

  /// Minimum normalized Levenshtein similarity accepted for fuzzy OCR matches.
  static const double _fuzzyThreshold = 0.80;

  /// Runs the full hybrid pipeline on [payload].
  /// Automatically persists the result to `scan_history` when
  /// [saveToHistory] is `true` and a history repository is provided.
  Future<ScanAnalysisResult> analyze(
    ParsedScanPayload payload, {
    bool saveToHistory = true,
  }) async {
    final request = payload.request;
    final dictionary = await _lookupSource.getIngredientsByType(request.mode);
    final index = _DictionaryIndex.fromRecords(dictionary);

    // Track canonical ingredient keys so aliases, percentage variants, and
    // fuzzy OCR matches never duplicate visually or double-count score impact.
    // Keep the first occurrence (highest concentration on descending labels).
    final seenCanonicalKeys = <String>{};
    final scoredItems = <ScoredIngredient>[];
    final unseenCandidates = <UnseenLearningCandidate>[];

    for (final rawIngredient in payload.ingredients) {
      final (scored, candidate) = await _scoreSingleIngredient(
        rawIngredient: rawIngredient,
        index: index,
        request: request,
      );
      final canonicalKey = _canonicalKeyFor(scored);
      if (!seenCanonicalKeys.add(canonicalKey)) {
        continue;
      }
      scoredItems.add(scored);
      if (candidate != null) {
        unseenCandidates.add(candidate);
      }
    }

    // Silently trigger continuous learning in the background without blocking
    // or surfacing any UI to the user.
    if (_learningService != null && unseenCandidates.isNotEmpty) {
      unawaited(
        _learningService
            .learnUnseenIngredients(
              candidates: unseenCandidates,
              request: request,
            )
            .catchError(
              (Object e) => debugPrint('PureCheck background learning error: $e'),
            ),
      );
    }

    // Compute weighted 0..100 score.
    // Note: Ingredients listed earlier carry slightly higher impact when they
    // dominate the formula (e.g., first 3 ingredients on a back label).
    double runningScore = _baselineScore;
    for (int i = 0; i < scoredItems.length; i++) {
      final item = scoredItems[i];
      final positionFactor = i < 3 ? 1.15 : (i < 6 ? 1.0 : 0.88);
      runningScore += item.adjustedImpact * positionFactor;
    }

    final safetyScore = runningScore.round().clamp(0, 100);
    final verdict = _computeVerdict(safetyScore);
    final grade = _computeGrade(safetyScore);

    // Partition and rank ingredient highlights.
    final good = scoredItems
        .where((i) => i.rating == IngredientRating.good)
        .toList()
      ..sort((a, b) => b.adjustedImpact.compareTo(a.adjustedImpact));

    final bad = scoredItems
        .where((i) => i.rating == IngredientRating.bad)
        .toList()
      ..sort((a, b) => a.adjustedImpact.compareTo(b.adjustedImpact));

    final moderate = scoredItems
        .where((i) => i.rating == IngredientRating.moderate)
        .toList()
      ..sort((a, b) => a.adjustedImpact.compareTo(b.adjustedImpact));

    final unknown = scoredItems
        .where((i) => i.rating == IngredientRating.unknown)
        .toList();

    var result = ScanAnalysisResult(
      mode: request.mode,
      categoryId: request.category.id,
      categoryLabel: request.category.label,
      safetyScore: safetyScore,
      grade: grade,
      verdict: verdict,
      rawText: payload.rawOcrText,
      allIngredients: scoredItems,
      topGoodIngredients: good.take(5).toList(growable: false),
      topBadIngredients: bad.take(5).toList(growable: false),
      moderateIngredients: moderate,
      unknownIngredients: unknown,
      timestamp: DateTime.now(),
      allergenNotice: payload.allergenNotice,
    );

    if (saveToHistory && _historyRepository != null) {
      final rowId = await _historyRepository.saveScan(result);
      result = result.copyWith(id: rowId);
    }

    return result;
  }

  Future<(ScoredIngredient, UnseenLearningCandidate?)> _scoreSingleIngredient({
    required String rawIngredient,
    required _DictionaryIndex index,
    required ScanRequest request,
  }) async {
    final normalized = normalizeForMatch(rawIngredient);

    // Step A1: Exact name or alias lookup (includes previously learned items).
    final exactRecord = index.findExact(normalized);
    if (exactRecord != null) {
      return (
        _applyCategoryWeight(
          originalText: rawIngredient,
          record: exactRecord,
          request: request,
          matchSource: MatchSource.exactDictionary,
          confidence: 1.0,
        ),
        null,
      );
    }

    // Step A2: Fuzzy Levenshtein lookup for minor OCR typos (e.g., "Niacinmide").
    final fuzzyMatch = index.findFuzzy(normalized, threshold: _fuzzyThreshold);
    if (fuzzyMatch != null) {
      return (
        _applyCategoryWeight(
          originalText: rawIngredient,
          record: fuzzyMatch.record,
          request: request,
          matchSource: MatchSource.fuzzyDictionary,
          confidence: fuzzyMatch.similarity,
        ),
        null,
      );
    }

    // Guard: never send license numbers, dates, prices, or label metadata to ML
    // or continuous learning.
    if (IngredientParser.isLikelyNoiseToken(rawIngredient)) {
      return (
        ScoredIngredient(
          originalText: rawIngredient,
          displayName: rawIngredient,
          rating: IngredientRating.unknown,
          baseImpact: 0.0,
          adjustedImpact: 0.0,
          categoryMultiplier: 1.0,
          shortReason: '',
          concerns: const [],
          matchSource: MatchSource.fallbackUnknown,
          confidence: 0.0,
        ),
        null,
      );
    }

    // Step B1: Check on-device adaptive prototype memory (continuous learning).
    final adaptivePrediction = await _learningService?.predictFromAdaptiveMemory(
      ingredientName: rawIngredient,
      request: request,
    );

    // Step B2: Quantized local ML text classifier fallback for unknown terms.
    final prediction = adaptivePrediction ??
        await _classifierService.classifyUnknownIngredient(
          ingredientName: rawIngredient,
          request: request,
        );

    final candidate = UnseenLearningCandidate(
      rawName: rawIngredient,
      normalizedName: normalized,
      modelHint: prediction,
    );

    // Whole-food allergen fairness: do not penalize plain whole foods (e.g.,
    // "Cashew Nuts", "Milk Solids") as general-health Moderate/Avoid items when
    // guessed by the ML fallback — personal allergens are flagged separately.
    final wholeFoodTags = _detectWholeFoodAllergenTags(normalized);
    if (wholeFoodTags.isNotEmpty &&
        (prediction.rating == IngredientRating.moderate ||
            prediction.rating == IngredientRating.bad)) {
      return (
        ScoredIngredient(
          originalText: rawIngredient,
          displayName: rawIngredient,
          rating: IngredientRating.unknown,
          baseImpact: 0.0,
          adjustedImpact: 0.0,
          categoryMultiplier: 1.0,
          shortReason: '',
          concerns: wholeFoodTags,
          matchSource: MatchSource.fallbackUnknown,
          confidence: prediction.confidence,
        ),
        candidate,
      );
    }

    final isNegative = prediction.scoreImpact < 0;
    final adjustment = CategoryRuleWeights.evaluate(
      categoryId: request.category.id,
      concernTags: prediction.concerns,
      isNegative: isNegative,
    );

    return (
      ScoredIngredient(
        originalText: rawIngredient,
        displayName: rawIngredient,
        rating: prediction.rating,
        baseImpact: prediction.scoreImpact,
        adjustedImpact: prediction.scoreImpact * adjustment.multiplier,
        categoryMultiplier: adjustment.multiplier,
        shortReason: prediction.shortReason,
        concerns: prediction.concerns,
        matchSource: prediction.isModelAvailable
            ? MatchSource.mlClassifier
            : MatchSource.fallbackUnknown,
        confidence: prediction.confidence,
        categoryNote: adjustment.note,
      ),
      candidate,
    );
  }

  ScoredIngredient _applyCategoryWeight({
    required String originalText,
    required IngredientRecord record,
    required ScanRequest request,
    required MatchSource matchSource,
    required double confidence,
  }) {
    final isNegative = record.scoreImpact < 0;
    final adjustment = CategoryRuleWeights.evaluate(
      categoryId: request.category.id,
      concernTags: record.concernTags,
      isNegative: isNegative,
    );

    final adjustedImpact = record.scoreImpact * adjustment.multiplier;

    return ScoredIngredient(
      originalText: originalText,
      displayName: record.name,
      rating: record.rating,
      baseImpact: record.scoreImpact,
      adjustedImpact: adjustedImpact,
      categoryMultiplier: adjustment.multiplier,
      shortReason: record.shortReason,
      concerns: record.concernTags,
      matchSource: matchSource,
      confidence: confidence,
      matchedName: record.name,
      categoryNote: adjustment.note,
    );
  }

  static List<String> _detectWholeFoodAllergenTags(String normalized) {
    final tags = <String>[];
    if (RegExp(r'\b(milk|milk solids|dairy|whey|casein|butter|cheese|paneer|cream|yogurt|curd)\b')
        .hasMatch(normalized)) {
      tags.addAll(['dairy', 'allergen']);
    }
    if (RegExp(r'\b(cashew|almond|walnut|pistachio|pecan|hazelnut|macadamia|brazil nut)\b')
        .hasMatch(normalized)) {
      tags.addAll(['tree_nut', 'allergen']);
    }
    if (RegExp(r'\b(peanut|groundnut)\b').hasMatch(normalized)) {
      tags.addAll(['peanut', 'allergen']);
    }
    if (RegExp(r'\b(soy|soya|soybean|edamame|tofu)\b').hasMatch(normalized)) {
      tags.addAll(['soy', 'allergen']);
    }
    if (RegExp(r'\b(sesame|tahini)\b').hasMatch(normalized)) {
      tags.addAll(['sesame', 'allergen']);
    }
    if (RegExp(r'\beggs?\b').hasMatch(normalized)) {
      tags.addAll(['egg', 'allergen']);
    }
    return tags.toSet().toList(growable: false);
  }

  static String _canonicalKeyFor(ScoredIngredient item) {
    final matched = item.matchedName;
    if (matched != null && matched.trim().isNotEmpty) {
      return 'dict:${normalizeForMatch(matched)}';
    }
    return 'raw:${normalizeForMatch(item.displayName)}';
  }

  static SafetyLevel _computeVerdict(int score) {
    if (score >= 70) return SafetyLevel.safe;
    if (score >= 50) return SafetyLevel.caution;
    return SafetyLevel.avoid;
  }

  static String _computeGrade(int score) {
    if (score >= 85) return 'A';
    if (score >= 70) return 'B';
    if (score >= 50) return 'C';
    if (score >= 35) return 'D';
    return 'E';
  }

  /// Normalizes OCR strings before matching:
  /// lowercases, strips parenthetical percentages like `(62%)`, drops noise
  /// punctuation, and collapses whitespace.
  static String normalizeForMatch(String input) {
    var s = input.toLowerCase().trim();
    // Drop numeric percentages like "(10%)" or "10.0%".
    s = s.replaceAll(RegExp(r'\(\s*\d+(?:\.\d+)?%\s*\)'), ' ');
    s = s.replaceAll(RegExp(r'\b\d+(?:\.\d+)?%(?!\w)'), ' ');
    // Strip punctuation except hyphens inside INS/PEG/chemical identifiers.
    s = s.replaceAll(RegExp(r'[^a-z0-9\-\s]'), ' ');
    s = s.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    return s;
  }

  /// Normalized Levenshtein similarity in `[0.0, 1.0]`.
  static double similarity(String a, String b) {
    if (a == b) return 1.0;
    if (a.isEmpty || b.isEmpty) return 0.0;

    final maxLen = math.max(a.length, b.length);
    final distance = levenshteinDistance(a, b);
    return 1.0 - (distance / maxLen);
  }

  /// Classic iterative Levenshtein edit distance (O(min(m, n)) space).
  static int levenshteinDistance(String s, String t) {
    if (s == t) return 0;
    if (s.isEmpty) return t.length;
    if (t.isEmpty) return s.length;

    final prev = List<int>.generate(t.length + 1, (i) => i);
    final curr = List<int>.filled(t.length + 1, 0);

    for (int i = 0; i < s.length; i++) {
      curr[0] = i + 1;
      for (int j = 0; j < t.length; j++) {
        final cost = s.codeUnitAt(i) == t.codeUnitAt(j) ? 0 : 1;
        curr[j + 1] = math.min(
          math.min(curr[j] + 1, prev[j + 1] + 1),
          prev[j] + cost,
        );
      }
      for (int j = 0; j <= t.length; j++) {
        prev[j] = curr[j];
      }
    }

    return prev[t.length];
  }
}

class _FuzzyMatch {
  const _FuzzyMatch({
    required this.record,
    required this.similarity,
  });

  final IngredientRecord record;
  final double similarity;
}

class _DictionaryIndex {
  _DictionaryIndex(this._exactMap, this._terms);

  final Map<String, IngredientRecord> _exactMap;
  final List<(String term, IngredientRecord record)> _terms;

  factory _DictionaryIndex.fromRecords(List<IngredientRecord> records) {
    final exactMap = <String, IngredientRecord>{};
    final terms = <(String, IngredientRecord)>[];

    for (final record in records) {
      // Defensive guard: only curated dictionary records may score as exact
      // or fuzzy dictionary matches.
      if (!record.source.isCurated) continue;
      final canonical = ScoringEngine.normalizeForMatch(record.name);
      if (canonical.isNotEmpty) {
        exactMap.putIfAbsent(canonical, () => record);
        terms.add((canonical, record));
      }
      for (final alias in record.aliasList) {
        final normalizedAlias = ScoringEngine.normalizeForMatch(alias);
        if (normalizedAlias.isNotEmpty) {
          exactMap.putIfAbsent(normalizedAlias, () => record);
          terms.add((normalizedAlias, record));
        }
      }
    }

    // Sort longest-first so compound ingredient phrases match their most
    // specific dictionary entry instead of an earlier short alias like "sugar".
    terms.sort((a, b) {
      final lenCmp = b.$1.length.compareTo(a.$1.length);
      return lenCmp != 0 ? lenCmp : a.$1.compareTo(b.$1);
    });

    return _DictionaryIndex(exactMap, terms);
  }

  static const Set<String> _benignModifiers = {
    'edible',
    'iodised',
    'iodized',
    'organic',
    'pure',
    'purified',
    'distilled',
    'deionized',
    'filtered',
    'raw',
    'unrefined',
    'liquid',
    'granulated',
    'crystalline',
    'extra',
    'fresh',
    'natural',
    'added',
    'grade',
  };

  static final RegExp _negationPhrase = RegExp(
    r'\b(?:free|without|no\s+added|zero)\b',
  );

  static final RegExp _identityQualifier = RegExp(
    r'\b(?:substitute|alternative|replacer|alcohol)\b',
  );

  static final RegExp _eCodeTerm = RegExp(r'^e\d+[a-z]?$');

  IngredientRecord? findExact(String normalized) {
    final direct = _exactMap[normalized];
    if (direct != null) return direct;

    if (!normalized.contains(' ')) return null;

    // Never match negated claims (e.g., "palm oil free", "no added sugar")
    // or identity-changed phrases (e.g., "sugar alcohol", "salt substitute")
    // against inner dictionary terms.
    if (_negationPhrase.hasMatch(normalized) ||
        _identityQualifier.hasMatch(normalized)) {
      return null;
    }

    // Try stripping only neutral label modifiers (e.g., "iodised salt" -> "salt").
    final words = normalized.split(' ').where((w) => w.isNotEmpty).toList();
    final coreWords = words.where((w) => !_benignModifiers.contains(w)).toList();
    if (coreWords.isNotEmpty && coreWords.length < words.length) {
      final stripped = coreWords.join(' ');
      final strippedHit = _exactMap[stripped];
      if (strippedHit != null) return strippedHit;
    }

    // Fall back to whole-word phrase matching ONLY for:
    //  - multi-word dictionary phrases (e.g., "glucose syrup", "palm oil"), or
    //  - explicit additive E-codes (e.g., "e471").
    // Rejects greedy single-word collisions like "skimmed dairy curd" -> "curd"
    // or "oat milk drink" -> "milk".
    final padded = ' $normalized ';
    for (final entry in _terms) {
      final term = entry.$1;
      if (term.length < 4) continue;
      if (!term.contains(' ') && !_eCodeTerm.hasMatch(term)) continue;
      if (padded.contains(' $term ')) {
        return entry.$2;
      }
    }
    return null;
  }

  _FuzzyMatch? findFuzzy(String normalized, {required double threshold}) {
    // Skip fuzzy matching on very short codes (like "ha", "bht") to avoid false hits.
    if (normalized.length < 4) return null;

    _FuzzyMatch? best;
    for (final (term, record) in _terms) {
      if (term.length < 4) continue;
      // Fast length-difference pruning before running edit distance.
      final lenDiff = (normalized.length - term.length).abs();
      final maxLen = math.max(normalized.length, term.length);
      if (1.0 - (lenDiff / maxLen) < threshold) continue;

      final score = ScoringEngine.similarity(normalized, term);
      if (score >= threshold && (best == null || score > best.similarity)) {
        best = _FuzzyMatch(record: record, similarity: score);
      }
    }

    return best;
  }
}
