import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_litert/flutter_litert.dart';

import '../models/ingredient_record.dart';
import '../models/scan_analysis_result.dart';
import '../models/scan_request.dart';
import 'ingredient_vectorizer.dart';
import 'pipeline_interfaces.dart';

/// On-device TensorFlow Lite implementation of [LocalClassifierService].
///
/// Uses a bundled dynamic-range quantized `.tflite` neural classifier trained
/// via `ml_training/train_and_export_tflite.py`.
/// - Lazily initializes the interpreter on first unknown ingredient.
/// - Returns a safe neutral/unknown fallback whenever top probability is below
///   [confidenceThreshold] (`0.55`) or if native TFLite is unavailable (e.g.,
///   headless VM tests).
class TfliteClassifierService implements LocalClassifierService {
  TfliteClassifierService({
    this.modelAssetPath = 'assets/models/ingredient_classifier.tflite',
    this.metadataAssetPath = 'assets/models/model_metadata.json',
    this.confidenceThreshold = 0.70,
  });

  final String modelAssetPath;
  final String metadataAssetPath;
  final double confidenceThreshold;

  Interpreter? _interpreter;
  IngredientVectorizer _vectorizer = const IngredientVectorizer();
  List<String> _labels = const ['good', 'moderate', 'bad'];
  double _effectiveThreshold = 0.70;
  bool _attemptedLoad = false;
  bool _isReady = false;
  bool _isDisposed = false;

  @override
  bool get isModelReady => _isReady;

  /// Explicitly preloads the `.tflite` model & metadata (safe to call multiple times).
  Future<void> ensureLoaded() async {
    if (_attemptedLoad || _isDisposed) return;
    _attemptedLoad = true;

    try {
      final metaRaw = await rootBundle.loadString(metadataAssetPath);
      final meta = jsonDecode(metaRaw) as Map<String, dynamic>;

      _labels = (meta['labels'] as List<dynamic>? ?? _labels)
          .map((e) => e.toString())
          .toList(growable: false);
      final metaThreshold =
          (meta['confidence_threshold'] as num?)?.toDouble() ??
              confidenceThreshold;
      _effectiveThreshold = math.max(metaThreshold, confidenceThreshold);
      _vectorizer = IngredientVectorizer(
        hashDim: (meta['hash_dim'] as num?)?.toInt() ?? 2048,
        ngramSizes: (meta['ngram_sizes'] as List<dynamic>? ?? const [3, 4, 5])
            .map((e) => (e as num).toInt())
            .toList(growable: false),
        wordWeight: (meta['word_weight'] as num?)?.toDouble() ?? 1.5,
        bigramWeight: (meta['bigram_weight'] as num?)?.toDouble() ?? 1.2,
        ngramWeight: (meta['ngram_weight'] as num?)?.toDouble() ?? 1.0,
      );

      _interpreter = await Interpreter.fromAsset(modelAssetPath);
      _isReady = true;
    } catch (e) {
      _isReady = false;
      debugPrint('PureCheck TFLite unavailable (using safe fallback): $e');
    }
  }

  @override
  Future<ClassifierPrediction> classifyUnknownIngredient({
    required String ingredientName,
    required ScanRequest request,
  }) async {
    await ensureLoaded();

    final interpreter = _interpreter;
    if (!_isReady || interpreter == null || _isDisposed) {
      return ClassifierPrediction.neutralFallback;
    }

    try {
      final features = _vectorizer.vectorize(ingredientName, request.mode);
      final input = [features];
      final output = [List<double>.filled(_labels.length, 0.0)];

      interpreter.run(input, output);

      final probs = output.first;
      return interpretationFromProbs(
        probs: probs,
        labels: _labels,
        threshold: _effectiveThreshold,
        ingredientName: ingredientName,
      );
    } catch (e) {
      debugPrint('PureCheck TFLite inference error: $e');
      return ClassifierPrediction.neutralFallback;
    }
  }

  /// Pure helper translating softmax output probabilities into a
  /// [ClassifierPrediction], shared with unit tests.
  static ClassifierPrediction interpretationFromProbs({
    required List<double> probs,
    required List<String> labels,
    required double threshold,
    required String ingredientName,
  }) {
    if (probs.isEmpty || labels.length != probs.length) {
      return ClassifierPrediction.neutralFallback;
    }

    int bestIdx = 0;
    double bestProb = probs[0];
    for (int i = 1; i < probs.length; i++) {
      if (probs[i] > bestProb) {
        bestProb = probs[i];
        bestIdx = i;
      }
    }

    final confidence = bestProb.clamp(0.0, 1.0);
    if (confidence < threshold) {
      return ClassifierPrediction(
        rating: IngredientRating.unknown,
        scoreImpact: 0.0,
        confidence: confidence,
        shortReason:
            'Unfamiliar ingredient — confidence too low to rate automatically. Tap to review.',
        isModelAvailable: true,
      );
    }

    final rating = IngredientRating.fromDbValue(labels[bestIdx]);
    final pct = (confidence * 100).round();
    final concerns = _inferConcernTags(ingredientName);

    return switch (rating) {
      IngredientRating.good => ClassifierPrediction(
          rating: IngredientRating.good,
          scoreImpact: double.parse((4.0 * confidence).toStringAsFixed(2)),
          confidence: confidence,
          shortReason: 'Estimated gentle / beneficial ($pct% confidence).',
          concerns: concerns,
          isModelAvailable: true,
        ),
      IngredientRating.moderate => ClassifierPrediction(
          rating: IngredientRating.moderate,
          scoreImpact: double.parse((-5.5 * confidence).toStringAsFixed(2)),
          confidence: confidence,
          shortReason: 'Estimated caution ingredient ($pct% confidence).',
          concerns: concerns,
          isModelAvailable: true,
        ),
      IngredientRating.bad => ClassifierPrediction(
          rating: IngredientRating.bad,
          scoreImpact: double.parse((-11.0 * confidence).toStringAsFixed(2)),
          confidence: confidence,
          shortReason: 'Estimated higher-risk additive ($pct% confidence).',
          concerns: concerns,
          isModelAvailable: true,
        ),
      IngredientRating.unknown => ClassifierPrediction.neutralFallback,
    };
  }

  /// Lightweight keyword-to-concern mapping so category multipliers can still
  /// apply sensibly to newly classified unfamiliar chemicals.
  static List<String> _inferConcernTags(String name) {
    final lower = name.toLowerCase();
    final tags = <String>[];
    if (lower.contains('paraben')) tags.add('paraben');
    if (lower.contains('sulfate') || lower.contains('sulphate')) {
      tags.add('sulfate');
    }
    if (lower.contains('fragrance') || lower.contains('parfum')) {
      tags.add('fragrance');
    }
    if (lower.contains('alcohol denat') || lower.contains('isopropyl alcohol')) {
      tags.add('drying_alcohol');
    }
    if (lower.contains('benzoate') || lower.contains('sorbate')) {
      tags.add('preservative');
    }
    if (lower.contains('sugar') || lower.contains('syrup')) {
      tags.add('added_sugar');
    }
    if (lower.contains('red ') ||
        lower.contains('yellow ') ||
        lower.contains('blue ')) {
      tags.add('artificial_color');
    }
    return tags;
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    _interpreter?.close();
    _interpreter = null;
    _isReady = false;
  }
}
