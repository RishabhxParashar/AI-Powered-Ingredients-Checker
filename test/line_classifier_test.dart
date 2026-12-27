import 'dart:convert';
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';

import 'package:purecheck/data/services/line_vectorizer.dart';
import 'package:purecheck/data/services/mlkit_ocr_service.dart';
import 'package:purecheck/data/services/tflite_line_classifier_service.dart';

void main() {
  group('Line classifier model asset & Dart/Python parity', () {
    test('bundled line_classifier.tflite exists with valid TFL3 header', () {
      final modelFile = File('assets/models/line_classifier.tflite');
      expect(modelFile.existsSync(), isTrue);

      final bytes = modelFile.readAsBytesSync();
      expect(bytes.length, greaterThan(10000));
      final magic = ascii.decode(bytes.sublist(4, 8));
      expect(magic, 'TFL3');
    });

    test('LineVectorizer matches Python golden samples byte-for-byte', () {
      final metaFile = File('assets/models/line_classifier_metadata.json');
      final meta = jsonDecode(metaFile.readAsStringSync()) as Map<String, dynamic>;

      final hashDim = (meta['hash_dim'] as num).toInt();
      final vectorizer = LineVectorizer(
        hashDim: hashDim,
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
        final text = sample['text'] as String;

        expect(
          LineVectorizer.normalizeText(text),
          sample['norm_text'] as String,
        );

        final vec = vectorizer.vectorize(
          text,
          yCenter: (sample['y_center'] as num).toDouble(),
          height: (sample['height'] as num).toDouble(),
          width: (sample['width'] as num).toDouble(),
          left: (sample['left'] as num).toDouble(),
        );

        expect(vec.length, (meta['input_dim'] as num).toInt());

        final expectedFirst8 = (sample['first_8_features'] as List<dynamic>)
            .map((e) => (e as num).toDouble())
            .toList();
        for (int i = 0; i < 8; i++) {
          expect(vec[i], closeTo(expectedFirst8[i], 1e-4));
        }

        final expectedStruct =
            (sample['structural_features'] as List<dynamic>)
                .map((e) => (e as num).toDouble())
                .toList();
        for (int i = 0; i < expectedStruct.length; i++) {
          expect(vec[hashDim + i], closeTo(expectedStruct[i], 1e-4));
        }

        final checksum = vec.fold<double>(0.0, (acc, v) => acc + v);
        expect(checksum, closeTo((sample['checksum'] as num).toDouble(), 1e-3));
      }
    });

    test('smoothSequence enforces guardrails, keeps adjacent uncertain lines, and drops isolated ones',
        () {
      final texts = [
        'No Added Sugar • Paraben-Free',
        'Ingredients:',
        'Salt.',
        'Wheat Flour, Sugar, Palm Oil.',
        'Allergen Information: Contains Wheat.',
        'FSSAI Lic. No. 1001502004287',
        'Unrelated blurb',
      ];
      final raw = [
        // Pretend model mistakenly called claim an ingredient_body.
        const LineClassification(label: OcrLineClass.ingredientBody, confidence: 0.60),
        const LineClassification(label: OcrLineClass.ingredientHeader, confidence: 0.98),
        // Low-confidence middle line sandwiched between header & body -> kept!
        const LineClassification(label: OcrLineClass.directionsNoise, confidence: 0.40),
        const LineClassification(label: OcrLineClass.ingredientBody, confidence: 0.96),
        // Pretend model misread allergen line -> guardrail restores allergenNotice.
        const LineClassification(label: OcrLineClass.ingredientBody, confidence: 0.50),
        // Pretend model misread FSSAI line -> guardrail restores directionsNoise.
        const LineClassification(label: OcrLineClass.ingredientBody, confidence: 0.80),
        // Isolated low-confidence ingredient prediction -> dropped as directionsNoise!
        const LineClassification(label: OcrLineClass.ingredientBody, confidence: 0.42),
      ];

      final smoothed = TfliteLineClassifierService.smoothSequence(
        texts: texts,
        raw: raw,
      );

      expect(smoothed[0].label, OcrLineClass.marketingClaim);
      expect(smoothed[1].label, OcrLineClass.ingredientHeader);
      expect(smoothed[2].label, OcrLineClass.ingredientBody);
      expect(smoothed[3].label, OcrLineClass.ingredientBody);
      expect(smoothed[4].label, OcrLineClass.allergenNotice);
      expect(smoothed[5].label, OcrLineClass.directionsNoise);
      expect(smoothed[6].label, OcrLineClass.directionsNoise);
    });

    test('filterRegionFromClassifications keeps only ingredients and allergen notices',
        () {
      const lines = [
        PositionedOcrLine(
          text: 'No Added Sugar',
          box: Rect.fromLTWH(10, 10, 140, 22),
        ),
        PositionedOcrLine(
          text: 'Wheat Flour, Palm Oil,',
          box: Rect.fromLTWH(10, 50, 220, 20),
        ),
        PositionedOcrLine(
          text: 'Energy 512 kcal',
          box: Rect.fromLTWH(250, 50, 130, 20),
        ),
        PositionedOcrLine(
          text: 'Contains Wheat.',
          box: Rect.fromLTWH(10, 80, 150, 20),
        ),
      ];
      const classifications = [
        LineClassification(label: OcrLineClass.marketingClaim, confidence: 0.99),
        LineClassification(label: OcrLineClass.ingredientBody, confidence: 0.97),
        LineClassification(label: OcrLineClass.nutrition, confidence: 0.99),
        LineClassification(label: OcrLineClass.allergenNotice, confidence: 0.95),
      ];

      final region = MlKitOcrService.filterRegionFromClassifications(
        lines,
        classifications,
      );
      expect(region, isNotNull);
      expect(region!.lines, ['Wheat Flour, Palm Oil,', 'Contains Wheat.']);
      expect(region.roiBox, isNotNull);
    });

    test('formatOcrLinesCsv emits escaped normalized rows for eval_real_ocr.py',
        () {
      const lines = [
        PositionedOcrLine(
          text: 'Ingredients: Oats, "Honey"',
          box: Rect.fromLTWH(10, 20, 200, 40),
        ),
        PositionedOcrLine(
          text: 'Contains Milk',
          box: Rect.fromLTWH(10, 80, 100, 40),
        ),
      ];

      final csv = MlKitOcrService.formatOcrLinesCsv('biscuit_01', lines);
      final rows = csv.trim().split('\n');
      expect(rows.length, 3);
      expect(rows[0], 'sample_id,text,label,y_center,height,width,left');
      expect(
        rows[1],
        '"biscuit_01","Ingredients: Oats, ""Honey""",,0.2000,0.4000,1.0000,0.0000',
      );
      expect(
        rows[2],
        '"biscuit_01","Contains Milk",,0.8000,0.4000,0.5000,0.0000',
      );
    });

    test('smoothSequence rejects garbled/legal noise and keeps ingredient functional clauses',
        () {
      final texts = [
        "BrandLogo'X1sCårr4\\",
        'Manufacturing unit address:',
        'Ingredients: Oats,',
        'Added to Preserve Freshness.',
        'Rk:e Bran Salt (1',
        'Energy 512 kcal',
        'Whole Oats, INS 503',
      ];
      final raw = [
        const LineClassification(label: OcrLineClass.ingredientBody, confidence: 0.94),
        const LineClassification(label: OcrLineClass.ingredientBody, confidence: 0.87),
        const LineClassification(label: OcrLineClass.ingredientHeader, confidence: 0.99),
        const LineClassification(label: OcrLineClass.marketingClaim, confidence: 0.99),
        const LineClassification(label: OcrLineClass.nutrition, confidence: 0.47),
        const LineClassification(label: OcrLineClass.nutrition, confidence: 0.45),
        const LineClassification(label: OcrLineClass.ingredientBody, confidence: 0.92),
      ];

      final smoothed = TfliteLineClassifierService.smoothSequence(
        texts: texts,
        raw: raw,
      );

      expect(smoothed[0].label, OcrLineClass.directionsNoise);
      expect(smoothed[1].label, OcrLineClass.directionsNoise);
      expect(smoothed[2].label, OcrLineClass.ingredientHeader);
      expect(smoothed[3].label, OcrLineClass.ingredientBody);
      // Wait: index 4 follows index 3 (body), not header -> check direct header follow below.
      expect(smoothed[5].label, OcrLineClass.nutrition);
      expect(smoothed[6].label, OcrLineClass.ingredientBody);

      // Low-confidence nutrition hallucination right after header (no kcal/g/mg) -> recovered.
      final headerFollow = TfliteLineClassifierService.smoothSequence(
        texts: const ['INGREDIENTS: Potato.', 'Rk:e Bran Salt (1'],
        raw: const [
          LineClassification(label: OcrLineClass.ingredientHeader, confidence: 0.99),
          LineClassification(label: OcrLineClass.nutrition, confidence: 0.47),
        ],
      );
      expect(headerFollow[1].label, OcrLineClass.ingredientBody);
    });
  });
}
