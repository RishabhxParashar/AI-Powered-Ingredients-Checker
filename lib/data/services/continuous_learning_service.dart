import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../models/ingredient_record.dart';
import '../models/product_mode.dart';
import '../models/scan_analysis_result.dart';
import '../models/scan_request.dart';
import 'ingredient_parser.dart';
import 'ingredient_vectorizer.dart';
import 'pipeline_interfaces.dart';

/// Default 100% offline [IngredientKnowledgeResolver].
///
/// Infers structured safety metadata for unseen ingredients using biochemical
/// and culinary family patterns plus optional high-confidence model hints.
/// To enable remote lookup (e.g., Open Food Facts / PubChem / backend API) in
/// the future, implement [IngredientKnowledgeResolver] and inject it into
/// [ContinuousLearningService] without changing any UI or scoring code.
class OfflineHeuristicKnowledgeResolver
    implements IngredientKnowledgeResolver {
  const OfflineHeuristicKnowledgeResolver();

  @override
  Future<IngredientRecord?> resolveIngredient({
    required String ingredientName,
    required ScanRequest request,
    ClassifierPrediction? modelHint,
  }) async {
    final cleaned = ingredientName.trim();
    if (IngredientParser.isLikelyNoiseToken(cleaned)) return null;

    final lower = cleaned.toLowerCase();
    final isFood = request.mode == ProductMode.food;

    final matched = isFood
        ? _resolveFoodPattern(cleaned, lower)
        : _resolveCosmeticPattern(cleaned, lower);
    if (matched != null) return matched;

    // Fallback: promote high-confidence on-device classifier estimates so
    // future scans match directly from SQLite.
    if (modelHint != null &&
        modelHint.isModelAvailable &&
        modelHint.confidence >= 0.72 &&
        modelHint.rating != IngredientRating.unknown) {
      return IngredientRecord(
        name: _titleCase(cleaned),
        aliases: lower,
        type: request.mode,
        rating: modelHint.rating,
        scoreImpact: modelHint.scoreImpact,
        shortReason: _neutralReasonForRating(modelHint.rating, request.mode),
        concerns: modelHint.concerns.join(', '),
      );
    }

    return null;
  }

  IngredientRecord? _resolveFoodPattern(String raw, String lower) {
    final title = _titleCase(raw);

    if (RegExp(r'(?:paraben|nitrite|nitrate|bromat|tbhq|tartrazine|aspartame|sucralose|saccharin|acesulfame|hydrogenated)|\b(?:bha|bht|red\s*\d|yellow\s*\d|blue\s*\d|trans\s*fat)\b')
        .hasMatch(lower)) {
      return IngredientRecord(
        name: title,
        aliases: lower,
        type: ProductMode.food,
        rating: IngredientRating.bad,
        scoreImpact: -10,
        shortReason: 'Synthetic additive or fat best limited in packaged foods.',
        concerns: 'additive',
      );
    }

    if (RegExp(r'\b(benzoate|sorbate|sulfite|sulphite|glutamate|msg|flavor\s*enhancer|artificial\s*colou?r|artificial\s*flavou?r|corn\s*syrup|high\s*fructose|invert\s*sugar|palm\s*oil|palmolein|refined\s*flour|maida|maltodextrin)\b')
        .hasMatch(lower)) {
      return IngredientRecord(
        name: title,
        aliases: lower,
        type: ProductMode.food,
        rating: IngredientRating.moderate,
        scoreImpact: -5,
        shortReason: 'Processed food ingredient best consumed in moderation.',
        concerns: 'processed',
      );
    }

    if (RegExp(r'\b(oats?|millet|ragi|jowar|bajra|quinoa|whole\s*wheat|whole\s*grain|flax|chia|almond|walnut|cashew|pistachio|pecan|hazelnut|seed|lentil|chickpea|bean|turmeric|ginger|cinnamon|cardamom|olive\s*oil|avocado|spinach|berry|berries|cocoa|protein|fiber|vitamin|probiotic)\b')
        .hasMatch(lower)) {
      return IngredientRecord(
        name: title,
        aliases: lower,
        type: ProductMode.food,
        rating: IngredientRating.good,
        scoreImpact: 5,
        shortReason: 'Wholesome nutrient-dense food ingredient.',
        concerns: _inferFoodAllergenConcerns(lower),
      );
    }

    if (RegExp(r'\b(extract|powder|oil|flour|starch|gum|lecithin|acid|citrate|carbonate|phosphate|milk|whey|butter|cream|cheese|yogurt|curd|spice|herb|salt|sugar|syrup)\b')
        .hasMatch(lower)) {
      final isSweetOrSalty = RegExp(r'\b(sugar|syrup|salt|sodium)\b').hasMatch(lower);
      return IngredientRecord(
        name: title,
        aliases: lower,
        type: ProductMode.food,
        rating: isSweetOrSalty ? IngredientRating.moderate : IngredientRating.good,
        scoreImpact: isSweetOrSalty ? -4 : 2,
        shortReason: isSweetOrSalty
            ? 'Adds sweetness or sodium; best enjoyed in moderate amounts.'
            : 'Common culinary or natural food ingredient.',
        concerns: _inferFoodAllergenConcerns(lower),
      );
    }

    return null;
  }

  IngredientRecord? _resolveCosmeticPattern(String raw, String lower) {
    final title = _titleCase(raw);

    if (RegExp(r'(?:paraben|phthalate|formaldehyde|triclosan|oxybenzone|hydroquinone|toluene|resorcinol)|\b(?:lead|mercury|dmdm\s*hydantoin|methylisothiazolinone)\b')
        .hasMatch(lower)) {
      return IngredientRecord(
        name: title,
        aliases: lower,
        type: ProductMode.cosmetic,
        rating: IngredientRating.bad,
        scoreImpact: -11,
        shortReason: 'Harsh preservative or sensitizing cosmetic additive.',
        concerns: 'harsh_additive',
      );
    }

    if (RegExp(r'(?:sulfate|sulphate|siloxane|methicone|peg-\d)|\b(?:sls|sles|fragrance|parfum|perfume|alcohol\s*denat|isopropyl\s*alcohol|sd\s*alcohol|phenoxyethanol|dimethicone|mineral\s*oil|petrolatum|essential\s*oil|linalool|limonene)\b')
        .hasMatch(lower)) {
      return IngredientRecord(
        name: title,
        aliases: lower,
        type: ProductMode.cosmetic,
        rating: IngredientRating.moderate,
        scoreImpact: -5,
        shortReason: 'May irritate or dry sensitive skin depending on concentration.',
        concerns: 'sensitizer',
      );
    }

    if (RegExp(r'\b(ceramide|peptide|niacinamide|hyaluron|panthenol|squalane|glycerin|allantoin|centella|cica|aloe|oat|shea|jojoba|tocopherol|vitamin\s*[a-e]|zinc\s*oxide|titanium\s*dioxide|butter|oil|extract|water|aqua|ferment)\b')
        .hasMatch(lower)) {
      return IngredientRecord(
        name: title,
        aliases: lower,
        type: ProductMode.cosmetic,
        rating: IngredientRating.good,
        scoreImpact: 5,
        shortReason: 'Gentle, hydrating, or barrier-supporting cosmetic ingredient.',
        concerns: 'gentle',
      );
    }

    return null;
  }

  String _inferFoodAllergenConcerns(String lower) {
    final tags = <String>[];
    if (RegExp(r'\b(wheat|gluten|barley|rye|malt)\b').hasMatch(lower)) {
      tags.add('gluten');
    }
    if (RegExp(r'\b(milk|dairy|whey|casein|butter|cream|cheese|yogurt|curd)\b')
        .hasMatch(lower)) {
      tags.add('dairy');
    }
    if (RegExp(r'\b(cashew|almond|walnut|pistachio|pecan|hazelnut)\b')
        .hasMatch(lower)) {
      tags.add('tree_nut');
    }
    if (RegExp(r'\b(peanut|groundnut)\b').hasMatch(lower)) {
      tags.add('peanut');
    }
    if (RegExp(r'\b(soy|soya|lecithin)\b').hasMatch(lower)) {
      tags.add('soy');
    }
    return tags.join(', ');
  }

  String _neutralReasonForRating(IngredientRating rating, ProductMode mode) {
    return switch (rating) {
      IngredientRating.good => mode == ProductMode.food
          ? 'Beneficial or gentle food ingredient.'
          : 'Gentle, supportive cosmetic ingredient.',
      IngredientRating.moderate => mode == ProductMode.food
          ? 'Best consumed in moderate amounts.'
          : 'May cause sensitivity for some skin types.',
      IngredientRating.bad => mode == ProductMode.food
          ? 'Additive best limited in regular diets.'
          : 'Ingredient best avoided for sensitive skin.',
      IngredientRating.unknown => '',
    };
  }

  String _titleCase(String input) {
    return input
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) => w.length == 1
            ? w.toUpperCase()
            : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
        .join(' ');
  }
}

