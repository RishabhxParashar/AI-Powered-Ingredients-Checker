import 'dart:convert';
import 'dart:math' as math;

import '../../data/models/product_mode.dart';

/// Pure-Dart feature vectorizer matching `ml_training/train_and_export_tflite.py`
/// byte-for-byte using deterministic FNV-1a 32-bit signed feature hashing.
class IngredientVectorizer {
  const IngredientVectorizer({
    this.hashDim = 2048,
    this.ngramSizes = const [3, 4, 5],
    this.wordWeight = 1.5,
    this.bigramWeight = 1.2,
    this.ngramWeight = 1.0,
  });

  final int hashDim;
  final List<int> ngramSizes;
  final double wordWeight;
  final double bigramWeight;
  final double ngramWeight;

  int get inputDim => hashDim + 1;

  /// Normalizes raw OCR ingredient names identically to Python `normalize_text`.
  static String normalizeText(String raw) {
    var text = raw.toLowerCase().trim();
    text = text.replaceAll(RegExp(r'\(\s*\d+(?:\.\d+)?%\s*\)'), ' ');
    text = text.replaceAll(RegExp(r'\b\d+(?:\.\d+)?%\b'), ' ');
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

  /// Produces a fixed-length `float32`-compatible list of size `hashDim + 1`.
  /// Index `hashDim` encodes product mode (`0.0` food, `1.0` cosmetic).
  List<double> vectorize(String rawName, ProductMode mode) {
    final vec = List<double>.filled(inputDim, 0.0);
    final text = normalizeText(rawName);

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

    vec[hashDim] = mode == ProductMode.cosmetic ? 1.0 : 0.0;
    return vec;
  }
}
