import 'package:flutter/foundation.dart';

/// Result returned by [IngredientParser.parse].
@immutable
class IngredientParseResult {
  const IngredientParseResult({
    required this.rawText,
    required this.extractedBlock,
    required this.ingredients,
    required this.foundHeader,
    this.allergenNotice,
  });

  final String rawText;
  final String extractedBlock;
  final List<String> ingredients;
  final bool foundHeader;
  final String? allergenNotice;
}

/// Offline OCR cleaner and ingredient tokenizer designed for noisy back-of-pack
/// Food & Cosmetic labels.
///
/// Pipeline:
/// 1. Normalize line breaks, hyphenated wraps, and OCR artifacts.
/// 2. Locate the ingredient block using header keywords (`Ingredients:`,
///    `Contains:`, `Composition:`, `INCI:`, etc.).
/// 3. Trim trailing non-ingredient sections (nutrition facts, warnings, dates).
/// 4. Split on top-level separators while respecting parentheses so items like
///    `Vegetable Oil (Palm, Soybean)` or `Water (Aqua)` stay intact.
/// 5. Normalize spacing, strip footnote noise, remove junk tokens, and dedupe
///    while preserving descending concentration order.
class IngredientParser {
  const IngredientParser._();

  /// Header markers indicating where the ingredient list begins, including
  /// common OCR misreads such as `mgredients:`, `lngredients:`, `Ingredlents:`.
  static final RegExp _startHeaderRegex = RegExp(
    r'\b(?:active\s+[il1|m]?n?gred[il1]ents?|inactive\s+[il1|m]?n?gred[il1]ents?|other\s+[il1|m]?n?gred[il1]ents?|[il1|m]?n?gred[il1]ents?\s+list|(?:in|m|ln|1n|rn)gred[il1]ents?|composition|made\s+with|inci(?:\s+list)?|contains)\s*[:;.\-–—]?\s*',
    caseSensitive: false,
  );

  /// Allergen disclosure block regex (captured separately for safety banners).
  static final RegExp _allergenHeaderRegex = RegExp(
    r'(?:allergen\s+(?:info(?:rmation)?|advice|warning|statement)\s*[:;\-]?|may\s+contain\s*[:;\-]?)\s*([^.\n]{3,140})',
    caseSensitive: false,
  );

  /// Section markers indicating where the ingredient list typically ends.
  static final RegExp _endSectionRegex = RegExp(
    r'(?:^|\s|\.\s+)(?:'
    r'nutrition(?:al)?\s+(?:facts?|information|info|values?|panel)|'
    r'serving\s+size\b|'
    r'per\s+100\s*g\b|'
    r'allergen\s+(?:info(?:rmation)?|advice|warning|statement)|'
    r'may\s+contain\b|'
    r'directions?(?:\s+for\s+use)?\s*[:\-]|'
    r'how\s+to\s+use\s*[:\-]|'
    r'storage\s*(?:instructions?)?\s*[:\-]|'
    r'store\s+in\s+(?:a\s+)?(?:cool|dry)|'
    r'keep\s+away\s+from\b|'
    r'keep\s+out\s+of\s+(?:the\s+)?reach\s+of\s+children|'
    r'for\s+external\s+use\s+only|'
    r'warnings?\s*[:\-]|'
    r'caution\s*[:\-]|'
    r'manufactured\s+by\b|'
    r'distributed\s+by\b|'
    r'marketed\s+by\b|'
    r'packed\s+by\b|'
    r'mfd\.?\s*(?:by|date)\b|'
    r'best\s+before\b|'
    r'use\s+by\b|'
    r'expiry\b|'
    r'exp\.?\s*date\b|'
    r'net\s+(?:wt\.?|weight|vol\.?|content|qty\.?)|'
    r'batch\s*(?:no\.?|number)|'
    r'lot\s*(?:no\.?|number)|'
    r'mrp\b|'
    r'fssai\b|'
    r'jssal\b|'
    r'country\s+of\s+origin\b|'
    r'customer\s+care\b'
    r')',
    caseSensitive: false,
  );