/// Candidate unseen ingredient captured during a scan for silent background
/// continuous learning.
class UnseenLearningCandidate {
  const UnseenLearningCandidate({
    required this.rawName,
    required this.normalizedName,
    this.modelHint,
  });

  final String rawName;
  final String normalizedName;
  final ClassifierPrediction? modelHint;
}

/// Silent, fully abstracted continuous learning service:
/// - Never surfaces UI prompts, spinners, or "unverified" states to the user.
/// - Filters out OCR metadata/noise so only real ingredients are learned.
/// - Resolves info via [IngredientKnowledgeResolver], saves new records into
///   SQLite `ingredients`, logs them for offline `.tflite` retraining, and
///   updates SQLite `adaptive_model_memory` for instant similarity scoring.
class ContinuousLearningService {
  ContinuousLearningService({
    required this._store,
    IngredientKnowledgeResolver? resolver,
    IngredientVectorizer? vectorizer,
    this.similarityThreshold = 0.72,
  })  : _resolver = resolver ?? const OfflineHeuristicKnowledgeResolver(),
        _vectorizer = vectorizer ?? const IngredientVectorizer();

  final AdaptiveLearningStore? _store;
  final IngredientKnowledgeResolver _resolver;
  final IngredientVectorizer _vectorizer;
  final double similarityThreshold;

