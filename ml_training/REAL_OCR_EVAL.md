# Real OCR Evaluation Guide

The existing `ml_training/ocr_lines_val_real.csv` uses Open Food/Beauty Facts
text with **synthetic bounding boxes** and templated headers—and it has **0
`allergen_notice` samples** (only 1 of 136 fetched products had
`allergens_from_ingredients` populated).

To measure real-world accuracy on actual phone camera photos:

1. Capture 20–30 back-of-pack photos covering:
   - Food snacks/biscuits (include Nutrition Facts side-by-side and "No Added Sugar" claims)
   - Foods with explicit `Allergen Information: Contains ...` lines
   - Skincare/haircare INCI lists (include "Paraben-Free" claims and usage directions)
   - At least a few curved, glossy, or dim photos
2. Dump the ML Kit lines from each scan using
   `MlKitOcrService.formatOcrLinesCsv(sampleId, lines)` (exact CSV format matching
   `ml_training/real_ocr_eval_template.csv`).
3. Fill in the `label` column for every line using one of:
   - `ingredient_header`
   - `ingredient_body`
   - `allergen_notice`
   - `nutrition`
   - `marketing_claim`
   - `directions_noise`
4. Run the evaluation harness:
   ```powershell
   ml_training\.venv\Scripts\python.exe ml_training\eval_real_ocr.py --csv ml_training\real_ocr_eval.csv
   ```

The script reports:
- Per-class precision, recall, F1, and explicit **MISSING (n=0)** warnings
- Full 6×6 confusion matrix
- Per-photo ingredient recall, allergen recall, and non-ingredient leakage rate
- Neutral / zeroed / adversarial bounding-box ablation to catch layout overfitting
