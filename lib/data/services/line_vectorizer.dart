import 'dart:convert';
import 'dart:math' as math;

/// Pure-Dart feature vectorizer matching `ml_training/train_line_classifier.py`
/// byte-for-byte for classifying ML Kit OCR lines (ingredients vs non-ingredients).
///
/// Output vector length: `hashDim + 16` (`2064` floats by default):
/// - `[0..hashDim-1]`     L2-normalized FNV-1a 32-bit signed feature hash
///                        (word unigrams, word bigrams, char 3-4 grams).
/// - `[hashDim..+15]`     16 dense structural & bounding-box layout features in `[0, 1]`.
class LineVectorizer {
  const LineVectorizer({
    this.hashDim = 2048,
    this.ngramSizes = const [3, 4],
    this.wordWeight = 1.5,
    this.bigramWeight = 1.2,
    this.ngramWeight = 1.0,
  });

  static const int structuralDim = 16;

  final int hashDim;
  final List<int> ngramSizes;
  final double wordWeight;
  final double bigramWeight;
  final double ngramWeight;

  int get inputDim => hashDim + structuralDim;

  static final RegExp _nutritionUnitRe = RegExp(
    r'\b\d+(?:\.\d+)?\s*(?:kcal|kj|mg|mcg|g)\b',
    caseSensitive: false,
  );
  static final RegExp _negationClaimRe = RegExp(
    r'\b(?:no\s+added|free\s+from|zero|without|'
    r'paraben[\s\-]?free|sulfate[\s\-]?free|sulphate[\s\-]?free|'
    r'sugar[\s\-]?free|gluten[\s\-]?free|dairy[\s\-]?free|'
    r'chemical[\s\-]?free|alcohol[\s\-]?free|silicone[\s\-]?free|'
    r'non[\s\-]?gmo|cruelty[\s\-]?free|100%\s*natural)\b',
    caseSensitive: false,
  );
  static final RegExp _chemCodeRe = RegExp(
    r'\b(?:e\s*\d{3,4}[a-z]?|ins\s*\d{3,4}[a-z]?|ci\s*\d{5}|peg[\s\-]?\d+)\b|'
    r'(?:paraben|sulfate|sulphate|benzoate|sorbate|citrate|glycol|glycerin|'
    r'niacinamide|hyaluronate|tocopherol|dimethicone)\b',
    caseSensitive: false,
  );
  static final RegExp _currencyDateRe = RegExp(
    r'[\$₹€£]|\b\d{1,2}[./\-]\d{1,2}[./\-]\d{2,4}\b|\b(?:mrp|fssai|jssal|rs\.?|inr)\b',
    caseSensitive: false,
  );
  static final RegExp _noiseCharRe = RegExp(r'[^A-Za-z0-9\s,.;:()%&\-/]');

  /// Normalizes a raw OCR line identically to Python `normalize_line_text`.
  static String normalizeText(String raw) {
    var text = raw.toLowerCase().trim();
    text = text.replaceAll(RegExp(r'[^a-z0-9\s]'), ' ');
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return text;
  }

  /// Unsigned 32-bit FNV-1a hash matching Python's `fnv1a_32`.
  static int fnv1a32(String input) {
    int hash = 0x811C9DC5;
    final bytes = utf8.encode(input);
    for (final b in bytes) {
      hash = ((hash ^ b) * 0x01000193) & 0xFFFFFFFF;
    }
    return hash;
  }

  void _addHashedFeature(List<double> vec, String token, double weight) {
    final h = fnv1a32(token);
    final idx = h % hashDim;
    final sign = ((h >> 31) & 1) == 0 ? 1.0 : -1.0;
    vec[idx] += sign * weight;
  }

  static double _clamp01(double value) {
    if (value < 0.0) return 0.0;
    if (value > 1.0) return 1.0;
    return value;
  }

  /// Produces a fixed-length `float32`-compatible list of size `hashDim + 16`.
  List<double> vectorize(
    String raw, {
    double yCenter = 0.5,
    double height = 0.04,
    double width = 0.6,
    double left = 0.05,
  }) {
    final vec = List<double>.filled(inputDim, 0.0);
    final text = normalizeText(raw);

    if (text.isNotEmpty) {
      final words = text.split(' ');
      for (final word in words) {
        if (word.isNotEmpty) {
          _addHashedFeature(vec, 'w:$word', wordWeight);
        }
      }
      for (int i = 0; i < words.length - 1; i++) {
        _addHashedFeature(vec, 'b:${words[i]} ${words[i + 1]}', bigramWeight);
      }

      final padded = '<$text>';
      for (final n in ngramSizes) {
        if (padded.length >= n) {
          for (int i = 0; i <= padded.length - n; i++) {
            _addHashedFeature(vec, padded.substring(i, i + n), ngramWeight);
          }
        }
      }

      double sumSq = 0.0;
      for (int i = 0; i < hashDim; i++) {
        sumSq += vec[i] * vec[i];
      }
      final norm = math.sqrt(sumSq);
      if (norm > 0.0) {
        for (int i = 0; i < hashDim; i++) {
          vec[i] /= norm;
        }
      }
    }

    final length = raw.length;
    final denom = math.max(length, 1).toDouble();
    int alphaCount = 0;
    int upperCount = 0;
    int digitCount = 0;
    int commaCount = 0;
    int openBracketCount = 0;
    bool hasColon = false;
    bool hasPercent = false;

    for (int i = 0; i < length; i++) {
      final code = raw.codeUnitAt(i);
      if (code >= 65 && code <= 90) {
        alphaCount++;
        upperCount++;
      } else if (code >= 97 && code <= 122) {
        alphaCount++;
      } else if (code >= 48 && code <= 57) {
        digitCount++;
      } else if (code == 44) {
        commaCount++;
      } else if (code == 58) {
        hasColon = true;
      } else if (code == 40 || code == 91) {
        openBracketCount++;
      } else if (code == 37) {
        hasPercent = true;
      }
    }

    final noiseCount = _noiseCharRe.allMatches(raw).length;

    vec[hashDim + 0] = math.min(commaCount / 6.0, 1.0);
    vec[hashDim + 1] = hasColon ? 1.0 : 0.0;
    vec[hashDim + 2] = math.min(openBracketCount / 3.0, 1.0);
    vec[hashDim + 3] = hasPercent ? 1.0 : 0.0;
    vec[hashDim + 4] = digitCount / denom;
    vec[hashDim + 5] = alphaCount > 0 ? upperCount / alphaCount.toDouble() : 0.0;
    vec[hashDim + 6] = noiseCount / denom;
    vec[hashDim + 7] = math.min(length / 80.0, 1.0);
    vec[hashDim + 8] = _nutritionUnitRe.hasMatch(raw) ? 1.0 : 0.0;
    vec[hashDim + 9] = _negationClaimRe.hasMatch(raw) ? 1.0 : 0.0;
    vec[hashDim + 10] = _chemCodeRe.hasMatch(raw) ? 1.0 : 0.0;
    vec[hashDim + 11] = _currencyDateRe.hasMatch(raw) ? 1.0 : 0.0;
    vec[hashDim + 12] = _clamp01(yCenter);
    vec[hashDim + 13] = _clamp01(height);
    vec[hashDim + 14] = _clamp01(width);
    vec[hashDim + 15] = _clamp01(left);

    return vec;
  }
}