  static final RegExp _noiseTokenRegex = RegExp(
    r'\b(?:fssai|jssal|jssa1|lic\.?\s*no|license|lot\s*no|batch\s*no|mfg|mfd|exp\.?\s*date|best\s*before|mrp|rs\.?\s*\d|inr|net\s*wt|serving\s*size|servings?\s*per|per\s+serving|per\s+100\s*g|approx\.?\s*values?|typical\s*values?|%\s*rda|gda|nutrition(?:al)?|calories|kcal|energy\s*\d|total\s+fat|trans\s*fat|saturated\s*fat|monounsaturated|polyunsaturated|cholesterol|carbohydrate|dietary\s+fiber|total\s+sugars?|protein\s*\d|calcium\s*\d|iron\s*\d|store\s+in|keep\s+away|transfer\s+the\s+content|airtight|customer\s+care|consumer\s+care|proprietary\s+food|vegetarian|non[\-\s]?veg|no\s+added\s+preservatives|trans\s+fat\s+free|recycle|trademark|pvt\.?\s*ltd|private\s+limited|limited|visit\s+us|www\.|https?://|other\s*\$)\b',
    caseSensitive: false,
  );

  static final RegExp _dateLikeRegex = RegExp(
    r'\b\d{1,2}[./\-]\d{1,2}[./\-]\d{2,4}\b',
  );

  static final RegExp _longDigitCodeRegex = RegExp(r'\d{6,}');

  static final RegExp _priceRegex = RegExp(r'[\$₹€£]\s*\d+');

  /// Common OCR misspellings seen on glossy/curved food & cosmetic labels.
  static final List<(RegExp, String)> _ocrTypoReplacements = [
    (RegExp(r'\bpalm\s+ojl\b', caseSensitive: false), 'Palm Oil'),
    (RegExp(r'\bvegez?ble\b', caseSensitive: false), 'Vegetable'),
    (RegExp(r'\beoie\b', caseSensitive: false), 'Edible'),
    (RegExp(r'\bwhet\b', caseSensitive: false), 'Wheat'),
    (RegExp(r'\bpgar\b', caseSensitive: false), 'Sugar'),
    (RegExp(r'\bfour\s*\(\s*atta\s*\)', caseSensitive: false), 'Flour (Atta)'),
    (RegExp(r'\boj[l1]\b', caseSensitive: false), 'Oil'),
    (RegExp(r'\b(?:in|m|ln|1n|rn)gred[il1]ents?\s*[:;\-]\s*', caseSensitive: false), ''),
    // Strip impossible percentages > 100% (e.g., "5695%" from lost decimal point).
    (RegExp(r'\b(?:[1-9]\d{2,}|10[1-9]|1[1-9]\d)\s*%'), ''),
    // Split common un-comma'd OCR runs without affecting normal bracketed lists.
    (RegExp(r'\bWheat\s+Flour\s+Sugar\b', caseSensitive: false), 'Wheat Flour, Sugar'),
    (RegExp(r'\bWheat\s+Sugar\b', caseSensitive: false), 'Wheat, Sugar'),
    (RegExp(r'\bSugar\s+Edible\s+Vegetable\s+Oil\b', caseSensitive: false), 'Sugar, Edible Vegetable Oil'),
    (RegExp(r'\bSugar\s+Vegetable\s+Oil\b', caseSensitive: false), 'Sugar, Vegetable Oil'),
    (RegExp(r'\bSugar\s+Palm\s+Oil\b', caseSensitive: false), 'Sugar, Palm Oil'),
    (RegExp(r'\bVegetable\s+Oil\s+Palm\s+Oil\b', caseSensitive: false), 'Vegetable Oil, Palm Oil'),
  ];

