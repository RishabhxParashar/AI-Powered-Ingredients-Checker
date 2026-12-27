"""Train & export a quantized TFLite line-level OCR classifier for PureCheck.

Classifies each ML Kit OCR line into one of 6 classes:
  - ingredient_header
  - ingredient_body
  - allergen_notice
  - nutrition
  - marketing_claim
  - directions_noise

Feature vector (2064 float32):
  - [0..2047]    FNV-1a 32-bit signed feature hash (word unigrams, bigrams, char 3-4 grams), L2-normalized
  - [2048..2063] 16 dense structural & bounding-box layout features in [0, 1]

Outputs:
  - assets/models/line_classifier.tflite
  - assets/models/line_classifier_metadata.json (includes golden_samples for Dart parity tests)
"""

from __future__ import annotations

import csv
import json
import math
import re
from pathlib import Path

import numpy as np
import tensorflow as tf

ROOT = Path(__file__).resolve().parent.parent
TRAIN_CSV = ROOT / "ml_training" / "ocr_lines_train.csv"
VAL_REAL_CSV = ROOT / "ml_training" / "ocr_lines_val_real.csv"
OUTPUT_DIR = ROOT / "assets" / "models"
TFLITE_PATH = OUTPUT_DIR / "line_classifier.tflite"
META_PATH = OUTPUT_DIR / "line_classifier_metadata.json"

LABELS = [
    "ingredient_header",
    "ingredient_body",
    "allergen_notice",
    "nutrition",
    "marketing_claim",
    "directions_noise",
]
LABEL_TO_ID = {name: i for i, name in enumerate(LABELS)}

HASH_DIM = 2048
STRUCTURAL_DIM = 16
INPUT_DIM = HASH_DIM + STRUCTURAL_DIM
NGRAM_SIZES = [3, 4]
WORD_WEIGHT = 1.5
BIGRAM_WEIGHT = 1.2
NGRAM_WEIGHT = 1.0
SEED = 42

NUTRITION_UNIT_RE = re.compile(r"\b\d+(?:\.\d+)?\s*(?:kcal|kj|mg|mcg|g)\b", re.IGNORECASE)
NEGATION_CLAIM_RE = re.compile(
    r"\b(?:no\s+added|free\s+from|zero|without|"
    r"paraben[\s\-]?free|sulfate[\s\-]?free|sulphate[\s\-]?free|"
    r"sugar[\s\-]?free|gluten[\s\-]?free|dairy[\s\-]?free|"
    r"chemical[\s\-]?free|alcohol[\s\-]?free|silicone[\s\-]?free|"
    r"non[\s\-]?gmo|cruelty[\s\-]?free|100%\s*natural)\b",
    re.IGNORECASE,
)
CHEM_CODE_RE = re.compile(
    r"\b(?:e\s*\d{3,4}[a-z]?|ins\s*\d{3,4}[a-z]?|ci\s*\d{5}|peg[\s\-]?\d+)\b|"
    r"(?:paraben|sulfate|sulphate|benzoate|sorbate|citrate|glycol|glycerin|"
    r"niacinamide|hyaluronate|tocopherol|dimethicone)\b",
    re.IGNORECASE,
)
CURRENCY_DATE_RE = re.compile(
    r"[\$₹€£]|\b\d{1,2}[./\-]\d{1,2}[./\-]\d{2,4}\b|\b(?:mrp|fssai|jssal|rs\.?|inr)\b",
    re.IGNORECASE,
)
NOISE_CHAR_RE = re.compile(r"[^A-Za-z0-9\s,.;:()%&\-/]")


def normalize_line_text(raw: str) -> str:
    text = raw.lower().strip()
    text = re.sub(r"[^a-z0-9\s]", " ", text)
    text = re.sub(r"\s+", " ", text).strip()
    return text


def fnv1a_32(text: str) -> int:
    h = 0x811C9DC5
    for byte in text.encode("utf-8"):
        h = ((h ^ byte) * 0x01000193) & 0xFFFFFFFF
    return h


def add_hashed_feature(vec: np.ndarray, token: str, weight: float) -> None:
    h = fnv1a_32(token)
    idx = h % HASH_DIM
    sign = 1.0 if ((h >> 31) & 1) == 0 else -1.0
    vec[idx] += sign * weight


def clamp01(val: float) -> float:
    if val < 0.0:
        return 0.0
    if val > 1.0:
        return 1.0
    return val


