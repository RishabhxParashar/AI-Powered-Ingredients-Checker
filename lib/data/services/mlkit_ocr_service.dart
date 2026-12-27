import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

import 'ingredient_parser.dart';
import 'pipeline_interfaces.dart';
import 'tflite_line_classifier_service.dart';

/// 100% offline Google ML Kit OCR with native computer-vision preprocessing
/// and multi-pass ingredient-region extraction:
///
/// 1. Pass 1 (Original): recognizes full packaging image directly.
/// 2. Pass 2 (Enhanced): runs native Android EXIF-fix + smart upscale +
///    percentile contrast stretch (for dim/glare/red/foil packs) + 3x3 unsharp
///    mask sharpening via `purecheck/vision`, then re-runs ML Kit.
/// 3. Pass 3 (ROI Zoom Crop): if an `"Ingredients:"` heading was spotted,
///    crops tightly around THAT ingredient column (excluding barcodes, FSSAI,
///    dates, nutrition facts), enhances/upscales the crop, and re-reads it.
/// 4. Spatial ROI filtering: drops lines above the heading, adjacent nutrition
///    columns, and trailing metadata sections before returning clean text.
/// 5. Best-pass scoring: picks whichever pass yielded the cleanest, richest
///    ingredient list with the least non-ingredient package noise.
class MlKitOcrService implements LocalOcrService {
  MlKitOcrService({LineClassifierService? lineClassifier})
      : _textRecognizer = TextRecognizer(script: TextRecognitionScript.latin),
        _lineClassifier = lineClassifier ?? TfliteLineClassifierService();

  static const MethodChannel _visionChannel = MethodChannel('purecheck/vision');

  static final RegExp _fuzzyHeadingLineRegex = RegExp(
    r'\b(?:active\s+[il1|m]?n?gred[il1]ents?|inactive\s+[il1|m]?n?gred[il1]ents?|other\s+[il1|m]?n?gred[il1]ents?|[il1|m]?n?gred[il1]ents?\s+list|(?:in|m|ln|1n|rn)gred[il1]ents?|composition|made\s+with|inci(?:\s+list)?)\s*[:;.\-–—]?',
    caseSensitive: false,
  );

  static final RegExp _nonIngredientSectionLineRegex = RegExp(
    r'^(?:nutrition(?:al)?\s+(?:facts?|information|info|values?|panel)|'
    r'serving\s+size\b|servings?\s+per\b|per\s+100\s*g\b|'
    r'directions?(?:\s+for\s+use)?\b|how\s+to\s+use\b|'
    r'storage\s*(?:instructions?)?\b|store\s+in\b|keep\s+away\b|keep\s+out\s+of\b|'
    r'for\s+external\s+use\b|warnings?\b|caution\b|'
    r'manufactured\s+by\b|distributed\s+by\b|marketed\s+by\b|packed\s+by\b|'
    r'mfd\.?\b|mfg\.?\b|best\s+before\b|use\s+by\b|expir(?:y|es)\b|exp\.?\s*date\b|'
    r'net\s+(?:wt|weight|vol|content|qty)\b|batch\s*(?:no|number)\b|lot\s*(?:no|number)\b|'
    r'mrp\b|fssai\b|jssal\b|country\s+of\s+origin\b|customer\s+care\b)',
    caseSensitive: false,
  );

  static final RegExp _allergenLineRegex = RegExp(
    r'^(?:allergen\s+(?:info(?:rmation)?|advice|warning|statement)|may\s+contain\b)',
    caseSensitive: false,
  );

  final TextRecognizer _textRecognizer;
  final LineClassifierService _lineClassifier;
  bool _isDisposed = false;

  /// Most recent debug OCR line dump formatted for `ml_training/eval_real_ocr.py`.
  /// Always `null` in release builds.
  String? lastDebugOcrCsv;