  /// Returns `true` when [token] looks like packaging metadata / OCR garbage
  /// (FSSAI license numbers, lot codes, dates, prices, serving sizes, etc.)
  /// rather than a real food or cosmetic ingredient.
  /// Shared with `ScoringEngine` so garbage never reaches LiteRT.
  static bool isLikelyNoiseToken(String token) {
    final trimmed = token.trim();
    if (trimmed.isEmpty) return true;
    if (!RegExp(r'[A-Za-z]').hasMatch(trimmed)) return true;

    if (_noiseTokenRegex.hasMatch(trimmed)) return true;
    if (_dateLikeRegex.hasMatch(trimmed)) return true;
    if (_longDigitCodeRegex.hasMatch(trimmed)) return true;
    if (_priceRegex.hasMatch(trimmed)) return true;
    if (trimmed.contains('@') || RegExp(r'\+91[\s\-]?\d{4,}').hasMatch(trimmed)) {
      return true;
    }
    // Reject nutrition measurement tokens like "Energy 512 kcal", "Sodium 320mg", "Fat 18g".
    if (RegExp(r'\b\d+(?:\.\d+)?\s*(?:kcal|kj|mg|mcg)\b', caseSensitive: false)
            .hasMatch(trimmed) ||
        RegExp(r'^(?:fat|sodium|sugars?|salt|fiber|fibre|protein|energy|carbs?|potassium|cholesterol)\s+\d+(?:\.\d+)?\s*(?:g|mg|mcg|kcal)\b',
                caseSensitive: false)
            .hasMatch(trimmed)) {
      return true;
    }

    // Very short non-vitamin single letters.
    if (trimmed.length == 1 && !RegExp(r'^[A-Ea-eKk]$').hasMatch(trimmed)) {
      return true;
    }

    // Tokens dominated by digits/code punctuation (like "11:3 J526/NA").
    final letterCount = RegExp(r'[A-Za-z]').allMatches(trimmed).length;
    final digitCount = RegExp(r'\d').allMatches(trimmed).length;
    final slashColonCount = RegExp(r'[:/\\]').allMatches(trimmed).length;
    if (digitCount >= 4 && digitCount >= letterCount) return true;
    if (slashColonCount >= 2 && digitCount >= 2) return true;
    if (RegExp(r'^\d{1,2}:\d{1,2}\s+[A-Z0-9/]+', caseSensitive: false)
        .hasMatch(trimmed)) {
      return true;
    }

    final lower = trimmed.toLowerCase();
    if (lower == 'none' ||
        lower == 'other' ||
        lower == 'etc' ||
        lower == 'tent' ||
        lower == 'na' ||
        lower == 'n/a' ||
        lower == 'see below' ||
        lower == 'see pack') {
      return true;
    }

    return false;
  }

  static final RegExp _leadingQualifierRegex = RegExp(
    r'^(?:and/or|and|or|plus|less\s+than\s+\d+(?:\.\d+)?%\s*(?:of)?|contains\s+\d+(?:\.\d+)?%\s*or\s*less\s*(?:of)?|also\s+contains)\s*[:\-]?\s*',
    caseSensitive: false,
  );

  /// Full parse pipeline from raw ML Kit OCR text.
  static IngredientParseResult parse(String rawOcrText) {
    final preCleaned = _cleanRawOcrText(rawOcrText);
    if (preCleaned.isEmpty) {
      return IngredientParseResult(
        rawText: rawOcrText,
        extractedBlock: '',
        ingredients: const [],
        foundHeader: false,
      );
    }

    final allergenNotice = _extractAllergenNotice(preCleaned);
    final (String block, bool foundHeader) = _extractIngredientBlock(preCleaned);
    final typoFixed = _applyOcrTypoFixes(block);
    final normalizedBlock = _cleanBlockPunctuation(typoFixed);
    final items = splitAndNormalize(normalizedBlock);

    return IngredientParseResult(
      rawText: rawOcrText,
      extractedBlock: items.isNotEmpty ? items.join(', ') : normalizedBlock,
      ingredients: items,
      foundHeader: foundHeader,
      allergenNotice: allergenNotice,
    );
  }