def vectorize_line(
    raw: str,
    y_center: float = 0.5,
    height: float = 0.04,
    width: float = 0.6,
    left: float = 0.05,
) -> np.ndarray:
    vec = np.zeros(INPUT_DIM, dtype=np.float32)
    text = normalize_line_text(raw)

    if text:
        words = text.split(" ")
        for w in words:
            if w:
                add_hashed_feature(vec, f"w:{w}", WORD_WEIGHT)
        for i in range(len(words) - 1):
            add_hashed_feature(vec, f"b:{words[i]} {words[i + 1]}", BIGRAM_WEIGHT)

        padded = f"<{text}>"
        for n in NGRAM_SIZES:
            if len(padded) >= n:
                for i in range(len(padded) - n + 1):
                    add_hashed_feature(vec, padded[i : i + n], NGRAM_WEIGHT)

        norm = float(np.linalg.norm(vec[:HASH_DIM]))
        if norm > 0.0:
            vec[:HASH_DIM] /= norm

    length = len(raw)
    denom = float(max(length, 1))
    alpha_count = sum(1 for c in raw if c.isalpha())
    upper_count = sum(1 for c in raw if c.isupper())
    digit_count = sum(1 for c in raw if c.isdigit())
    noise_count = len(NOISE_CHAR_RE.findall(raw))

    struct = [
        min(raw.count(",") / 6.0, 1.0),
        1.0 if ":" in raw else 0.0,
        min((raw.count("(") + raw.count("[")) / 3.0, 1.0),
        1.0 if "%" in raw else 0.0,
        digit_count / denom,
        (upper_count / float(alpha_count)) if alpha_count > 0 else 0.0,
        noise_count / denom,
        min(length / 80.0, 1.0),
        1.0 if NUTRITION_UNIT_RE.search(raw) else 0.0,
        1.0 if NEGATION_CLAIM_RE.search(raw) else 0.0,
        1.0 if CHEM_CODE_RE.search(raw) else 0.0,
        1.0 if CURRENCY_DATE_RE.search(raw) else 0.0,
        clamp01(y_center),
        clamp01(height),
        clamp01(width),
        clamp01(left),
    ]
    vec[HASH_DIM:] = np.array(struct, dtype=np.float32)
    return vec


def load_csv(path: Path) -> tuple[np.ndarray, np.ndarray, list[dict]]:
    rows: list[dict] = []
    with path.open("r", encoding="utf-8", newline="") as f:
        for row in csv.DictReader(f):
            label = (row.get("label") or "").strip()
            text = (row.get("text") or "").strip()
            if label not in LABEL_TO_ID or not text:
                continue
            rows.append(
                {
                    "text": text,
                    "label": label,
                    "y_center": float(row.get("y_center", 0.5)),
                    "height": float(row.get("height", 0.04)),
                    "width": float(row.get("width", 0.6)),
                    "left": float(row.get("left", 0.05)),
                }
            )
    if not rows:
        return np.zeros((0, INPUT_DIM), dtype=np.float32), np.zeros((0,), dtype=np.int32), []
    x = np.stack(
        [
            vectorize_line(r["text"], r["y_center"], r["height"], r["width"], r["left"])
            for r in rows
        ],
        axis=0,
    )
    y = np.array([LABEL_TO_ID[r["label"]] for r in rows], dtype=np.int32)
    return x, y, rows


def print_metrics(name: str, y_true: np.ndarray, y_pred: np.ndarray) -> dict:
    n = len(y_true)
    acc = float(np.mean(y_true == y_pred)) if n else 0.0
    print(f"\n=== {name} (n={n}, accuracy={acc:.4f}) ===")
    f1s: list[float] = []
    missing_classes: list[str] = []
    per_class: dict[str, dict[str, float]] = {}
    for i, lbl in enumerate(LABELS):
        tp = int(np.sum((y_true == i) & (y_pred == i)))
        fp = int(np.sum((y_true != i) & (y_pred == i)))
        fn = int(np.sum((y_true == i) & (y_pred != i)))
        support = tp + fn
        if support == 0:
            missing_classes.append(lbl)
            print(f"  {lbl:18s}  MISSING (n=0)  <-- NOT TESTED")
            continue
        prec = tp / (tp + fp) if (tp + fp) else 0.0
        rec = tp / (tp + fn) if (tp + fn) else 0.0
        f1 = (2 * prec * rec / (prec + rec)) if (prec + rec) else 0.0
        f1s.append(f1)
        per_class[lbl] = {"precision": round(prec, 4), "recall": round(rec, 4), "f1": round(f1, 4), "support": support}
        print(f"  {lbl:18s}  P={prec:.3f}  R={rec:.3f}  F1={f1:.3f}  (n={support})")
    macro_f1 = float(np.mean(f1s)) if f1s else 0.0
    covered = len(LABELS) - len(missing_classes)
    print(f"  Macro-F1 ({covered}/{len(LABELS)} classes tested): {macro_f1:.4f}")
    if missing_classes:
        print(f"  WARNING: missing classes excluded from Macro-F1: {missing_classes}")
    return {
        "accuracy": round(acc, 4),
        "macro_f1": round(macro_f1, 4),
        "classes_covered": covered,
        "missing_classes": missing_classes,
        "per_class": per_class,
    }