  @override
  Future<String> extractIngredientsText(String imagePath) async {
    if (_isDisposed) {
      throw StateError('MlKitOcrService has already been disposed.');
    }

    final tempFiles = <String>[];
    final candidates = <OcrCandidate>[];

    try {
      // Pass 1: Original image.
      final pass1 = await _recognizePath(imagePath);
      if (pass1 != null) {
        candidates.add(pass1);
      }

      // Pass 2: CV-enhanced image (upscaled, contrast-stretched, sharpened).
      final enhancedPath = await _enhanceForOcr(imagePath);
      if (enhancedPath != null) {
        tempFiles.add(enhancedPath);
        final pass2 = await _recognizePath(enhancedPath);
        if (pass2 != null) {
          candidates.add(pass2);
        }
      }

      // Pass 3: Focused ROI zoom-crop around the detected ingredient column.
      final bestSoFar = chooseBestCandidate(candidates);
      if (bestSoFar != null && bestSoFar.roiBox != null) {
        final box = bestSoFar.roiBox!;
        final padX = (box.width * 0.08).round().clamp(16, 80);
        final padY = (box.height * 0.06).round().clamp(16, 60);
        final cropSource = bestSoFar.sourcePath;
        final croppedPath = await _cropAndEnhanceRegion(
          imagePath: cropSource,
          left: (box.left - padX).round(),
          top: (box.top - padY).round(),
          right: (box.right + padX).round(),
          bottom: (box.bottom + padY).round(),
        );
        if (croppedPath != null) {
          tempFiles.add(croppedPath);
          final pass3 = await _recognizePath(croppedPath);
          if (pass3 != null) {
            candidates.add(pass3);
          }
        }
      }

      final winner = chooseBestCandidate(candidates);
      return winner?.extractedText ?? '';
    } finally {
      for (final path in tempFiles) {
        try {
          final file = File(path);
          if (file.existsSync()) file.deleteSync();
        } catch (_) {
          // Safe cleanup failure.
        }
      }
    }
  }

  Future<OcrCandidate?> _recognizePath(String path) async {
    try {
      final inputImage = InputImage.fromFilePath(path);
      final recognized = await _textRecognizer.processImage(inputImage);

      final lines = <PositionedOcrLine>[];
      for (final block in recognized.blocks) {
        for (final line in block.lines) {
          final text = line.text.trim();
          if (text.isEmpty) continue;
          lines.add(PositionedOcrLine(text: text, box: line.boundingBox));
        }
      }

      if (lines.isEmpty) {
        final raw = recognized.text.trim();
        if (raw.isEmpty) return null;
        return OcrCandidate(
          sourcePath: path,
          extractedText: raw,
          roiBox: null,
        );
      }

      final orderedLines = _sortPositionedLines(lines);
      if (kDebugMode) {
        final sampleId = path.split(RegExp(r'[/\\]')).last;
        final csvDump = formatOcrLinesCsv(sampleId, orderedLines);
        lastDebugOcrCsv = csvDump;
        debugPrint('PURECHECK_OCR_CSV_BEGIN\n$csvDump' 'PURECHECK_OCR_CSV_END');
      }
      final mlRegion = await _extractRegionWithLineClassifier(orderedLines);
      final region = mlRegion ?? extractIngredientRegion(orderedLines);
      final text = region.lines.isNotEmpty
          ? region.lines.join('\n').trim()
          : orderedLines.map((l) => l.text).join('\n').trim();

      return OcrCandidate(
        sourcePath: path,
        extractedText: text.isNotEmpty ? text : recognized.text.trim(),
        roiBox: region.roiBox,
      );
    } catch (e) {
      debugPrint('PureCheck OCR pass skipped: $e');
      return null;
    }
  }

  Future<String?> _enhanceForOcr(String imagePath) async {
    try {
      return await _visionChannel.invokeMethod<String>(
        'enhanceForOcr',
        {'imagePath': imagePath},
      );
    } catch (_) {
      return null;
    }
  }