  final Map<ProductMode, List<AdaptivePrototype>> _memoryCache = {};

  /// Queries the on-device adaptive prototype layer for unseen ingredients
  /// similar to ones already learned in past scans.
  Future<ClassifierPrediction?> predictFromAdaptiveMemory({
    required String ingredientName,
    required ScanRequest request,
  }) async {
    final store = _store;
    if (store == null) return null;

    try {
      final prototypes = await _getPrototypes(store, request.mode);
      if (prototypes.isEmpty) return null;

      final queryVec = _vectorizer.vectorize(ingredientName, request.mode);
      AdaptivePrototype? best;
      double bestSim = 0.0;

      for (final proto in prototypes) {
        final sim = _cosineSimilarity(queryVec, proto.featureVector);
        if (sim > bestSim) {
          bestSim = sim;
          best = proto;
        }
      }

      if (best == null || bestSim < similarityThreshold) return null;

      final combinedConfidence = (bestSim * best.confidence).clamp(0.0, 1.0);
      return ClassifierPrediction(
        rating: best.rating,
        scoreImpact: double.parse(
          (best.scoreImpact * bestSim).toStringAsFixed(2),
        ),
        confidence: combinedConfidence,
        shortReason: switch (best.rating) {
          IngredientRating.good => request.mode == ProductMode.food
              ? 'Beneficial or gentle food ingredient.'
              : 'Gentle, supportive cosmetic ingredient.',
          IngredientRating.moderate => request.mode == ProductMode.food
              ? 'Best consumed in moderate amounts.'
              : 'May cause sensitivity for some skin types.',
          IngredientRating.bad => request.mode == ProductMode.food
              ? 'Additive best limited in regular diets.'
              : 'Ingredient best avoided for sensitive skin.',
          IngredientRating.unknown => '',
        },
        isModelAvailable: true,
      );
    } catch (e) {
      debugPrint('PureCheck adaptive lookup skipped: $e');
      return null;
    }
  }

  /// Runs silently in the background to learn unseen ingredients into SQLite
  /// and update the on-device adaptive model memory.
  Future<void> learnUnseenIngredients({
    required List<UnseenLearningCandidate> candidates,
    required ScanRequest request,
  }) async {
    final store = _store;
    if (store == null || candidates.isEmpty) return;

    final seen = <String>{};
    for (final candidate in candidates) {
      if (candidate.normalizedName.isEmpty) continue;
      if (!seen.add(candidate.normalizedName)) continue;
      if (IngredientParser.isLikelyNoiseToken(candidate.rawName)) continue;

      try {
        final resolved = await _resolver.resolveIngredient(
          ingredientName: candidate.rawName,
          request: request,
          modelHint: candidate.modelHint,
        );

        if (resolved == null) {
          await store.recordUnseenOccurrence(
            rawName: candidate.rawName,
            normalizedName: candidate.normalizedName,
            mode: request.mode,
            status: 'queued',
          );
          continue;
        }

        await store.upsertLearnedIngredient(resolved);
        await store.recordUnseenOccurrence(
          rawName: candidate.rawName,
          normalizedName: candidate.normalizedName,
          mode: request.mode,
          status: 'learned',
        );

        final vec = _vectorizer.vectorize(candidate.rawName, request.mode);
        await store.saveAdaptivePrototype(
          normalizedName: candidate.normalizedName,
          mode: request.mode,
          rating: resolved.rating,
          scoreImpact: resolved.scoreImpact,
          confidence: 0.85,
          featureVector: vec,
        );

        // Invalidate in-memory cache so the very next scan sees the update.
        _memoryCache.remove(request.mode);
      } catch (e) {
        debugPrint('PureCheck silent learning skipped: $e');
      }
    }
  }

  Future<List<AdaptivePrototype>> _getPrototypes(
    AdaptiveLearningStore store,
    ProductMode mode,
  ) async {
    final cached = _memoryCache[mode];
    if (cached != null) return cached;
    final loaded = await store.loadAdaptivePrototypes(mode);
    _memoryCache[mode] = loaded;
    return loaded;
  }

  static double _cosineSimilarity(List<double> a, List<double> b) {
    final len = math.min(a.length, b.length);
    double dot = 0.0;
    double normA = 0.0;
    double normB = 0.0;
    for (int i = 0; i < len; i++) {
      final x = a[i];
      final y = b[i];
      if (x != 0 && y != 0) dot += x * y;
      normA += x * x;
      normB += y * y;
    }
    if (normA <= 0 || normB <= 0) return 0.0;
    return dot / (math.sqrt(normA) * math.sqrt(normB));
  }
}
