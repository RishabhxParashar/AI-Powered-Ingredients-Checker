import 'package:flutter/foundation.dart';

import 'scan_request.dart';

/// Where the scanned ingredient label image originated.
enum ScanSource {
  camera(label: 'Camera'),
  gallery(label: 'Gallery'),
  manual(label: 'Pasted');

  const ScanSource({required this.label});
  final String label;
}

/// Output of Part 2 (OCR + Parsing + User Verification).
/// Passed straight into Part 3's local scoring engine (TFLite / ONNX / rules).
@immutable
class ParsedScanPayload {
  const ParsedScanPayload({
    required this.request,
    required this.rawOcrText,
    required this.extractedBlock,
    required this.ingredients,
    required this.source,
    required this.foundIngredientHeader,
    this.imagePath,
    this.allergenNotice,
  });

  final ScanRequest request;
  final String rawOcrText;
  final String extractedBlock;
  final List<String> ingredients;
  final ScanSource source;
  final bool foundIngredientHeader;
  final String? imagePath;
  final String? allergenNotice;

  ParsedScanPayload copyWith({
    ScanRequest? request,
    String? extractedBlock,
    List<String>? ingredients,
    bool? foundIngredientHeader,
    String? allergenNotice,
  }) {
    return ParsedScanPayload(
      request: request ?? this.request,
      rawOcrText: rawOcrText,
      extractedBlock: extractedBlock ?? this.extractedBlock,
      ingredients: ingredients ?? this.ingredients,
      source: source,
      foundIngredientHeader:
          foundIngredientHeader ?? this.foundIngredientHeader,
      imagePath: imagePath,
      allergenNotice: allergenNotice ?? this.allergenNotice,
    );
  }
}