  /// Extracts an allergen disclosure line (e.g., "Contains Wheat, Milk, Soy")
  /// separately so it can be displayed in a dedicated safety banner.
  static String? _extractAllergenNotice(String text) {
    final match = _allergenHeaderRegex.firstMatch(text);
    if (match == null) return null;
    var notice = (match.group(1) ?? '').trim();
    final stopMatch = _endSectionRegex.firstMatch(notice);
    if (stopMatch != null && stopMatch.start > 3) {
      notice = notice.substring(0, stopMatch.start).trim();
    }
    notice = notice.replaceAll(RegExp(r'^[:;\-,\s]+|[,;\-\s]+$'), '').trim();
    return notice.length >= 3 ? notice : null;
  }

  static String _applyOcrTypoFixes(String input) {
    var text = input;
    for (final (regex, replacement) in _ocrTypoReplacements) {
      if (replacement.contains(r'$1')) {
        text = text.replaceAllMapped(regex, (m) {
          return replacement
              .replaceAll(r'$1', m.group(1) ?? '')
              .replaceAll(r'$2', m.group(2) ?? '');
        });
      } else {
        text = text.replaceAll(regex, replacement);
      }
    }
    return text.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
  }

  /// Re-parses user-edited text from the Edit/Verify sheet without trying to
  /// re-strip headers aggressively if the user already trimmed the block.
  static List<String> parseEditedText(String editedText) {
    final cleaned = _cleanBlockPunctuation(_cleanRawOcrText(editedText));
    final withoutLeadingHeader =
        cleaned.replaceFirst(_startHeaderRegex, '').trim();
    return splitAndNormalize(
      withoutLeadingHeader.isNotEmpty ? withoutLeadingHeader : cleaned,
    );
  }

  /// Splits a cleaned ingredient block into individual normalized ingredient names.
  static List<String> splitAndNormalize(String block) {
    if (block.trim().isEmpty) return const [];

    final normalizedSeparators = _normalizeTopLevelSeparators(block);
    final rawTokens = _splitRespectingParentheses(normalizedSeparators);

    final seen = <String>{};
    final result = <String>[];

    for (final raw in rawTokens) {
      final token = _normalizeIngredientToken(raw);
      if (token == null) continue;

      final key = _dedupeKey(token);
      if (seen.add(key)) {
        result.add(token);
      }
    }

    return result;
  }

  /// Stage 1: Clean line wraps, invisible chars, bullets, and OCR noise symbols.
  static String _cleanRawOcrText(String input) {
    var text = input;

    // Normalize smart quotes, dashes, and invisible unicode characters.
    text = text
        .replaceAll('\u00A0', ' ')
        .replaceAll('\u200B', '')
        .replaceAll('\uFEFF', '')
        .replaceAll(RegExp(r'[“”„]'), '"')
        .replaceAll(RegExp(r"[‘’‚`´]"), "'")
        .replaceAll(RegExp(r'[–—―]'), '-');

    // Join words broken across lines with a trailing hyphen (e.g., "so-\ndium").
    text = text.replaceAllMapped(
      RegExp(r'([A-Za-z])-\s*[\r\n]+\s*([A-Za-z])'),
      (m) => '${m.group(1)}${m.group(2)}',
    );

    // Replace line breaks and tabs with single spaces.
    text = text.replaceAll(RegExp(r'[\r\n\t]+'), ' ');

    // Remove common bullet glyphs and OCR-garbled trademark/symbol noise.
    text = text.replaceAll(
      RegExp(r'[•·▪■◆►●◦‣∙※†‡®™©§~^\\|`_<>]+'),
      ', ',
    );

    // Remove stray asterisks/daggers often used as organic/footnote markers.
    text = text.replaceAll(RegExp(r'[\*#]+'), '');

    // Collapse repeated whitespace.
    text = text.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    return text;
  }

