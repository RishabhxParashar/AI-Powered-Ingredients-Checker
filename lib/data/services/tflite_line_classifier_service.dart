import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_litert/flutter_litert.dart';

import 'line_vectorizer.dart';

/// Semantic label assigned to a single ML Kit OCR line.
enum OcrLineClass {
  ingredientHeader('ingredient_header'),
  ingredientBody('ingredient_body'),
  allergenNotice('allergen_notice'),
  nutrition('nutrition'),
  marketingClaim('marketing_claim'),
  directionsNoise('directions_noise');

  const OcrLineClass(this.wireName);

  final String wireName;

  bool get isIngredientLine =>
      this == OcrLineClass.ingredientHeader ||
      this == OcrLineClass.ingredientBody;

  static OcrLineClass fromWireName(String raw) {
    for (final value in OcrLineClass.values) {
      if (value.wireName == raw) return value;
    }
    return OcrLineClass.directionsNoise;
  }
}

/// Classification result for one OCR line.
@immutable
class LineClassification {
  const LineClassification({
    required this.label,
    required this.confidence,
    this.isModelAvailable = true,
  });

  static const LineClassification unavailable = LineClassification(
    label: OcrLineClass.ingredientBody,
    confidence: 0.0,
    isModelAvailable: false,
  );

  final OcrLineClass label;
  final double confidence;
  final bool isModelAvailable;

  LineClassification copyWith({
    OcrLineClass? label,
    double? confidence,
    bool? isModelAvailable,
  }) {
    return LineClassification(
      label: label ?? this.label,
      confidence: confidence ?? this.confidence,
      isModelAvailable: isModelAvailable ?? this.isModelAvailable,
    );
  }
}

/// Contract for classifying OCR lines into ingredients vs. non-ingredients.
abstract interface class LineClassifierService {
  bool get isModelReady;

  Future<LineClassification> classifyLine({
    required String text,
    double yCenter = 0.5,
    double height = 0.04,
    double width = 0.6,
    double left = 0.05,
  });

  Future<void> dispose();
}

/// On-device quantized TensorFlow Lite line classifier for separating
/// ingredients, allergen notices, nutrition facts, marketing claims, and
/// packaging metadata noise.
class TfliteLineClassifierService implements LineClassifierService {
  TfliteLineClassifierService({
    this.modelAssetPath = 'assets/models/line_classifier.tflite',
    this.metadataAssetPath = 'assets/models/line_classifier_metadata.json',
  });

  final String modelAssetPath;
  final String metadataAssetPath;

  Interpreter? _interpreter;
  LineVectorizer _vectorizer = const LineVectorizer();
  List<String> _labels = const [
    'ingredient_header',
    'ingredient_body',
    'allergen_notice',
    'nutrition',
    'marketing_claim',
    'directions_noise',
  ];
  bool _attemptedLoad = false;
  bool _isReady = false;
  bool _isDisposed = false;

  static final RegExp _hardNoiseGuard = RegExp(
    r'\b(?:fssai|jssal|jssa1|mrp\b|batch\s*(?:no|number)|lot\s*(?:no|number)|best\s+before|expiry|exp\.?\s*date|customer\s+care|www\.|https?://|proprietary\s+food|registered\s+(?:mark|trademark)|manufactur(?:ing|ed)\s+(?:unit|by)|tacturing\s+unit)\b',
    caseSensitive: false,
  );
  static final RegExp _hardBodyClauseGuard = RegExp(
    r'\b(?:added\s+to\s+preserve\s+freshness|to\s+maintain\s+freshness|to\s+prevent\s+caking|to\s+retain\s+moisture|contains\s+(?:less\s+than\s+2%|2%\s+or\s+less)\s+of|emulsifier\s+of\s+vegetable\s+origin|flour\s+treatment\s+agent)\b',
    caseSensitive: false,
  );
  static final RegExp _nutritionUnitGuard = RegExp(
    r'\b\d+(?:\.\d+)?\s*(?:kcal|kj|mg|mcg|g)\b',
    caseSensitive: false,
  );
  static final RegExp _garbledNoiseChars = RegExp(r'''[\\^~§`|]''');
  static final RegExp _nonAsciiChar = RegExp(r'[^\x00-\x7F]');
  static final RegExp _additiveCodeHint = RegExp(
    r'\b(?:e|ins)\s*\d{3,4}[a-z]?\b',
    caseSensitive: false,
  );