def run_bbox_ablation(x_mat: np.ndarray, y_true: np.ndarray, predict_fn) -> dict[str, float]:
    """Check how strongly predictions depend on bounding-box layout features."""
    x_neutral = x_mat.copy()
    x_neutral[:, -4:] = [0.5, 0.04, 0.6, 0.05]
    x_zero = x_mat.copy()
    x_zero[:, -4:] = 0.0
    x_adv = x_mat.copy()
    x_adv[:, -4:] = [0.15, 0.06, 0.35, 0.50]

    acc_neutral = float(np.mean(np.argmax(predict_fn(x_neutral), axis=1) == y_true))
    acc_zero = float(np.mean(np.argmax(predict_fn(x_zero), axis=1) == y_true))
    acc_adv = float(np.mean(np.argmax(predict_fn(x_adv), axis=1) == y_true))
    print("\n=== BBox Layout Ablation (detects synthetic geometry memorization) ===")
    print(f"  neutral bbox  [0.5, 0.04, 0.6, 0.05] : {acc_neutral:.4f}")
    print(f"  zeroed  bbox  [0.0, 0.00, 0.0, 0.00] : {acc_zero:.4f}")
    print(f"  adversarial   [0.15,0.06, 0.35,0.50] : {acc_adv:.4f}")
    return {
        "neutral_bbox_accuracy": round(acc_neutral, 4),
        "zeroed_bbox_accuracy": round(acc_zero, 4),
        "adversarial_bbox_accuracy": round(acc_adv, 4),
    }


