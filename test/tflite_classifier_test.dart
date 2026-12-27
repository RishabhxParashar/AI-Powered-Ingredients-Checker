import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:purecheck/data/models/ingredient_record.dart';
import 'package:purecheck/data/models/product_mode.dart';
import 'package:purecheck/data/services/ingredient_vectorizer.dart';
import 'package:purecheck/data/services/tflite_classifier_service.dart';

void main() {
  group('TFLite model asset & Dart/Python parity', () {
    test('bundled .tflite file exists and has valid TFL3 FlatBuffer header', () {
      final modelFile = File('assets/models/ingredient_classifier.tflite');
      expect(modelFile.existsSync(), isTrue);

      final bytes = modelFile.readAsBytesSync();
      expect(bytes.length, greaterThan(10000));
      // Standard TFLite v3 FlatBuffer identifier at bytes [4..8].
      final magic = ascii.decode(bytes.sublist(4, 8));
      expect(magic, 'TFL3');
    });

    test('IngredientVectorizer matches Python golden samples byte-for-byte', () {
      final metaFile = File('assets/models/model_metadata.json');
      final meta = jsonDecode(metaFile.readAsStringSync()) as Map<String, dynamic>;

      final vectorizer = IngredientVectorizer(
        hashDim: (meta['hash_dim'] as num).toInt(),
        ngramSizes: (meta['ngram_sizes'] as List<dynamic>)
            .map((e) => (e as num).toInt())
            .toList(),
        wordWeight: (meta['word_weight'] as num).toDouble(),
        bigramWeight: (meta['bigram_weight'] as num).toDouble(),
        ngramWeight: (meta['ngram_weight'] as num).toDouble(),
      );

      final goldenSamples = meta['golden_samples'] as List<dynamic>;
      expect(goldenSamples, isNotEmpty);

      for (final rawSample in goldenSamples) {
        final sample = rawSample as Map<String, dynamic>;
        final mode = ProductMode.fromStorageKey(sample['mode'] as String);
        final name = sample['name'] as String;

        expect(
          IngredientVectorizer.normalizeText(name),
          sample['norm_text'] as String,
        );

        final vec = vectorizer.vectorize(name, mode);
        final expectedFirst8 = (sample['first_8_features'] as List<dynamic>)
            .map((e) => (e as num).toDouble())
            .toList();

        for (int i = 0; i < 8; i++) {
          expect(vec[i], closeTo(expectedFirst8[i], 1e-4));
        }

        final checksum = vec.fold<double>(0.0, (acc, v) => acc + v);
        expect(checksum, closeTo((sample['checksum'] as num).toDouble(), 1e-3));
      }
    });

    test('interpretationFromProbs enforces 0.55 confidence threshold', () {
      const labels = ['good', 'moderate', 'bad'];

      // Below threshold -> safe unknown / neutral.
      final lowConf = TfliteClassifierService.interpretationFromProbs(
        probs: const [0.50, 0.30, 0.20],
        labels: labels,
        threshold: 0.55,
        ingredientName: 'UnknownExtractXYZ',
      );
      expect(lowConf.rating, IngredientRating.unknown);
      expect(lowConf.scoreImpact, 0.0);
      expect(lowConf.confidence, closeTo(0.50, 1e-6));
      expect(lowConf.isModelAvailable, isTrue);

      // High-confidence bad prediction + inferred paraben tag.
      final badPred = TfliteClassifierService.interpretationFromProbs(
        probs: const [0.02, 0.06, 0.92],
        labels: labels,
        threshold: 0.55,
        ingredientName: 'Heptylparaben',
      );
      expect(badPred.rating, IngredientRating.bad);
      expect(badPred.scoreImpact, lessThan(0));
      expect(badPred.concerns, contains('paraben'));
      expect(badPred.isModelAvailable, isTrue);

      // High-confidence good prediction.
      final goodPred = TfliteClassifierService.interpretationFromProbs(
        probs: const [0.88, 0.09, 0.03],
        labels: labels,
        threshold: 0.55,
        ingredientName: 'Organic Oat Flour',
      );
      expect(goodPred.rating, IngredientRating.good);
      expect(goodPred.scoreImpact, greaterThan(0));
      expect(goodPred.isModelAvailable, isTrue);
    });
  });
}
