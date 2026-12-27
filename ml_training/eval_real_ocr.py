"""Evaluate PureCheck's quantized line_classifier.tflite on real ML Kit OCR dumps.

Expected CSV schema (header required):
  sample_id,text,label,y_center,height,width,left

Where:
  - sample_id: identifier per scanned photo (e.g., biscuit_01, serum_02)
  - text: exact line text returned by ML Kit
  - label: one of ingredient_header, ingredient_body, allergen_notice,
           nutrition, marketing_claim, directions_noise
  - y_center, height, width, left: normalized [0, 1] bounding-box coordinates
    (emitted automatically by MlKitOcrService.formatOcrLinesCsv)

Usage:
  python ml_training/eval_real_ocr.py --csv ml_training/my_real_scans.csv
"""

from __future__ import annotations

import argparse
import collections
import csv
import sys
from pathlib import Path

import numpy as np
import tensorflow as tf

SCRIPT_DIR = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIR))

from train_line_classifier import (  # noqa: E402
    LABEL_TO_ID,
    LABELS,
    TFLITE_PATH,
    print_metrics,
    run_bbox_ablation,
    vectorize_line,
)

INGREDIENT_IDS = {LABEL_TO_ID["ingredient_header"], LABEL_TO_ID["ingredient_body"]}
ALLERGEN_ID = LABEL_TO_ID["allergen_notice"]


def load_eval_csv(path: Path) -> tuple[np.ndarray, np.ndarray, list[dict]]:
    if not path.exists():
        raise FileNotFoundError(f"CSV not found: {path}")

    rows: list[dict] = []
    invalid_labels: list[tuple[int, str]] = []

    with path.open("r", encoding="utf-8", newline="") as f:
        reader = csv.DictReader(f)
        required = {"text", "label"}
        fieldnames = set(reader.fieldnames or [])
        missing_cols = required - fieldnames
        if missing_cols:
            raise ValueError(f"Missing required CSV columns: {sorted(missing_cols)}")

        for line_no, raw in enumerate(reader, start=2):
            text = (raw.get("text") or "").strip()
            label = (raw.get("label") or "").strip()
            if not text and not label:
                continue
            if label not in LABEL_TO_ID:
                invalid_labels.append((line_no, label))
                continue
            rows.append(
                {
                    "sample_id": (raw.get("sample_id") or "default").strip() or "default",
                    "text": text,
                    "label": label,
                    "y_center": float(raw.get("y_center") or 0.5),
                    "height": float(raw.get("height") or 0.04),
                    "width": float(raw.get("width") or 0.6),
                    "left": float(raw.get("left") or 0.05),
                }
            )

    if invalid_labels:
        preview = ", ".join(f"line {ln}: {lbl!r}" for ln, lbl in invalid_labels[:5])
        raise ValueError(
            f"Found {len(invalid_labels)} invalid label(s) ({preview}). "
            f"Allowed: {LABELS}"
        )

    if not rows:
        raise ValueError(
            f"No labeled OCR rows found in {path}. "
            "See ml_training/REAL_OCR_EVAL.md for collection instructions."
        )

    x = np.stack(
        [
            vectorize_line(r["text"], r["y_center"], r["height"], r["width"], r["left"])
            for r in rows
        ],
        axis=0,
    )
    y = np.array([LABEL_TO_ID[r["label"]] for r in rows], dtype=np.int32)
    return x, y, rows


def print_confusion_matrix(y_true: np.ndarray, y_pred: np.ndarray) -> None:
    short = ["hdr", "body", "allg", "nutr", "mkt", "nois"]
    print("\n=== Confusion Matrix (rows=true, cols=pred) ===")
    header = "       " + " ".join(f"{s:>5s}" for s in short)
    print(header)
    for i, s in enumerate(short):
        counts = [int(np.sum((y_true == i) & (y_pred == j))) for j in range(len(LABELS))]
        row_str = " ".join(f"{c:5d}" for c in counts)
        print(f"  {s:<4s} {row_str}")


def print_region_summary(rows: list[dict], y_true: np.ndarray, y_pred: np.ndarray) -> None:
    by_sample: dict[str, list[int]] = collections.defaultdict(list)
    for idx, row in enumerate(rows):
        by_sample[row["sample_id"]].append(idx)

    total_ing = 0
    kept_ing = 0
    total_non_ing = 0
    leaked_non_ing = 0
    total_allg = 0
    kept_allg = 0

    for idxs in by_sample.values():
        for i in idxs:
            yt, yp = int(y_true[i]), int(y_pred[i])
            if yt in INGREDIENT_IDS:
                total_ing += 1
                if yp in INGREDIENT_IDS:
                    kept_ing += 1
            elif yt == ALLERGEN_ID:
                total_allg += 1
                if yp == ALLERGEN_ID:
                    kept_allg += 1
            else:
                total_non_ing += 1
                if yp in INGREDIENT_IDS:
                    leaked_non_ing += 1

    print(f"\n=== End-to-End Region Summary ({len(by_sample)} sample(s)) ===")
    if total_ing:
        print(f"  Ingredient recall      : {kept_ing}/{total_ing} ({kept_ing / total_ing:.1%})")
    if total_non_ing:
        print(
            f"  Non-ingredient leakage : {leaked_non_ing}/{total_non_ing} "
            f"({leaked_non_ing / total_non_ing:.1%})"
        )
    if total_allg:
        print(f"  Allergen recall        : {kept_allg}/{total_allg} ({kept_allg / total_allg:.1%})")
    else:
        print("  Allergen recall        : MISSING (0 allergen lines in eval set)")


def main() -> int:
    parser = argparse.ArgumentParser(description="Evaluate line_classifier.tflite on real OCR lines.")
    parser.add_argument("--csv", type=Path, required=True, help="Path to labeled OCR lines CSV.")
    parser.add_argument("--model", type=Path, default=TFLITE_PATH, help="Path to .tflite model.")
    args = parser.parse_args()

    try:
        x_eval, y_eval, rows = load_eval_csv(args.csv)
    except Exception as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1

    interpreter = tf.lite.Interpreter(model_path=str(args.model))
    interpreter.allocate_tensors()
    in_det = interpreter.get_input_details()[0]
    out_det = interpreter.get_output_details()[0]

    def predict_batch(x_mat: np.ndarray) -> np.ndarray:
        preds = []
        for row in x_mat:
            interpreter.set_tensor(in_det["index"], row.reshape(1, -1))
            interpreter.invoke()
            preds.append(interpreter.get_tensor(out_det["index"])[0])
        return np.array(preds, dtype=np.float32)

    probs = predict_batch(x_eval)
    y_pred = np.argmax(probs, axis=1)

    print_metrics(f"Eval: {args.csv.name}", y_eval, y_pred)
    print_confusion_matrix(y_eval, y_pred)
    print_region_summary(rows, y_eval, y_pred)
    run_bbox_ablation(x_eval, y_eval, predict_batch)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
