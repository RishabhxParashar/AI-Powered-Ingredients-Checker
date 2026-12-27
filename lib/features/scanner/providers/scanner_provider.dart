import 'package:flutter/foundation.dart';

import '../../../data/models/parsed_scan_payload.dart';
import '../../../data/models/product_category.dart';
import '../../../data/models/scan_request.dart';
import '../../../data/services/ingredient_parser.dart';
import '../../../data/services/pipeline_interfaces.dart';

/// State controller for the offline OCR capture & parsing flow.
class ScannerProvider extends ChangeNotifier {
  ScannerProvider({
    required this._request,
    required this._ocrService,
  });

  ScanRequest _request;
  final LocalOcrService _ocrService;

  bool _isProcessing = false;
  String? _statusMessage;
  String? _errorMessage;
  ParsedScanPayload? _lastPayload;

  ScanRequest get request => _request;
  bool get isProcessing => _isProcessing;
  String? get statusMessage => _statusMessage;
  String? get errorMessage => _errorMessage;
  ParsedScanPayload? get lastPayload => _lastPayload;

  void updateCategory(ProductCategory category) {
    if (_request.category.id == category.id) return;
    _request = ScanRequest(mode: _request.mode, category: category);
    notifyListeners();
  }

  void clearError() {
    if (_errorMessage == null) return;
    _errorMessage = null;
    notifyListeners();
  }

  /// Runs offline ML Kit OCR + [IngredientParser] on the captured/picked image.
  /// Returns the parsed payload on success, or `null` if no text was found or
  /// an error occurred (with [errorMessage] populated for UI feedback).
  Future<ParsedScanPayload?> processImage({
    required String imagePath,
    required ScanSource source,
  }) async {
    if (_isProcessing) return null;

    _isProcessing = true;
    _errorMessage = null;
    _statusMessage = 'Reading label offline...';
    notifyListeners();

    try {
      final rawText = await _ocrService.extractIngredientsText(imagePath);

      if (rawText.trim().isEmpty) {
        _errorMessage =
            'No readable text found. Move closer, avoid glare, and keep the ingredient block inside the frame.';
        return null;
      }

      _statusMessage = 'Cleaning & parsing ingredients...';
      notifyListeners();

      final parsed = IngredientParser.parse(rawText);

      final payload = ParsedScanPayload(
        request: _request,
        rawOcrText: rawText,
        extractedBlock: parsed.extractedBlock.isNotEmpty
            ? parsed.extractedBlock
            : rawText.trim(),
        ingredients: parsed.ingredients,
        source: source,
        foundIngredientHeader: parsed.foundHeader,
        imagePath: imagePath,
        allergenNotice: parsed.allergenNotice,
      );

      _lastPayload = payload;
      return payload;
    } catch (e) {
      _errorMessage = 'Could not read that image offline. Please try again.';
      debugPrint('PureCheck OCR error: $e');
      return null;
    } finally {
      _isProcessing = false;
      _statusMessage = null;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _ocrService.dispose();
    super.dispose();
  }
}
