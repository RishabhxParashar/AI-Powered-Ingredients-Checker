# PureCheck — AI-Powered Ingredients Checker

Offline-first Flutter app for scanning and scoring **food** and **cosmetic/skincare** ingredient labels directly on-device using Google ML Kit OCR, a curated SQLite dictionary, and quantized TensorFlow Lite / LiteRT models.

## Architecture

- **Camera & OCR (`lib/data/services/mlkit_ocr_service.dart`, `MainActivity.kt`):**
  - 3-pass OCR: raw image → native Android contrast/sharpen pass (`purecheck/vision`) → ROI zoom crop.
  - On-device quantized line classifier (`assets/models/line_classifier.tflite`) + deterministic sequence smoothing separates ingredients and allergen notices from nutrition tables, marketing claims, and packaging noise.
- **Curated offline dictionary (`assets/data/ingredients_seed.json`):**
  - **1,282** curated records (`645` food, `637` cosmetic), loaded into SQLite (`ingredients` table, schema v6).
  - Provenance-isolated: unverified heuristic suggestions stay in `learned_ingredients` and never impersonate curated dictionary matches.
- **Hybrid scoring (`lib/data/services/scoring_engine.dart`):**
  - Exact/alias lookup → Levenshtein fuzzy matching → adaptive prototype memory → quantized ingredient classifier (`assets/models/ingredient_classifier.tflite`) fallback.
  - Category-specific concern weights (`lib/data/services/category_rule_weights.dart`) and personal avoid alerts.

## Development & Verification

```powershell
# Static analysis & tests
dart analyze lib test
flutter test

# Regenerate curated JSON seed asset
ml_training\.venv\Scripts\python.exe ml_training\build_seed_json.py

# Evaluate line classifier on real OCR dumps (see ml_training/REAL_OCR_EVAL.md)
ml_training\.venv\Scripts\python.exe ml_training\eval_real_ocr.py --csv ml_training\real_ocr_eval_winocr.csv
```

## Known Limitations / Next Steps

- **Line classifier real-world accuracy:** Currently **87.50%** (`40%` noise leakage) on the small 32-line Windows OCR benchmark (`real_ocr_eval_winocr.csv`); `allergen_notice` and `nutrition` still need labeled real phone ML Kit scans (`PURECHECK_OCR_CSV_BEGIN/END` logs in debug builds).
- **Ingredient classifier:** ~75.5% validation accuracy on 1,550 curated rows (confidence-gated at `0.70`).
- **Release signing:** Add `android/key.properties` and a release keystore before Play Store uploads (release builds fall back to debug keys when absent).
- **Seed descriptions:** The 1,177 entries imported from `ingredient_dataset.csv` use safe generic reasons and flat weights (`+4 / -4 / -9`) that can be enriched over time.
