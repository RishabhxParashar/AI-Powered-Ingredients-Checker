import '../models/scan_analysis_result.dart';
import '../models/scan_request.dart';
import 'pipeline_interfaces.dart';

/// Safe fallback implementation of [LocalClassifierService] used when no
/// quantized `.tflite` / `.onnx` model file is bundled in the app yet.
///
/// Returns [ClassifierPrediction.neutralFallback] (rating: `unknown`,
/// scoreImpact: `0.0`, confidence: `0.0`) so unknown ingredients never distort
/// the product's Safety Score with guesswork.
class FallbackClassifierService implements LocalClassifierService {
  const FallbackClassifierService();

  @override
  bool get isModelReady => false;

  @override
  Future<ClassifierPrediction> classifyUnknownIngredient({
    required String ingredientName,
    required ScanRequest request,
  }) async {
    return ClassifierPrediction.neutralFallback;
  }

  @override
  Future<void> dispose() async {}
}
