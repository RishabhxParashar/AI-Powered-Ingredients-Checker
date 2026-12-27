import '../models/accuracy_flag.dart';
import '../models/ingredient_record.dart';
import '../models/product_mode.dart';
import '../models/scan_analysis_result.dart';
import '../models/scan_request.dart';

/// Contracts for the offline PureCheck pipeline.

/// Stage 1 (Part 2): On-device OCR engine (Google ML Kit Text Recognition).
abstract class LocalOcrService {
  Future<String> extractIngredientsText(String imagePath);
  Future<void> dispose();
}

/// Dictionary data source read by [ScoringEngine] and Settings DB status.
abstract class IngredientLookupSource {
  Future<List<IngredientRecord>> getIngredientsByType(ProductMode type);
  Future<int> getIngredientCount();
}

/// Stage 2 (Part 3): Quantized local text classifier (TFLite / ONNX Runtime).
abstract class LocalClassifierService {
  bool get isModelReady;

  Future<ClassifierPrediction> classifyUnknownIngredient({
    required String ingredientName,
    required ScanRequest request,
  });

  Future<void> dispose();
}

/// Stage 3 (Part 3–5): Local SQLite scan history & feedback repository.
abstract class LocalHistoryRepository {
  Future<int> saveScan(ScanAnalysisResult result);
  Future<void> updateProductName(int scanId, String productName);
  Future<List<ScanAnalysisResult>> fetchAllScans();
  Future<void> deleteScan(int scanId);
  Future<void> clearAllScans();
  Future<int> saveAccuracyFlag(AccuracyFlag flag);
}

/// Abstract resolver used silently by `ContinuousLearningService` to gather
/// information about an unseen ingredient.
///
/// Default implementation runs 100% on-device; a remote API resolver can be
/// plugged in here later without changing scoring or UI code.
abstract class IngredientKnowledgeResolver {
  Future<IngredientRecord?> resolveIngredient({
    required String ingredientName,
    required ScanRequest request,
    ClassifierPrediction? modelHint,
  });
}

/// Persistence contract for silent on-device continuous learning:
/// stores newly learned ingredients directly in SQLite and maintains adaptive
/// prototype weights used alongside the bundled `.tflite` model.
abstract class AdaptiveLearningStore {
  Future<void> recordUnseenOccurrence({
    required String rawName,
    required String normalizedName,
    required ProductMode mode,
    required String status,
  });

  Future<bool> upsertLearnedIngredient(IngredientRecord record);

  Future<void> saveAdaptivePrototype({
    required String normalizedName,
    required ProductMode mode,
    required IngredientRating rating,
    required double scoreImpact,
    required double confidence,
    required List<double> featureVector,
  });

  Future<List<AdaptivePrototype>> loadAdaptivePrototypes(ProductMode mode);
}

/// Learned feature vector prototype persisted in SQLite so future similar
/// unseen ingredients benefit immediately without mutating the read-only
/// bundled `.tflite` asset.
class AdaptivePrototype {
  const AdaptivePrototype({
    required this.normalizedName,
    required this.mode,
    required this.rating,
    required this.scoreImpact,
    required this.confidence,
    required this.featureVector,
  });

  final String normalizedName;
  final ProductMode mode;
  final IngredientRating rating;
  final double scoreImpact;
  final double confidence;
  final List<double> featureVector;
}
