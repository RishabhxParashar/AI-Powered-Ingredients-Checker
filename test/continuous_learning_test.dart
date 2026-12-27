import 'package:flutter_test/flutter_test.dart';

import 'package:purecheck/core/constants/category_catalog.dart';
import 'package:purecheck/data/models/ingredient_record.dart';
import 'package:purecheck/data/models/product_mode.dart';
import 'package:purecheck/data/models/scan_analysis_result.dart';
import 'package:purecheck/data/models/scan_request.dart';
import 'package:purecheck/data/services/continuous_learning_service.dart';
import 'package:purecheck/data/services/pipeline_interfaces.dart';

class _InMemoryAdaptiveStore implements AdaptiveLearningStore {
  final List<IngredientRecord> learnedRecords = [];
  final List<AdaptivePrototype> prototypes = [];
  final List<String> queuedNames = [];

  @override
  Future<void> recordUnseenOccurrence({
    required String rawName,
    required String normalizedName,
    required ProductMode mode,
    required String status,
  }) async {
    queuedNames.add('$normalizedName:$status');
  }

  @override
  Future<bool> upsertLearnedIngredient(IngredientRecord record) async {
    learnedRecords.add(record);
    return true;
  }

  @override
  Future<void> saveAdaptivePrototype({
    required String normalizedName,
    required ProductMode mode,
    required IngredientRating rating,
    required double scoreImpact,
    required double confidence,
    required List<double> featureVector,
  }) async {
    prototypes.add(
      AdaptivePrototype(
        normalizedName: normalizedName,
        mode: mode,
        rating: rating,
        scoreImpact: scoreImpact,
        confidence: confidence,
        featureVector: featureVector,
      ),
    );
  }

  @override
  Future<List<AdaptivePrototype>> loadAdaptivePrototypes(ProductMode mode) async {
    return prototypes.where((p) => p.mode == mode).toList(growable: false);
  }
}

void main() {
  group('ContinuousLearningService', () {
    test('learns real unseen ingredients silently and skips OCR noise',
        () async {
      final store = _InMemoryAdaptiveStore();
      final service = ContinuousLearningService(store: store);
      final request = ScanRequest(
        mode: ProductMode.food,
        category: CategoryCatalog.findByIdOrDefault(
          ProductMode.food,
          'food_snacks_chips',
        ),
      );

      await service.learnUnseenIngredients(
        candidates: const [
          UnseenLearningCandidate(
            rawName: 'Ragi Millet Flour',
            normalizedName: 'ragi millet flour',
          ),
          UnseenLearningCandidate(
            rawName: 'JSSaL k Na: 1001S02004287',
            normalizedName: 'jssal k na 1001s02004287',
          ),
        ],
        request: request,
      );

      expect(store.learnedRecords.length, 1);
      expect(store.learnedRecords.first.name, 'Ragi Millet Flour');
      expect(store.learnedRecords.first.rating, IngredientRating.good);
      expect(store.learnedRecords.first.source, IngredientSource.heuristic);
      expect(store.learnedRecords.first.source.isCurated, isFalse);
      expect(store.prototypes.length, 1);
      expect(store.prototypes.first.confidence, lessThan(0.75));
      expect(store.queuedNames, ['ragi millet flour:heuristic']);

      // Verify future similar unseen ingredient matches adaptive memory.
      final prediction = await service.predictFromAdaptiveMemory(
        ingredientName: 'Ragi Millet Flour',
        request: request,
      );
      expect(prediction, isNotNull);
      expect(prediction!.rating, IngredientRating.good);
      expect(prediction.isModelAvailable, isTrue);
    });

    test('never self-promotes ML predictions or ambiguous catch-all terms',
        () async {
      final store = _InMemoryAdaptiveStore();
      final service = ContinuousLearningService(store: store);
      final request = ScanRequest(
        mode: ProductMode.food,
        category: CategoryCatalog.findByIdOrDefault(
          ProductMode.food,
          'food_snacks_chips',
        ),
      );

      await service.learnUnseenIngredients(
        candidates: const [
          UnseenLearningCandidate(
            rawName: 'Mysterious Additive X',
            normalizedName: 'mysterious additive x',
            modelHint: ClassifierPrediction(
              rating: IngredientRating.bad,
              scoreImpact: -9.5,
              confidence: 0.91,
              shortReason: 'Model guess',
              isModelAvailable: true,
            ),
          ),
          UnseenLearningCandidate(
            rawName: 'Palm Fruit Extract',
            normalizedName: 'palm fruit extract',
          ),
          UnseenLearningCandidate(
            rawName: 'Modified Starch',
            normalizedName: 'modified starch',
          ),
        ],
        request: request,
      );

      expect(store.learnedRecords, isEmpty);
      expect(store.prototypes, isEmpty);
      expect(
        store.queuedNames,
        [
          'mysterious additive x:queued',
          'palm fruit extract:queued',
          'modified starch:queued',
        ],
      );
    });

    test('learns cosmetic ingredients and classifies harsh additives accurately',
        () async {
      final store = _InMemoryAdaptiveStore();
      final service = ContinuousLearningService(store: store);
      final request = ScanRequest(
        mode: ProductMode.cosmetic,
        category: CategoryCatalog.findByIdOrDefault(
          ProductMode.cosmetic,
          'cosmetic_skincare_serums',
        ),
      );

      await service.learnUnseenIngredients(
        candidates: const [
          UnseenLearningCandidate(
            rawName: 'Isobutylparaben',
            normalizedName: 'isobutylparaben',
          ),
          UnseenLearningCandidate(
            rawName: 'Centella Asiatica Extract',
            normalizedName: 'centella asiatica extract',
          ),
        ],
        request: request,
      );

      final paraben = store.learnedRecords
          .firstWhere((r) => r.name == 'Isobutylparaben');
      expect(paraben.rating, IngredientRating.bad);
      expect(paraben.source, IngredientSource.heuristic);

      final centella = store.learnedRecords
          .firstWhere((r) => r.name == 'Centella Asiatica Extract');
      expect(centella.rating, IngredientRating.good);
      expect(centella.source, IngredientSource.heuristic);
    });
  });
}
