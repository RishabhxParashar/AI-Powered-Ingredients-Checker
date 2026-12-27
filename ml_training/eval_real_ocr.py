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
import re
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

# Exact mirrors of TfliteLineClassifierService guardrails in Dart.
HARD_NOISE_GUARD = re.compile(
    r"\b(?:fssai|jssal|jssa1|mrp\b|batch\s*(?:no|number)|lot\s*(?:no|number)|"
    r"best\s+before|expiry|exp\.?\s*date|customer\s+care|www\.|https?://|"
    r"proprietary\s+food|registered\s+(?:mark|trademark)|"
    r"manufactur(?:ing|ed)\s+(?:unit|by)|tacturing\s+unit)\b",
    re.IGNORECASE,
)
HARD_BODY_CLAUSE_GUARD = re.compile(
    r"\b(?:added\s+to\s+preserve\s+freshness|to\s+maintain\s+freshness|"
    r"to\s+prevent\s+caking|to\s+retain\s+moisture|"
    r"contains\s+(?:less\s+than\s+2%|2%\s+or\s+less)\s+of|"
    r"emulsifier\s+of\s+vegetable\s+origin|flour\s+treatment\s+agent)\b",
    re.IGNORECASE,
)
NUTRITION_UNIT_GUARD = re.compile(r"\b\d+(?:\.\d+)?\s*(?:kcal|kj|mg|mcg|g)\b", re.IGNORECASE)
GARBLED_NOISE_CHARS = re.compile(r"[\\^~§`|]")
NON_ASCII_CHAR = re.compile(r"[^\x00-\x7F]")
ADDITIVE_CODE_HINT = re.compile(r"\b(?:e|ins)\s*\d{3,4}[a-z]?\b", re.IGNORECASE)


def is_garbled_ocr_noise(text: str) -> bool:
    trimmed = text.strip()
    if len(trimmed) < 6 or ADDITIVE_CODE_HINT.search(trimmed):
        return False
    weird = len(GARBLED_NOISE_CHARS.findall(trimmed))
    non_ascii = len(NON_ASCII_CHAR.findall(trimmed))
    if weird >= 1 and "," not in trimmed:
        return True
    if non_ascii >= 2 and "," not in trimmed:
        return True
    return False
HARD_ALLERGEN_GUARD = re.compile(
    r"^(?:allergen\s+(?:info(?:rmation)?|advice|warning|statement)|allergy\s+warning|may\s+contain\b)",
    re.IGNORECASE,
)
HARD_NEGATION_CLAIM_GUARD = re.compile(
    r"\b(?:no\s+added\s+sugars?|sugar[\s\-]?free|paraben[\s\-]?free|sulfate[\s\-]?free|"
    r"sulphate[\s\-]?free|gluten[\s\-]?free|dairy[\s\-]?free|"
    r"free\s+from\s+(?:sls|sles|parabens?|sulfates?|sulphates?))\b",
    re.IGNORECASE,
)


def smooth_sequence(
    rows: list[dict],
    probs: np.ndarray,
    min_confidence: float = 0.55,
) -> np.ndarray:
    """Mirror `TfliteLineClassifierService.smoothSequence` grouped per sample_id."""
    by_sample: dict[str, list[int]] = collections.defaultdict(list)
    for idx, row in enumerate(rows):
        by_sample[row["sample_id"]].append(idx)

    out_preds = np.argmax(probs, axis=1).copy()
    hdr_id = LABEL_TO_ID["ingredient_header"]
    body_id = LABEL_TO_ID["ingredient_body"]
    mkt_id = LABEL_TO_ID["marketing_claim"]
    nutr_id = LABEL_TO_ID["nutrition"]
    noise_id = LABEL_TO_ID["directions_noise"]

    for idxs in by_sample.values():
        labels: list[int] = []
        confs: list[float] = []
        for i in idxs:
            text = rows[i]["text"].strip()
            pred = int(np.argmax(probs[i]))
            conf = float(probs[i][pred])
            if HARD_ALLERGEN_GUARD.search(text):
                pred, conf = ALLERGEN_ID, 0.99
            elif HARD_NOISE_GUARD.search(text) or is_garbled_ocr_noise(text):
                pred, conf = noise_id, 0.99
            elif HARD_BODY_CLAUSE_GUARD.search(text):
                pred, conf = body_id, 0.96
            elif HARD_NEGATION_CLAIM_GUARD.search(text) and "," not in text:
                pred, conf = mkt_id, 0.95
            labels.append(pred)
            confs.append(conf)

        smoothed = list(labels)
        m = len(idxs)
        for pos in range(m):
            cur, conf = labels[pos], confs[pos]
            prev_is_ing = pos > 0 and labels[pos - 1] in INGREDIENT_IDS
            next_is_ing = pos + 1 < m and labels[pos + 1] in INGREDIENT_IDS
            prev_strong = prev_is_ing and confs[pos - 1] >= min_confidence
            next_strong = next_is_ing and confs[pos + 1] >= min_confidence
            if cur in (mkt_id, nutr_id, noise_id):
                prev_is_header = pos > 0 and labels[pos - 1] == hdr_id and confs[pos - 1] >= min_confidence
                low_conf_after_header = (
                    prev_is_header
                    and cur == nutr_id
                    and conf < min_confidence
                    and not NUTRITION_UNIT_GUARD.search(rows[idxs[pos]]["text"])
                )
                if conf < min_confidence and ((prev_strong and next_strong) or low_conf_after_header):
                    smoothed[pos] = body_id
            elif cur in (hdr_id, body_id) and conf < min_confidence:
                if not prev_is_ing and not next_is_ing:
                    smoothed[pos] = noise_id

        for pos, i in enumerate(idxs):
            out_preds[i] = smoothed[pos]

    return out_preds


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
    y_pred_raw = np.argmax(probs, axis=1)
    y_pred_smoothed = smooth_sequence(rows, probs)

    print_metrics(f"RAW Model: {args.csv.name}", y_eval, y_pred_raw)
    print_metrics(f"SMOOTHED (Production Pipeline): {args.csv.name}", y_eval, y_pred_smoothed)
    print_confusion_matrix(y_eval, y_pred_smoothed)
    print_region_summary(rows, y_eval, y_pred_smoothed)
    run_bbox_ablation(x_eval, y_eval, predict_batch)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
