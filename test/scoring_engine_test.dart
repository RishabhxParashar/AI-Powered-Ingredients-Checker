import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:purecheck/core/constants/category_catalog.dart';
import 'package:purecheck/core/widgets/semantic_badge.dart';
import 'package:purecheck/data/database/ingredient_seed_data.dart';
import 'package:purecheck/data/models/accuracy_flag.dart';
import 'package:purecheck/data/models/ingredient_record.dart';
import 'package:purecheck/data/models/parsed_scan_payload.dart';
import 'package:purecheck/data/models/product_mode.dart';
import 'package:purecheck/data/models/scan_analysis_result.dart';
import 'package:purecheck/data/models/scan_request.dart';
import 'package:purecheck/data/services/pipeline_interfaces.dart';
import 'package:purecheck/data/services/scoring_engine.dart';

class _FakeLookupSource implements IngredientLookupSource {
  _FakeLookupSource([this.extraRecords = const []]);

  final List<IngredientRecord> extraRecords;

  @override
  Future<List<IngredientRecord>> getIngredientsByType(ProductMode type) async {
    return [
      ...IngredientSeedData.all,
      ...extraRecords,
    ].where((item) => item.type == type).toList(growable: false);
  }

  @override
  Future<int> getIngredientCount() async =>
      IngredientSeedData.all.length + extraRecords.length;
}

class _FakeHistoryRepository implements LocalHistoryRepository {
  final List<ScanAnalysisResult> saved = [];
  final List<AccuracyFlag> flags = [];

  @override
  Future<int> saveScan(ScanAnalysisResult result) async {
    saved.add(result);
    return saved.length;
  }

  @override
  Future<void> updateProductName(int scanId, String productName) async {}

  @override
  Future<List<ScanAnalysisResult>> fetchAllScans() async => saved;

  @override
  Future<void> deleteScan(int scanId) async {
    saved.removeWhere((item) => item.id == scanId);
  }

  @override
  Future<void> clearAllScans() async => saved.clear();

  @override
  Future<int> saveAccuracyFlag(AccuracyFlag flag) async {
    flags.add(flag);
    return flags.length;
  }
}

class _FakeMlClassifier implements LocalClassifierService {
  @override
  bool get isModelReady => true;