  /// Stage 2: Extract substring between ingredient header and next label section.
  static (String, bool) _extractIngredientBlock(String text) {
    final matches = _startHeaderRegex.allMatches(text).toList();
    String candidate = text;
    bool foundHeader = false;

    if (matches.isNotEmpty) {
      // Prefer "Active Ingredients" or the first explicit "Ingredients:"/"Composition:"
      // header that actually has a colon/delimiter or substantial content after it.
      RegExpMatch chosen = matches.first;
      for (final match in matches) {
        final matchedStr = match.group(0) ?? '';
        if (matchedStr.contains(':') ||
            matchedStr.contains(';') ||
            matchedStr.contains('-')) {
          chosen = match;
          break;
        }
      }

      // Include text after the matched header.
      final afterHeader = text.substring(chosen.end).trim();
      if (afterHeader.length >= 3) {
        candidate = afterHeader;
        foundHeader = true;
      }
    }

    // Trim trailing non-ingredient sections (nutrition table, storage, warnings, etc.).
    final endMatch = _endSectionRegex.firstMatch(candidate);
    if (endMatch != null && endMatch.start > 8) {
      candidate = candidate.substring(0, endMatch.start).trim();
    }

    return (candidate, foundHeader);
  }

  /// Stage 3: Clean punctuation glitches while keeping decimals & formulas intact.
  static String _cleanBlockPunctuation(String input) {
    var text = input;

    // Remove spaces before punctuation, ensure space after comma/colon/semicolon.
    text = text.replaceAllMapped(
      RegExp(r'\s+([,.;:)\]])'),
      (m) => m.group(1)!,
    );
    text = text.replaceAllMapped(
      RegExp(r'([(\[])\s+'),
      (m) => m.group(1)!,
    );

    // Fix merged/repeated separators like ",," ";;" ".." ",."
    text = text.replaceAll(RegExp(r'[,;]{2,}'), ',');
    text = text.replaceAll(RegExp(r',\s*\.|\.\s*,'), ',');
    text = text.replaceAll(RegExp(r'\.{2,}'), '.');

    // Normalize space after commas when not between digits (e.g., "1,000").
    text = text.replaceAllMapped(
      RegExp(r',([A-Za-z(])'),
      (m) => ', ${m.group(1)}',
    );

    // Normalize curly braces to parentheses if OCR misread them.
    text = text.replaceAll('{', '(').replaceAll('}', ')');

    // Collapse multiple spaces and strip stray leading/trailing separators.
    text = text.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    text = text.replaceAll(RegExp(r'^[,;:.(\-\s]+'), '');
    text = text.replaceAll(RegExp(r'[,;:\s]+$'), '');

    return text;
  }

  /// Converts semicolons and list-separating slash/period delimiters outside
  /// parentheses into commas so splitting stays consistent.
  static String _normalizeTopLevelSeparators(String input) {
    final buffer = StringBuffer();
    int depth = 0;

    for (int i = 0; i < input.length; i++) {
      final ch = input[i];
      if (ch == '(' || ch == '[') {
        depth++;
        buffer.write(ch);
      } else if (ch == ')' || ch == ']') {
        if (depth > 0) depth--;
        buffer.write(ch);
      } else if (depth == 0 && ch == ';') {
        buffer.write(',');
      } else if (depth == 0 && ch == '.') {
        // Treat period as a separator only when followed by whitespace and a
        // capital letter (or end of string), preserving decimals like "2.5%".
        final prevIsDigit = i > 0 && _isDigit(input.codeUnitAt(i - 1));
        final nextIsDigit =
            i + 1 < input.length && _isDigit(input.codeUnitAt(i + 1));
        final nextIsEnd = i == input.length - 1;
        final followedBySpaceCap = i + 2 < input.length &&
            input[i + 1] == ' ' &&
            _isUpperCase(input.codeUnitAt(i + 2));

        if (!prevIsDigit && !nextIsDigit && (nextIsEnd || followedBySpaceCap)) {
          buffer.write(',');
        } else {
          buffer.write(ch);
        }
      } else {
        buffer.write(ch);
      }
    }

    return buffer.toString();
  }