  /// Detects severely garbled OCR lines (foil glare, curved banner logos) that
  /// have abnormal symbol/non-ASCII clutter and no real additive code.
  static bool isGarbledOcrNoise(String text) {
    final trimmed = text.trim();
    if (trimmed.length < 6 || _additiveCodeHint.hasMatch(trimmed)) return false;
    final weirdPunct = _garbledNoiseChars.allMatches(trimmed).length;
    final nonAscii = _nonAsciiChar.allMatches(trimmed).length;
    if (weirdPunct >= 1 && !trimmed.contains(',')) return true;
    if (nonAscii >= 2 && !trimmed.contains(',')) return true;
    return false;
  }
  static final RegExp _hardAllergenGuard = RegExp(
    r'^(?:allergen\s+(?:info(?:rmation)?|advice|warning|statement)|allergy\s+warning|may\s+contain\b)',
    caseSensitive: false,
  );
  static final RegExp _hardNegationClaimGuard = RegExp(
    r'\b(?:no\s+added\s+sugars?|sugar[\s\-]?free|paraben[\s\-]?free|sulfate[\s\-]?free|sulphate[\s\-]?free|gluten[\s\-]?free|dairy[\s\-]?free|free\s+from\s+(?:sls|sles|parabens?|sulfates?|sulphates?))\b',
    caseSensitive: false,
  );

  @override
  bool get isModelReady => _isReady;