  @override
  Future<ClassifierPrediction> classifyUnknownIngredient({
    required String ingredientName,
    required ScanRequest request,
  }) async {
    return const ClassifierPrediction(
      rating: IngredientRating.moderate,
      scoreImpact: -5,
      confidence: 0.78,
      shortReason: 'Predicted moderate by mock local ML model.',
      concerns: ['additive'],
      isModelAvailable: true,
    );
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  setUpAll(() {
    IngredientSeedData.loadFromJsonString(
      File(IngredientSeedData.assetPath).readAsStringSync(),
    );
  });

  group('ScoringEngine', () {
    late _FakeLookupSource lookup;
    late _FakeHistoryRepository history;
    late ScoringEngine engine;

    setUp(() {
      lookup = _FakeLookupSource();
      history = _FakeHistoryRepository();
      engine = ScoringEngine(
        lookupSource: lookup,
        historyRepository: history,
      );
    });

    test('matches exact aliases (INS 211) and fuzzy OCR typos (Niacinmide)',
        () async {
      final foodPayload = ParsedScanPayload(
        request: ScanRequest(
          mode: ProductMode.food,
          category: CategoryCatalog.findByIdOrDefault(
            ProductMode.food,
            'food_snacks_chips',
          ),
        ),
        rawOcrText: 'Whole Oats, INS 211, Maltodextrine',
        extractedBlock: 'Whole Oats, INS 211, Maltodextrine',
        ingredients: const ['Whole Oats', 'INS 211', 'Maltodextrine'],
        source: ScanSource.camera,
        foundIngredientHeader: true,
      );

      final foodResult = await engine.analyze(foodPayload);
      expect(foodResult.topGoodIngredients.first.displayName, 'Whole Oats');
      expect(
        foodResult.topGoodIngredients.first.matchSource,
        MatchSource.exactDictionary,
      );
      expect(foodResult.topBadIngredients.first.displayName, 'Sodium Benzoate');
      expect(foodResult.moderateIngredients.first.displayName, 'Maltodextrin');
      expect(
        foodResult.moderateIngredients.first.matchSource,
        MatchSource.fuzzyDictionary,
      );
      expect(history.saved.length, 1);
      expect(foodResult.id, 1);

      final cosmeticPayload = ParsedScanPayload(
        request: ScanRequest(
          mode: ProductMode.cosmetic,
          category: CategoryCatalog.findByIdOrDefault(
            ProductMode.cosmetic,
            'cosmetic_skincare_serums',
          ),
        ),
        rawOcrText: 'Aqua (Water), Niacinmide, Ceramides, MysteryExtractX',
        extractedBlock: 'Aqua (Water), Niacinmide, Ceramides, MysteryExtractX',
        ingredients: const [
          'Aqua (Water)',
          'Niacinmide',
          'Ceramides',
          'MysteryExtractX',
        ],
        source: ScanSource.gallery,
        foundIngredientHeader: true,
      );

      final cosmeticResult = await engine.analyze(cosmeticPayload);
      expect(
        cosmeticResult.allIngredients
            .firstWhere((i) => i.originalText == 'Niacinmide')
            .displayName,
        'Niacinamide',
      );
      expect(cosmeticResult.unknownIngredients.length, 1);
      expect(
        cosmeticResult.unknownIngredients.first.matchSource,
        MatchSource.fallbackUnknown,
      );
      expect(cosmeticResult.unknownIngredients.first.confidence, 0.0);
    });

    test('applies steeper penalties in Baby Food vs Sauces & Serums vs Body Care',
        () async {
      final babyFood = await engine.analyze(
        ParsedScanPayload(
          request: ScanRequest(
            mode: ProductMode.food,
            category: CategoryCatalog.findByIdOrDefault(
              ProductMode.food,
              'food_baby_food',
            ),
          ),
          rawOcrText: 'Sugar, Sodium Benzoate',
          extractedBlock: 'Sugar, Sodium Benzoate',
          ingredients: const ['Sugar', 'Sodium Benzoate'],
          source: ScanSource.camera,
          foundIngredientHeader: true,
        ),
      );

      final sauce = await engine.analyze(
        ParsedScanPayload(
          request: ScanRequest(
            mode: ProductMode.food,
            category: CategoryCatalog.findByIdOrDefault(
              ProductMode.food,
              'food_sauces_condiments',
            ),
          ),
          rawOcrText: 'Sugar, Sodium Benzoate',
          extractedBlock: 'Sugar, Sodium Benzoate',
          ingredients: const ['Sugar', 'Sodium Benzoate'],
          source: ScanSource.camera,
          foundIngredientHeader: true,
        ),
      );

      expect(babyFood.safetyScore, lessThan(sauce.safetyScore));
      expect(babyFood.verdict, SafetyLevel.avoid);
      expect(babyFood.grade, 'E');

      final serum = await engine.analyze(
        ParsedScanPayload(
          request: ScanRequest(
            mode: ProductMode.cosmetic,
            category: CategoryCatalog.findByIdOrDefault(
              ProductMode.cosmetic,
              'cosmetic_skincare_serums',
            ),
          ),
          rawOcrText: 'Fragrance, Alcohol Denat.',
          extractedBlock: 'Fragrance, Alcohol Denat.',
          ingredients: const ['Fragrance', 'Alcohol Denat.'],
          source: ScanSource.camera,
          foundIngredientHeader: true,
        ),
      );

      final bodyCare = await engine.analyze(
        ParsedScanPayload(
          request: ScanRequest(
            mode: ProductMode.cosmetic,
            category: CategoryCatalog.findByIdOrDefault(
              ProductMode.cosmetic,
              'cosmetic_body_care',
            ),
          ),
          rawOcrText: 'Fragrance, Alcohol Denat.',
          extractedBlock: 'Fragrance, Alcohol Denat.',
          ingredients: const ['Fragrance', 'Alcohol Denat.'],
          source: ScanSource.camera,
          foundIngredientHeader: true,
        ),
      );

      expect(serum.safetyScore, lessThan(bodyCare.safetyScore));
    });

    test('uses custom ML classifier for unknown ingredients and round-trips JSON',
        () async {
      final mlEngine = ScoringEngine(
        lookupSource: lookup,
        classifierService: _FakeMlClassifier(),
        historyRepository: history,
      );

      final result = await mlEngine.analyze(
        ParsedScanPayload(
          request: ScanRequest(
            mode: ProductMode.cosmetic,
            category: CategoryCatalog.findByIdOrDefault(
              ProductMode.cosmetic,
              'cosmetic_skincare_serums',
            ),
          ),
          rawOcrText: 'Glycerin, NovelPeptide99',
          extractedBlock: 'Glycerin, NovelPeptide99',
          ingredients: const ['Glycerin', 'NovelPeptide99'],
          source: ScanSource.camera,
          foundIngredientHeader: true,
        ),
      );

      final mlItem = result.allIngredients
          .firstWhere((i) => i.originalText == 'NovelPeptide99');
      expect(mlItem.matchSource, MatchSource.mlClassifier);
      expect(mlItem.rating, IngredientRating.moderate);
      expect(mlItem.confidence, 0.78);

      // Verify SQLite scan_history serialization round-trip.
      final dbMap = result.toHistoryMap();
      final restored = ScanAnalysisResult.fromHistoryMap(dbMap);
      expect(restored.safetyScore, result.safetyScore);
      expect(restored.grade, result.grade);
      expect(restored.categoryLabel, result.categoryLabel);
      expect(restored.allIngredients.length, result.allIngredients.length);
    });

    test('resolves moved E/INS codes and acronyms with 100% exact SQLite match',
        () async {
      final foodCodes = [
        'E471',
        'INS 202',
        'DATEM',
        'PGPR',
        'HPMC',
        'BVO',
        'E171',
        'E223',
        'E954',
        'E320',
        'E1422',
        'INS 100',
        'E306',
        'E440',
      ];
      final foodResult = await engine.analyze(
        ParsedScanPayload(
          request: ScanRequest(
            mode: ProductMode.food,
            category: CategoryCatalog.findByIdOrDefault(
              ProductMode.food,
              'food_packaged_meals',
            ),
          ),
          rawOcrText: foodCodes.join(', '),
          extractedBlock: foodCodes.join(', '),
          ingredients: foodCodes,
          source: ScanSource.camera,
          foundIngredientHeader: true,
        ),
      );
      expect(
        foodResult.allIngredients.every(
          (i) => i.matchSource == MatchSource.exactDictionary,
        ),
        isTrue,
      );

      final cosmeticCodes = [
        'SLES',
        'DINP',
        'MIT',
        'PPD',
        'DEA',
        'EDTA',
        'CI 77891',
        'D4',
      ];
      final cosmeticResult = await engine.analyze(
        ParsedScanPayload(
          request: ScanRequest(
            mode: ProductMode.cosmetic,
            category: CategoryCatalog.findByIdOrDefault(
              ProductMode.cosmetic,
              'cosmetic_makeup',
            ),
          ),
          rawOcrText: cosmeticCodes.join(', '),
          extractedBlock: cosmeticCodes.join(', '),
          ingredients: cosmeticCodes,
          source: ScanSource.camera,
          foundIngredientHeader: true,
        ),
      );
      expect(
        cosmeticResult.allIngredients.every(
          (i) => i.matchSource == MatchSource.exactDictionary,
        ),
        isTrue,
      );
    });

    test('never sends noise metadata to ML and keeps whole-food allergens neutral',
        () async {
      final mlEngine = ScoringEngine(
        lookupSource: lookup,
        classifierService: _FakeMlClassifier(),
        historyRepository: history,
      );

      final result = await mlEngine.analyze(
        ParsedScanPayload(
          request: ScanRequest(
            mode: ProductMode.food,
            category: CategoryCatalog.findByIdOrDefault(
              ProductMode.food,
              'food_biscuits_bakery',
            ),
          ),
          rawOcrText: 'JSSaL k Na: 1001S02004287, Roasted Brazil Nut, Organic Dairy Base',
          extractedBlock: 'JSSaL k Na: 1001S02004287, Roasted Brazil Nut, Organic Dairy Base',
          ingredients: const [
            'JSSaL k Na: 1001S02004287',
            'Roasted Brazil Nut',
            'Organic Dairy Base',
          ],
          source: ScanSource.camera,
          foundIngredientHeader: false,
        ),
      );

      for (final item in result.allIngredients) {
        expect(item.rating, IngredientRating.unknown);
        expect(item.adjustedImpact, 0.0);
        expect(item.matchSource, MatchSource.fallbackUnknown);
      }

      // Score stays neutral baseline 76 -> Grade B, Safe (no false penalty!).
      expect(result.safetyScore, 76);
      expect(result.grade, 'B');
      expect(result.verdict, SafetyLevel.safe);
    });

    test('aligns Grade C with Use in Moderation (50-69)', () async {
      final mlEngine = ScoringEngine(
        lookupSource: lookup,
        classifierService: _FakeMlClassifier(),
        historyRepository: history,
      );

      final result = await mlEngine.analyze(
        ParsedScanPayload(
          request: ScanRequest(
            mode: ProductMode.food,
            category: CategoryCatalog.findByIdOrDefault(
              ProductMode.food,
              'food_snacks_chips',
            ),
          ),
          rawOcrText: 'Sugar, Salt',
          extractedBlock: 'Sugar, Salt',
          ingredients: const ['Sugar', 'Salt'],
          source: ScanSource.camera,
          foundIngredientHeader: true,
        ),
      );

      expect(result.safetyScore, inInclusiveRange(50, 69));
      expect(result.grade, 'C');
      expect(result.verdict, SafetyLevel.caution);
    });

    test('deduplicates canonical aliases, percentage variants, and fuzzy matches',
        () async {
      final result = await engine.analyze(
        ParsedScanPayload(
          request: ScanRequest(
            mode: ProductMode.food,
            category: CategoryCatalog.findByIdOrDefault(
              ProductMode.food,
              'food_biscuits_bakery',
            ),
          ),
          rawOcrText:
              'Sugar, Cane Sugar (10%), Sucrose, Water, Purified Water, Palm Oil, Palm Ojl',
          extractedBlock:
              'Sugar, Cane Sugar (10%), Sucrose, Water, Purified Water, Palm Oil, Palm Ojl',
          ingredients: const [
            'Sugar',
            'Cane Sugar (10%)',
            'Sucrose',
            'Water',
            'Purified Water',
            'Palm Oil',
            'Palm Ojl',
          ],
          source: ScanSource.camera,
          foundIngredientHeader: true,
        ),
      );

      final names = result.allIngredients.map((i) => i.displayName).toList();
      expect(names.where((n) => n == 'Added Sugar').length, 1);
      expect(names.where((n) => n == 'Water').length, 1);
      expect(names.where((n) => n == 'Palm Oil').length, 1);
      expect(names.length, 3);

      // Ensure score matches a single occurrence (no double/triple penalty).
      final singleResult = await engine.analyze(
        ParsedScanPayload(
          request: ScanRequest(
            mode: ProductMode.food,
            category: CategoryCatalog.findByIdOrDefault(
              ProductMode.food,
              'food_biscuits_bakery',
            ),
          ),
          rawOcrText: 'Sugar, Water, Palm Oil',
          extractedBlock: 'Sugar, Water, Palm Oil',
          ingredients: const ['Sugar', 'Water', 'Palm Oil'],
          source: ScanSource.camera,
          foundIngredientHeader: true,
        ),
      );
      expect(result.safetyScore, singleResult.safetyScore);
    });

    test('matches longest dictionary phrase first for compound ingredients',
        () async {
      final result = await engine.analyze(
        ParsedScanPayload(
          request: ScanRequest(
            mode: ProductMode.food,
            category: CategoryCatalog.findByIdOrDefault(
              ProductMode.food,
              'food_snacks_chips',
            ),
          ),
          rawOcrText: 'Edible Glucose Syrup, Sugar',
          extractedBlock: 'Edible Glucose Syrup, Sugar',
          ingredients: const ['Edible Glucose Syrup', 'Sugar'],
          source: ScanSource.camera,
          foundIngredientHeader: true,
        ),
      );

      // Must match Dextrose (via "glucose syrup") rather than collapsing both to Added Sugar.
      final names = result.allIngredients.map((i) => i.displayName).toList();
      expect(names, ['Dextrose', 'Added Sugar']);
    });

    test('never scores unverified learned records as exact dictionary matches',
        () async {
      final poisonedLookup = _FakeLookupSource(const [
        IngredientRecord(
          name: 'Unverified Gum X',
          aliases: 'unverified gum x',
          type: ProductMode.food,
          rating: IngredientRating.bad,
          scoreImpact: -10,
          shortReason: 'Auto-guessed',
          concerns: '',
          source: IngredientSource.heuristic,
        ),
        IngredientRecord(
          name: 'Legacy Guess Y',
          aliases: 'legacy guess y',
          type: ProductMode.food,
          rating: IngredientRating.bad,
          scoreImpact: -10,
          shortReason: 'Legacy unverified',
          concerns: '',
          source: IngredientSource.legacyUnverified,
        ),
      ]);
      final guardedEngine = ScoringEngine(
        lookupSource: poisonedLookup,
        historyRepository: history,
      );

      final result = await guardedEngine.analyze(
        ParsedScanPayload(
          request: ScanRequest(
            mode: ProductMode.food,
            category: CategoryCatalog.findByIdOrDefault(
              ProductMode.food,
              'food_snacks_chips',
            ),
          ),
          rawOcrText: 'Unverified Gum X, Legacy Guess Y',
          extractedBlock: 'Unverified Gum X, Legacy Guess Y',
          ingredients: const ['Unverified Gum X', 'Legacy Guess Y'],
          source: ScanSource.camera,
          foundIngredientHeader: true,
        ),
      );

      for (final item in result.allIngredients) {
        expect(item.rating, IngredientRating.unknown);
        expect(item.matchSource, MatchSource.fallbackUnknown);
        expect(item.adjustedImpact, 0.0);
      }
      expect(result.safetyScore, 76);
    });

    test('loads expanded JSON seed asset with preserved locant aliases', () {
      expect(IngredientSeedData.all.length, greaterThanOrEqualTo(1000));
      final pg = IngredientSeedData.all.firstWhere(
        (r) => r.name == 'Propylene Glycol',
      );
      expect(pg.aliasList, contains('1,2-propanediol'));
      expect(pg.aliasList, isNot(contains('1')));
    });

    test('findExact rejects negated, qualified, and greedy single-word false hits',
        () async {
      final falseHitCases = await engine.analyze(
        ParsedScanPayload(
          request: ScanRequest(
            mode: ProductMode.food,
            category: CategoryCatalog.findByIdOrDefault(
              ProductMode.food,
              'food_snacks_chips',
            ),
          ),
          rawOcrText:
              'Sugar Free Sweetener, Palm Oil Free, Sugar Alcohol, Skimmed Dairy Curd',
          extractedBlock:
              'Sugar Free Sweetener, Palm Oil Free, Sugar Alcohol, Skimmed Dairy Curd',
          ingredients: const [
            'Sugar Free Sweetener',
            'Palm Oil Free',
            'Sugar Alcohol',
            'Skimmed Dairy Curd',
          ],
          source: ScanSource.camera,
          foundIngredientHeader: true,
        ),
      );

      for (final item in falseHitCases.allIngredients) {
        expect(
          item.matchSource,
          isNot(MatchSource.exactDictionary),
          reason: '${item.originalText} falsely hit ${item.displayName}',
        );
      }

      // Legitimate benign-modifier, multi-word, and E-code phrases still match.
      final validCases = await engine.analyze(
        ParsedScanPayload(
          request: ScanRequest(
            mode: ProductMode.food,
            category: CategoryCatalog.findByIdOrDefault(
              ProductMode.food,
              'food_snacks_chips',
            ),
          ),
          rawOcrText: 'Iodised Salt, Edible Glucose Syrup, Emulsifier E471',
          extractedBlock: 'Iodised Salt, Edible Glucose Syrup, Emulsifier E471',
          ingredients: const [
            'Iodised Salt',
            'Edible Glucose Syrup',
            'Emulsifier E471',
          ],
          source: ScanSource.camera,
          foundIngredientHeader: true,
        ),
      );

      expect(
        validCases.allIngredients
            .every((i) => i.matchSource == MatchSource.exactDictionary),
        isTrue,
      );
      expect(
        validCases.allIngredients.map((i) => i.displayName).toList(),
        ['Sodium Chloride', 'Dextrose', 'Mono- and Diglycerides'],
      );
    });
  });
}