  /// Splits on commas that occur outside `(...)` or `[...]`.
  static List<String> _splitRespectingParentheses(String input) {
    final tokens = <String>[];
    final current = StringBuffer();
    int depth = 0;

    for (int i = 0; i < input.length; i++) {
      final ch = input[i];
      if (ch == '(' || ch == '[') {
        depth++;
        current.write(ch);
      } else if (ch == ')' || ch == ']') {
        if (depth > 0) depth--;
        current.write(ch);
      } else if (ch == ',' && depth == 0) {
        tokens.add(current.toString());
        current.clear();
      } else {
        current.write(ch);
      }
    }

    if (current.isNotEmpty) {
      tokens.add(current.toString());
    }

    return tokens;
  }

  /// Final per-ingredient normalization & junk filtering.
  static String? _normalizeIngredientToken(String raw) {
    var token = _applyOcrTypoFixes(raw.trim());
    if (token.isEmpty) return null;

    // Strip trailing nutrition merge fragments if a two-column line leaked through.
    final servingIdx =
        token.indexOf(RegExp(r'\(\s*\d+(?:\.\d+)?\s*serving\s+size', caseSensitive: false));
    if (servingIdx > 2) {
      token = token.substring(0, servingIdx).trim();
    }

    // Strip leading conjunctions / qualifier lead-ins (e.g., "and", "less than 2% of").
    token = token.replaceFirst(_leadingQualifierRegex, '').trim();

    // Strip stray outer quotes or trailing punctuation.
    token = token.replaceAll(RegExp(r'^["\x27,.;:\-\s]+'), '');
    token = token.replaceAll(RegExp(r'["\x27,.;:\-\s]+$'), '');

    // Balance dangling unmatched parenthesis caused by cropped label edges.
    final openCount = '('.allMatches(token).length;
    final closeCount = ')'.allMatches(token).length;
    if (openCount > closeCount) {
      token = '$token${')' * (openCount - closeCount)}';
    } else if (closeCount > openCount) {
      token = token.replaceFirst(RegExp(r'\)+\s*$'), '');
    }

    // Collapse internal extra whitespace.
    token = token.replaceAll(RegExp(r'\s{2,}'), ' ').trim();

    // Filter out empty, punctuation-only, or metadata/license OCR garbage.
    if (isLikelyNoiseToken(token)) return null;

    // Clean sentence-style capitalization only if entirely lowercase.
    final lower = token.toLowerCase();
    if (token == lower && token.length > 2) {
      token = '${token[0].toUpperCase()}${token.substring(1)}';
    }

    return token;
  }

  /// Normalizes a token for duplicate detection (strips percentages and stray
  /// punctuation) while leaving the display token unchanged.
  static String _dedupeKey(String token) {
    var key = token.toLowerCase().trim();
    key = key.replaceAll(RegExp(r'\(\s*\d+(?:\.\d+)?%\s*\)'), ' ');
    key = key.replaceAll(RegExp(r'\b\d+(?:\.\d+)?%(?!\w)'), ' ');
    key = key.replaceAll(RegExp(r'[^a-z0-9\-\s]'), ' ');
    key = key.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    return key.isNotEmpty ? key : token.toLowerCase();
  }

  static bool _isDigit(int codeUnit) => codeUnit >= 48 && codeUnit <= 57;
  static bool _isUpperCase(int codeUnit) => codeUnit >= 65 && codeUnit <= 90;
}