  Future<void> ensureLoaded() async {
    if (_attemptedLoad || _isDisposed) return;
    _attemptedLoad = true;

    try {
      final metaRaw = await rootBundle.loadString(metadataAssetPath);
      final meta = jsonDecode(metaRaw) as Map<String, dynamic>;

      _labels = (meta['labels'] as List<dynamic>? ?? _labels)
          .map((e) => e.toString())
          .toList(growable: false);
      _vectorizer = LineVectorizer(
        hashDim: (meta['hash_dim'] as num?)?.toInt() ?? 2048,
        ngramSizes: (meta['ngram_sizes'] as List<dynamic>? ?? const [3, 4])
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
      debugPrint('PureCheck line classifier unavailable (regex fallback): $e');
    }
  }

  @override
  Future<LineClassification> classifyLine({
    required String text,
    double yCenter = 0.5,
    double height = 0.04,
    double width = 0.6,
    double left = 0.05,
  }) async {
    await ensureLoaded();

    final interpreter = _interpreter;
    if (!_isReady || interpreter == null || _isDisposed) {
      return LineClassification.unavailable;
    }

    try {
      final features = _vectorizer.vectorize(
        text,
        yCenter: yCenter,
        height: height,
        width: width,
        left: left,
      );
      final input = [features];
      final output = [List<double>.filled(_labels.length, 0.0)];
      interpreter.run(input, output);
      return fromProbs(probs: output.first, labels: _labels);
    } catch (e) {
      debugPrint('PureCheck line classifier inference error: $e');
      return LineClassification.unavailable;
    }
  }

  /// Pure helper translating softmax output probabilities into a [LineClassification].
  static LineClassification fromProbs({
    required List<double> probs,
    required List<String> labels,
  }) {
    if (probs.isEmpty || probs.length != labels.length) {
      return LineClassification.unavailable;
    }

    int bestIdx = 0;
    double bestProb = probs[0];
    for (int i = 1; i < probs.length; i++) {
      if (probs[i] > bestProb) {
        bestProb = probs[i];
        bestIdx = i;
      }
    }

    return LineClassification(
      label: OcrLineClass.fromWireName(labels[bestIdx]),
      confidence: bestProb.clamp(0.0, 1.0),
      isModelAvailable: true,
    );
  }

  /// Deterministic sequence smoother applied over top-to-bottom OCR lines:
  /// - Applies high-confidence safety-net regex overrides for FSSAI/MRP/dates,
  ///   explicit allergen notices, and "Free-From / No Added Sugar" claims.
  /// - Keeps low-confidence ambiguous lines (`confidence < minConfidence`) ONLY
  ///   when immediately adjacent to an `ingredientHeader`/`ingredientBody` line,
  ///   dropping them elsewhere.
  /// - Promotes a weak middle line sandwiched between two confident ingredient
  ///   lines to `ingredientBody` (handles wrapped lines like `"Salt."` or `"Water"`).
  static List<LineClassification> smoothSequence({
    required List<String> texts,
    required List<LineClassification> raw,
    double minConfidence = 0.55,
  }) {
    final n = math.min(texts.length, raw.length);
    if (n == 0) return const [];

    final result = List<LineClassification>.generate(n, (i) {
      final text = texts[i].trim();
      final pred = raw[i];
      if (!pred.isModelAvailable) return pred;

      // Safety-net guardrails for unambiguous non-ingredient / allergen patterns.
      if (_hardAllergenGuard.hasMatch(text)) {
        return const LineClassification(
          label: OcrLineClass.allergenNotice,
          confidence: 0.99,
        );
      }
      if (_hardNoiseGuard.hasMatch(text) || isGarbledOcrNoise(text)) {
        return const LineClassification(
          label: OcrLineClass.directionsNoise,
          confidence: 0.99,
        );
      }
      if (_hardBodyClauseGuard.hasMatch(text)) {
        return const LineClassification(
          label: OcrLineClass.ingredientBody,
          confidence: 0.96,
        );
      }
      if (_hardNegationClaimGuard.hasMatch(text) && !text.contains(',')) {
        return const LineClassification(
          label: OcrLineClass.marketingClaim,
          confidence: 0.95,
        );
      }
      return pred;
    });

    // Context pass: promote ambiguous/low-confidence lines adjacent to or
    // sandwiched between confident ingredient lines; drop isolated uncertain lines.
    final smoothed = List<LineClassification>.from(result);
    for (int i = 0; i < n; i++) {
      final cur = result[i];
      if (!cur.isModelAvailable) continue;

      final prevIsIng = i > 0 && result[i - 1].label.isIngredientLine;
      final nextIsIng = i + 1 < n && result[i + 1].label.isIngredientLine;
      final prevStrongIng = prevIsIng && result[i - 1].confidence >= minConfidence;
      final nextStrongIng = nextIsIng && result[i + 1].confidence >= minConfidence;

      // Never allow confident marketing claims, nutrition, or noise into the list.
      if (cur.label == OcrLineClass.marketingClaim ||
          cur.label == OcrLineClass.nutrition ||
          cur.label == OcrLineClass.directionsNoise) {
        final prevIsHeader = i > 0 &&
            result[i - 1].label == OcrLineClass.ingredientHeader &&
            result[i - 1].confidence >= minConfidence;
        final isLowConfAfterHeader = prevIsHeader &&
            cur.label == OcrLineClass.nutrition &&
            cur.confidence < minConfidence &&
            !_nutritionUnitGuard.hasMatch(texts[i]);
        if (cur.confidence < minConfidence &&
            ((prevStrongIng && nextStrongIng) || isLowConfAfterHeader)) {
          smoothed[i] = cur.copyWith(label: OcrLineClass.ingredientBody);
        }
        continue;
      }

      // Conservative fallback approved by design:
      // Low-confidence ingredient predictions stay ONLY if adjacent to an
      // ingredient header/body; isolated uncertain lines are dropped as noise.
      if (cur.label.isIngredientLine && cur.confidence < minConfidence) {
        if (!prevIsIng && !nextIsIng) {
          smoothed[i] = cur.copyWith(label: OcrLineClass.directionsNoise);
        }
      }
    }

    return smoothed;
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