def main() -> None:
    tf.keras.utils.set_random_seed(SEED)
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    x_all, y_all, _ = load_csv(TRAIN_CSV)
    x_real_val, y_real_val, _ = load_csv(VAL_REAL_CSV)

    # Split a small internal val slice from train_csv for early stopping
    rng = np.random.default_rng(SEED)
    indices = np.arange(len(y_all))
    rng.shuffle(indices)
    val_cut = max(1, int(len(indices) * 0.15))
    val_idx = indices[:val_cut]
    tr_idx = indices[val_cut:]
    x_train, y_train = x_all[tr_idx].copy(), y_all[tr_idx]
    x_int_val, y_int_val = x_all[val_idx], y_all[val_idx]

    # Layout-feature dropout: replace bbox coordinates with neutral defaults on
    # 35% of training examples so the model stays text-first on real crops/glare.
    drop_mask = rng.random(len(x_train)) < 0.35
    x_train[drop_mask, -4:] = np.array([0.5, 0.04, 0.6, 0.05], dtype=np.float32)

    # Balanced class weights so rare headers/allergens retain high recall
    counts = np.bincount(y_train, minlength=len(LABELS))
    total = float(np.sum(counts))
    class_weight = {
        i: float(total / (len(LABELS) * max(counts[i], 1)))
        for i in range(len(LABELS))
    }

    print(f"Train samples: {len(y_train)}, Internal val: {len(y_int_val)}, REAL held-out val: {len(y_real_val)}")
    print(f"Class weights: { {LABELS[k]: round(v, 2) for k, v in class_weight.items()} }")

    model = tf.keras.Sequential(
        [
            tf.keras.layers.Input(shape=(INPUT_DIM,), name="line_features"),
            tf.keras.layers.Dropout(0.15),
            tf.keras.layers.Dense(64, activation="relu", kernel_regularizer=tf.keras.regularizers.l2(1e-4)),
            tf.keras.layers.Dropout(0.25),
            tf.keras.layers.Dense(32, activation="relu"),
            tf.keras.layers.Dense(len(LABELS), activation="softmax", name="line_probs"),
        ]
    )

    model.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=0.003),
        loss="sparse_categorical_crossentropy",
        metrics=["accuracy"],
    )

    early_stop = tf.keras.callbacks.EarlyStopping(
        monitor="val_accuracy",
        patience=10,
        restore_best_weights=True,
    )

    model.fit(
        x_train,
        y_train,
        validation_data=(x_int_val, y_int_val),
        epochs=50,
        batch_size=32,
        class_weight=class_weight,
        callbacks=[early_stop],
        verbose=0,
    )

    # Export dynamic-range quantized TFLite model
    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    tflite_bytes = converter.convert()
    TFLITE_PATH.write_bytes(tflite_bytes)
    print(f"Exported quantized TFLite: {TFLITE_PATH} ({len(tflite_bytes)} bytes)")

    interpreter = tf.lite.Interpreter(model_path=str(TFLITE_PATH))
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

    int_probs = predict_batch(x_int_val)
    int_metrics = print_metrics("Internal Val (Quantized TFLite)", y_int_val, np.argmax(int_probs, axis=1))

    real_metrics = {}
    bbox_ablation = {}
    if len(y_real_val) > 0:
        real_probs = predict_batch(x_real_val)
        real_metrics = print_metrics(
            "Open Facts Text Val (synthetic layout, NOT real phone OCR)",
            y_real_val,
            np.argmax(real_probs, axis=1),
        )
        bbox_ablation = run_bbox_ablation(x_real_val, y_real_val, predict_batch)

    winocr_csv = ROOT / "ml_training" / "real_ocr_eval_winocr.csv"
    if winocr_csv.exists():
        x_wo, y_wo, _ = load_csv(winocr_csv)
        if len(y_wo) > 0:
            wo_probs = predict_batch(x_wo)
            print_metrics("Held-out Real Packaging OCR (WinOCR, zero training overlap)", y_wo, np.argmax(wo_probs, axis=1))
            run_bbox_ablation(x_wo, y_wo, predict_batch)

    # Hard-negative probes
    probes = [
        ("Ingredients: Wheat Flour, Sugar,", 0.25, 0.04, 0.65, 0.05),
        ("Whole Oats, Palm Oil, Salt (INS 503)", 0.36, 0.035, 0.78, 0.05),
        ("Allergen Information: Contains Milk, Soy.", 0.68, 0.035, 0.72, 0.05),
        ("Energy 512 kcal, Total Fat 24g", 0.42, 0.032, 0.55, 0.52),
        ("No Added Sugar • Paraben-Free Formula", 0.14, 0.055, 0.68, 0.10),
        ("FSSAI Lic. No. 1001502004287 MRP Rs. 40", 0.88, 0.030, 0.70, 0.06),
        ("Protein 8g, Sugar 4g, Fat 2g", 0.48, 0.030, 0.52, 0.50),
        ("Aqua (Water), Niacinamide 10%, Glycerin", 0.32, 0.034, 0.80, 0.05),
    ]
    print("\nHard-negative & real-world probes:")
    golden_samples = []
    for text, yc, h, w, l in probes:
        vec = vectorize_line(text, yc, h, w, l)
        interpreter.set_tensor(in_det["index"], vec.reshape(1, -1))
        interpreter.invoke()
        probs = interpreter.get_tensor(out_det["index"])[0].tolist()
        pred_idx = int(np.argmax(probs))
        print(f"  {LABELS[pred_idx]:18s} ({probs[pred_idx]:.3f})  | {text}")
        if len(golden_samples) < 4:
            golden_samples.append(
                {
                    "text": text,
                    "norm_text": normalize_line_text(text),
                    "y_center": yc,
                    "height": h,
                    "width": w,
                    "left": l,
                    "structural_features": [round(float(v), 6) for v in vec[HASH_DIM:].tolist()],
                    "first_8_features": [round(float(v), 6) for v in vec[:8].tolist()],
                    "checksum": round(float(math.fsum(float(v) for v in vec)), 6),
                    "expected_label": LABELS[pred_idx],
                }
            )

    metadata = {
        "version": "1.0.0",
        "model_file": "assets/models/line_classifier.tflite",
        "labels": LABELS,
        "hash_dim": HASH_DIM,
        "structural_dim": STRUCTURAL_DIM,
        "input_dim": INPUT_DIM,
        "ngram_sizes": NGRAM_SIZES,
        "word_weight": WORD_WEIGHT,
        "bigram_weight": BIGRAM_WEIGHT,
        "ngram_weight": NGRAM_WEIGHT,
        "hash_algorithm": "fnv1a_32_signed",
        "train_samples": int(len(y_train)),
        "real_val_samples": int(len(y_real_val)),
        "model_size_bytes": len(tflite_bytes),
        "internal_val_metrics": int_metrics,
        "real_val_metrics": real_metrics,
        "bbox_ablation": bbox_ablation,
        "validation_caveat": (
            "ocr_lines_val_real.csv uses Open Food/Beauty Facts text with "
            "synthetic bounding boxes and templated headers. Use "
            "ml_training/eval_real_ocr.py on labeled device ML Kit dumps "
            "for true end-to-end accuracy."
        ),
        "golden_samples": golden_samples,
    }
    META_PATH.write_text(json.dumps(metadata, indent=2), encoding="utf-8")
    print(f"\nWrote metadata: {META_PATH}")


if __name__ == "__main__":
    main()