  Future<String?> _cropAndEnhanceRegion({
    required String imagePath,
    required int left,
    required int top,
    required int right,
    required int bottom,
  }) async {
    try {
      return await _visionChannel.invokeMethod<String>(
        'cropAndEnhanceRegion',
        {
          'imagePath': imagePath,
          'left': left,
          'top': top,
          'right': right,
          'bottom': bottom,
        },
      );
    } catch (_) {
      return null;
    }
  }

  /// Pure helper that picks the strongest OCR pass by scoring valid parsed
  /// ingredients, presence of an `"Ingredients:"` heading, and low noise.
  static OcrCandidate? chooseBestCandidate(List<OcrCandidate> candidates) {
    if (candidates.isEmpty) return null;
    if (candidates.length == 1) return candidates.first;

    OcrCandidate? best;
    double bestScore = double.negativeInfinity;

    for (final candidate in candidates) {
      final score = scoreOcrText(candidate.extractedText);
      if (score > bestScore) {
        bestScore = score;
        best = candidate;
      }
    }
    return best;
  }

  /// Pure quality metric rewarding clean ingredient lists and penalizing
  /// barcode/date/nutrition/garbage noise.
  static double scoreOcrText(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return -999.0;

    final parsed = IngredientParser.parse(trimmed);
    double score = 0.0;
    if (parsed.foundHeader) score += 40.0;
    score += parsed.ingredients.length * 10.0;
    if (parsed.allergenNotice != null && parsed.allergenNotice!.isNotEmpty) {
      score += 8.0;
    }

    // Reward clean alphabetic ratio vs. symbol/digit clutter.
    final letters = RegExp(r'[A-Za-z]').allMatches(trimmed).length;
    final digits = RegExp(r'\d').allMatches(trimmed).length;
    final noiseChars = RegExp(r'[^A-Za-z0-9\s,.;:()%&\-/]').allMatches(trimmed).length;
    if (trimmed.isNotEmpty) {
      score += (letters / trimmed.length) * 20.0;
      score -= (noiseChars / trimmed.length) * 35.0;
      if (digits > letters) score -= 25.0;
    }

    // Penalize any leftover noise tokens.
    final rawTokens = trimmed.split(RegExp(r'[,;\n]+'));
    int noiseTokens = 0;
    for (final tok in rawTokens) {
      if (tok.trim().length > 2 && IngredientParser.isLikelyNoiseToken(tok)) {
        noiseTokens++;
      }
    }
    score -= noiseTokens * 4.0;

    return score;
  }

  /// Uses the on-device quantized line classifier + sequence smoothing to
  /// isolate ingredients and allergen notices while dropping nutrition facts,
  /// marketing claims ("No Added Sugar", "Paraben-Free"), and package noise.
  /// Returns `null` if the model is unavailable so callers fall back to regexes.
  Future<IngredientRegion?> _extractRegionWithLineClassifier(
    List<PositionedOcrLine> orderedLines,
  ) async {
    if (orderedLines.isEmpty) return null;

    double minLeft = orderedLines.first.box.left;
    double maxRight = orderedLines.first.box.right;
    double minTop = orderedLines.first.box.top;
    double maxBottom = orderedLines.first.box.bottom;
    for (final line in orderedLines) {
      if (line.box.left < minLeft) minLeft = line.box.left;
      if (line.box.right > maxRight) maxRight = line.box.right;
      if (line.box.top < minTop) minTop = line.box.top;
      if (line.box.bottom > maxBottom) maxBottom = line.box.bottom;
    }
    final totalW = math.max(1.0, maxRight - minLeft);
    final totalH = math.max(1.0, maxBottom - minTop);

    final rawPreds = <LineClassification>[];
    for (final line in orderedLines) {
      final pred = await _lineClassifier.classifyLine(
        text: line.text,
        yCenter: ((line.box.center.dy - minTop) / totalH).clamp(0.0, 1.0),
        height: (line.box.height / totalH).clamp(0.0, 1.0),
        width: (line.box.width / totalW).clamp(0.0, 1.0),
        left: ((line.box.left - minLeft) / totalW).clamp(0.0, 1.0),
      );
      if (!pred.isModelAvailable) {
        return null;
      }
      rawPreds.add(pred);
    }

    final smoothed = TfliteLineClassifierService.smoothSequence(
      texts: orderedLines.map((l) => l.text).toList(growable: false),
      raw: rawPreds,
    );

    return filterRegionFromClassifications(orderedLines, smoothed);
  }

