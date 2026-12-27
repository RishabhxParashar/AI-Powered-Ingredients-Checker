import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:purecheck/data/services/ingredient_parser.dart';
import 'package:purecheck/data/services/mlkit_ocr_service.dart';

void main() {
  group('IngredientParser', () {
    test('extracts food ingredient block and trims nutrition/allergen sections',
        () {
      const noisyOcr = '''
      CRUNCHY CHIPS
      Ingredients: Potatoes (62%), Vegetable Oil (Palm Oil, Soybean Oil),
      So-
      dium Chloride*, Maltodextrin;; Sugar,, Paprika Extract™.
      Nutrition Facts: Energy 530 kcal, Total Fat 32g.
      May contain milk and soy.
      ''';

      final result = IngredientParser.parse(noisyOcr);

      expect(result.foundHeader, isTrue);
      expect(
        result.ingredients,
        [
          'Potatoes (62%)',
          'Vegetable Oil (Palm Oil, Soybean Oil)',
          'Sodium Chloride',
          'Maltodextrin',
          'Sugar',
          'Paprika Extract',
        ],
      );
    });

    test('parses cosmetic Composition / INCI block with decimals and brackets',
        () {
      const cosmeticOcr = '''
      Daily Gentle Serum
      Composition: Aqua (Water), Niacinamide 10.0%, Glycerin•,
      Sodium Hyaluronate, Phenoxyethanol, CI 77891 (Titanium Dioxide).
      Directions: Apply 2 drops morning and night.
      For external use only.
      ''';

      final result = IngredientParser.parse(cosmeticOcr);

      expect(result.foundHeader, isTrue);
      expect(
        result.ingredients,
        [
          'Aqua (Water)',
          'Niacinamide 10.0%',
          'Glycerin',
          'Sodium Hyaluronate',
          'Phenoxyethanol',
          'CI 77891 (Titanium Dioxide)',
        ],
      );
    });

    test('handles missing header gracefully and flags foundHeader as false',
        () {
      const rawText = 'Water, Citric Acid, Less than 2% of Sodium Benzoate, Sugar';

      final result = IngredientParser.parse(rawText);

      expect(result.foundHeader, isFalse);
      expect(
        result.ingredients,
        ['Water', 'Citric Acid', 'Sodium Benzoate', 'Sugar'],
      );
    });

    test('parseEditedText handles user quick typo fixes and deduplicates', () {
      const edited = 'Water, Glycerin, Niacinamide, water, Tocopherol (Vitamin E)';

      final items = IngredientParser.parseEditedText(edited);

      expect(
        items,
        ['Water', 'Glycerin', 'Niacinamide', 'Tocopherol (Vitamin E)'],
      );
    });

    test('handles noisy real-world biscuit OCR with fuzzy mgredients header',
        () {
      const realWorldNoisyOcr =
          'JSSaL k Na: 1001S02004287 OTHER \$223) 05.10.26 /0404.27A (2),11:3 J526/NA four (Atta) 5695%, mgredients: Whet pgar Eoie vegezble oil Palm Ojl LOT No.: tent';

      final result = IngredientParser.parse(realWorldNoisyOcr);

      expect(result.foundHeader, isTrue);
      expect(
        result.ingredients,
        ['Wheat', 'Sugar', 'Edible Vegetable Oil', 'Palm Oil'],
      );
    });

    test('isLikelyNoiseToken rejects license numbers, dates, prices & serving info',
        () {
      expect(
        IngredientParser.isLikelyNoiseToken('JSSaL k Na: 1001S02004287 OTHER \$223)'),
        isTrue,
      );
      expect(IngredientParser.isLikelyNoiseToken('11:3 J526/NA'), isTrue);
      expect(IngredientParser.isLikelyNoiseToken('05.10.26'), isTrue);
      expect(IngredientParser.isLikelyNoiseToken('Serving Size: 15g'), isTrue);
      expect(IngredientParser.isLikelyNoiseToken('Whole Wheat Flour'), isFalse);
      expect(IngredientParser.isLikelyNoiseToken('Palm Oil'), isFalse);
    });

    test('extracts allergen disclosure notice separately', () {
      const label = '''
      Ingredients: Wheat Flour, Sugar, Palm Oil.
      Allergen Information: Contains Wheat, Milk, Soy, Cashew Nuts.
      Store in a cool and dry place.
      ''';

      final result = IngredientParser.parse(label);

      expect(result.foundHeader, isTrue);
      expect(result.allergenNotice, 'Contains Wheat, Milk, Soy, Cashew Nuts');
    });

    test('MlKitOcrService.orderLinesColumnAware separates 2-column backs', () {
      const lines = [
        PositionedOcrLine(
          text: 'Ingredients: Wheat Flour,',
          box: Rect.fromLTWH(10, 100, 140, 20),
        ),
        PositionedOcrLine(
          text: 'Nutrition Facts',
          box: Rect.fromLTWH(220, 100, 130, 20),
        ),
        PositionedOcrLine(
          text: 'Sugar, Palm Oil.',
          box: Rect.fromLTWH(10, 128, 130, 20),
        ),
        PositionedOcrLine(
          text: 'Serving Size: 15g',
          box: Rect.fromLTWH(220, 128, 130, 20),
        ),
      ];

      final ordered = MlKitOcrService.orderLinesColumnAware(lines);
      expect(ordered, [
        'Ingredients: Wheat Flour,',
        'Sugar, Palm Oil.',
        'Nutrition Facts',
        'Serving Size: 15g',
      ]);
    });

    test('MlKitOcrService.extractIngredientRegion keeps only ingredient column & allergen line',
        () {
      const lines = [
        PositionedOcrLine(
          text: 'FSSAI Lic. No. 1001502004287',
          box: Rect.fromLTWH(10, 20, 240, 20),
        ),
        PositionedOcrLine(
          text: 'Ingredients: Wheat Flour,',
          box: Rect.fromLTWH(10, 100, 145, 20),
        ),
        PositionedOcrLine(
          text: 'Nutrition Information',
          box: Rect.fromLTWH(220, 100, 140, 20),
        ),
        PositionedOcrLine(
          text: 'Sugar, Palm Oil, Salt.',
          box: Rect.fromLTWH(10, 128, 135, 20),
        ),
        PositionedOcrLine(
          text: 'Serving Size: 15g',
          box: Rect.fromLTWH(220, 128, 130, 20),
        ),
        PositionedOcrLine(
          text: 'Allergen Information: Contains Wheat.',
          box: Rect.fromLTWH(10, 160, 155, 20),
        ),
        PositionedOcrLine(
          text: 'Store in a cool and dry place.',
          box: Rect.fromLTWH(10, 195, 165, 20),
        ),
      ];

      final region = MlKitOcrService.extractIngredientRegion(lines);
      expect(region.roiBox, isNotNull);
      expect(region.lines, [
        'Ingredients: Wheat Flour,',
        'Sugar, Palm Oil, Salt.',
        'Allergen Information: Contains Wheat.',
      ]);
    });

    test('MlKitOcrService.chooseBestCandidate picks clean enhanced pass over noisy pass',
        () {
      const noisyPass = OcrCandidate(
        sourcePath: 'orig.jpg',
        extractedText: 'JSSaL 1001502004287 \$223 @#% 05.10.26',
        roiBox: null,
      );
      const enhancedPass = OcrCandidate(
        sourcePath: 'enh.jpg',
        extractedText:
            'Ingredients: Whole Wheat Flour, Sugar, Palm Oil, Cashew Nuts, Salt.',
        roiBox: null,
      );

      final winner = MlKitOcrService.chooseBestCandidate([noisyPass, enhancedPass]);
      expect(winner?.sourcePath, 'enh.jpg');
    });

    test('isLikelyNoiseToken rejects nutrition values & marketing clutter', () {
      expect(IngredientParser.isLikelyNoiseToken('Energy 512 kcal'), isTrue);
      expect(IngredientParser.isLikelyNoiseToken('Sodium 320mg'), isTrue);
      expect(IngredientParser.isLikelyNoiseToken('Total Fat 24g'), isTrue);
      expect(IngredientParser.isLikelyNoiseToken('100% Vegetarian'), isTrue);
      expect(IngredientParser.isLikelyNoiseToken('www.example.com'), isTrue);
      expect(IngredientParser.isLikelyNoiseToken('INS 503(ii)'), isFalse);
      expect(IngredientParser.isLikelyNoiseToken('Whole Wheat Flour'), isFalse);
    });

    test('deduplicates percentage and punctuation variants while keeping display text',
        () {
      const raw = 'Palm Oil (20%), Sugar, Palm Oil, sugar 5%, Salt';
      final items = IngredientParser.splitAndNormalize(raw);

      expect(items, ['Palm Oil (20%)', 'Sugar', 'Salt']);
    });
  });
}