  /// Formats positioned ML Kit OCR lines into the CSV schema consumed by
  /// `ml_training/eval_real_ocr.py` (`sample_id,text,label,y_center,height,width,left`).
  /// Leave `label` blank until manually annotated.
  static String formatOcrLinesCsv(
    String sampleId,
    List<PositionedOcrLine> orderedLines, {
    bool includeHeader = true,
  }) {
    final buffer = StringBuffer();
    if (includeHeader) {
      buffer.writeln('sample_id,text,label,y_center,height,width,left');
    }
    if (orderedLines.isEmpty) return buffer.toString();

    double minLeft = orderedLines.first.box.left;
    double maxRight = orderedLines.first.box.right;
    double minTop = orderedLines.first.box.top;
    double maxBottom = orderedLines.first.box.bottom;
    for (final line in orderedLines) {
      if (line.box.left < minLeft) minLeft = line.box.left;
      if (line.box.right > maxRight) maxRight = line.box.right;
      if (line.box.top < minTop) minTop = line.box.top;
      if (line.box.bottom > maxBottom) maxBottom = line.box.bottom;
    }
    final totalW = math.max(1.0, maxRight - minLeft);
    final totalH = math.max(1.0, maxBottom - minTop);

    String escapeCsv(String raw) {
      final escaped = raw.replaceAll('"', '""').replaceAll('\n', ' ');
      return '"$escaped"';
    }

    for (final line in orderedLines) {
      final yCenter = ((line.box.center.dy - minTop) / totalH).clamp(0.0, 1.0);
      final height = (line.box.height / totalH).clamp(0.0, 1.0);
      final width = (line.box.width / totalW).clamp(0.0, 1.0);
      final left = ((line.box.left - minLeft) / totalW).clamp(0.0, 1.0);
      buffer.writeln(
        '${escapeCsv(sampleId)},${escapeCsv(line.text)},,'
        '${yCenter.toStringAsFixed(4)},'
        '${height.toStringAsFixed(4)},'
        '${width.toStringAsFixed(4)},'
        '${left.toStringAsFixed(4)}',
      );
    }
    return buffer.toString();
  }

  /// Pure helper turning line classifications into an [IngredientRegion].
  static IngredientRegion? filterRegionFromClassifications(
    List<PositionedOcrLine> orderedLines,
    List<LineClassification> classifications,
  ) {
    final n = math.min(orderedLines.length, classifications.length);
    if (n == 0) return null;

    final ingredientLines = <PositionedOcrLine>[];
    final allergenLines = <PositionedOcrLine>[];

    for (int i = 0; i < n; i++) {
      final cls = classifications[i].label;
      if (cls.isIngredientLine) {
        ingredientLines.add(orderedLines[i]);
      } else if (cls == OcrLineClass.allergenNotice) {
        allergenLines.add(orderedLines[i]);
      }
    }

    if (ingredientLines.isEmpty) return null;

    final combined = [...ingredientLines, ...allergenLines];
    Rect roi = ingredientLines.first.box;
    for (final line in ingredientLines.skip(1)) {
      roi = roi.expandToInclude(line.box);
    }
    for (final line in allergenLines) {
      roi = roi.expandToInclude(line.box);
    }

    return IngredientRegion(
      lines: combined.map((l) => l.text).toList(growable: false),
      roiBox: roi,
    );
  }

  /// Spatially isolates ONLY the ingredient block (plus any adjacent allergen
  /// notice line) inside the detected column, dropping headers/barcodes/dates
  /// above it and nutrition columns beside it.
  static IngredientRegion extractIngredientRegion(List<PositionedOcrLine> lines) {
    if (lines.isEmpty) {
      return const IngredientRegion(lines: [], roiBox: null);
    }

    // Order column-aware first so multi-column reading order is coherent.
    final orderedTexts = _sortPositionedLines(lines);

    // Find fuzzy "Ingredients:" / "Composition:" / "INCI:" heading line.
    int headingIdx = -1;
    for (int i = 0; i < orderedTexts.length; i++) {
      if (_fuzzyHeadingLineRegex.hasMatch(orderedTexts[i].text)) {
        headingIdx = i;
        break;
      }
    }

    if (headingIdx == -1) {
      // No heading detected yet: return column-ordered non-metadata lines.
      final filtered = orderedTexts
          .where((l) => !IngredientParser.isLikelyNoiseToken(l.text))
          .map((l) => l.text)
          .toList(growable: false);
      return IngredientRegion(
        lines: filtered.isNotEmpty
            ? filtered
            : orderedTexts.map((l) => l.text).toList(growable: false),
        roiBox: null,
      );
    }

    final headingLine = orderedTexts[headingIdx];
    final totalLeft = lines.map((l) => l.box.left).reduce(math.min);
    final totalRight = lines.map((l) => l.box.right).reduce(math.max);
    final totalWidth = math.max(1.0, totalRight - totalLeft);

    // Determine column horizontal band containing the ingredient heading.
    final headingIsNarrow = headingLine.box.width < totalWidth * 0.62;
    final colLeft = headingIsNarrow ? headingLine.box.left - totalWidth * 0.08 : totalLeft;
    final colRight = headingIsNarrow ? headingLine.box.right + totalWidth * 0.20 : totalRight;

    // Collect heading line and lines below it inside the same horizontal band.
    final selected = <PositionedOcrLine>[headingLine];
    final allergenLines = <PositionedOcrLine>[];

    final below = orderedTexts
        .where((l) => l != headingLine && l.box.top >= headingLine.box.top - (headingLine.box.height * 0.35))
        .toList()
      ..sort((a, b) => a.box.top.compareTo(b.box.top));

    bool hitStopSection = false;
    for (final line in below) {
      final centerDx = line.box.center.dx;
      final inSameColumn = !headingIsNarrow ||
          (centerDx >= colLeft && centerDx <= colRight) ||
          _horizontalOverlapRatio(headingLine.box, line.box) >= 0.30;

      if (!inSameColumn) continue;

      final trimmed = line.text.trim();
      if (_allergenLineRegex.hasMatch(trimmed)) {
        allergenLines.add(line);
        hitStopSection = true;
        continue;
      }

      if (hitStopSection) {
        // Keep short continuation line right below allergen notice only.
        if (allergenLines.isNotEmpty &&
            (line.box.top - allergenLines.last.box.bottom) <
                headingLine.box.height * 1.4 &&
            !_nonIngredientSectionLineRegex.hasMatch(trimmed)) {
          allergenLines.add(line);
        }
        continue;
      }

      if (_nonIngredientSectionLineRegex.hasMatch(trimmed)) {
        hitStopSection = true;
        continue;
      }

      selected.add(line);
    }

    final combined = [...selected, ...allergenLines];
    Rect roi = combined.first.box;
    for (final line in combined.skip(1)) {
      roi = roi.expandToInclude(line.box);
    }

    return IngredientRegion(
      lines: combined.map((l) => l.text).toList(growable: false),
      roiBox: roi,
    );
  }

  static double _horizontalOverlapRatio(Rect a, Rect b) {
    final overlapLeft = math.max(a.left, b.left);
    final overlapRight = math.min(a.right, b.right);
    final overlap = overlapRight - overlapLeft;
    if (overlap <= 0) return 0.0;
    final minWidth = math.min(a.width, b.width);
    return minWidth > 0 ? overlap / minWidth : 0.0;
  }

  /// Pure helper sorting OCR lines by column when two distinct vertical columns
  /// are detected (using bounding-box horizontal separation), reading left
  /// column top-to-bottom before right column top-to-bottom.
  static List<String> orderLinesColumnAware(List<PositionedOcrLine> lines) {
    return _sortPositionedLines(lines).map((l) => l.text).toList(growable: false);
  }

  static List<PositionedOcrLine> _sortPositionedLines(
    List<PositionedOcrLine> lines,
  ) {
    if (lines.length <= 2) {
      return List<PositionedOcrLine>.from(lines);
    }

    double minLeft = lines.first.box.left;
    double maxRight = lines.first.box.right;
    double sumHeight = 0.0;
    for (final line in lines) {
      if (line.box.left < minLeft) minLeft = line.box.left;
      if (line.box.right > maxRight) maxRight = line.box.right;
      sumHeight += line.box.height;
    }

    final avgHeight = math.max(8.0, sumHeight / lines.length);
    final baselineTolerance = avgHeight * 0.55;
    final totalWidth = maxRight - minLeft;
    if (totalWidth <= 10) {
      final sorted = List<PositionedOcrLine>.from(lines)
        ..sort((a, b) => a.box.top.compareTo(b.box.top));
      return sorted;
    }

    final splitX = minLeft + (totalWidth * 0.5);
    final leftCol = <PositionedOcrLine>[];
    final rightCol = <PositionedOcrLine>[];
    final spanning = <PositionedOcrLine>[];

    for (final line in lines) {
      if (line.box.width > totalWidth * 0.62) {
        spanning.add(line);
      } else if (line.box.center.dx < splitX) {
        leftCol.add(line);
      } else {
        rightCol.add(line);
      }
    }

    final isTwoColumn = leftCol.length >= 2 &&
        rightCol.length >= 2 &&
        leftCol.where((l) => l.box.right <= splitX + totalWidth * 0.08).length >=
            (leftCol.length * 0.6);

    if (!isTwoColumn) {
      final sorted = List<PositionedOcrLine>.from(lines)
        ..sort((a, b) {
          if ((a.box.top - b.box.top).abs() > baselineTolerance) {
            return a.box.top.compareTo(b.box.top);
          }
          return a.box.left.compareTo(b.box.left);
        });
      return sorted;
    }

    leftCol.sort((a, b) => a.box.top.compareTo(b.box.top));
    rightCol.sort((a, b) => a.box.top.compareTo(b.box.top));
    spanning.sort((a, b) => a.box.top.compareTo(b.box.top));

    return [
      ...spanning.where((s) => s.box.top < leftCol.first.box.top),
      ...leftCol,
      ...rightCol,
      ...spanning.where((s) => s.box.top >= leftCol.first.box.top),
    ];
  }

  @override
  Future<void> dispose() async {
    if (_isDisposed) return;
    _isDisposed = true;
    await _lineClassifier.dispose();
    await _textRecognizer.close();
  }
}

/// Lightweight bounding-box text line record for column-aware OCR ordering.
class PositionedOcrLine {
  const PositionedOcrLine({
    required this.text,
    required this.box,
  });

  final String text;
  final Rect box;
}

/// Result of spatially isolating the ingredient region from a full package OCR.
class IngredientRegion {
  const IngredientRegion({
    required this.lines,
    required this.roiBox,
  });

  final List<String> lines;
  final Rect? roiBox;
}

/// OCR output candidate produced by one preprocessing/cropping pass.
class OcrCandidate {
  const OcrCandidate({
    required this.sourcePath,
    required this.extractedText,
    required this.roiBox,
  });

  final String sourcePath;
  final String extractedText;
  final Rect? roiBox;
}
