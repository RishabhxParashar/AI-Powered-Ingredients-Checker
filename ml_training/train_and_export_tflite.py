"""Train and export a real quantized TFLite ingredient safety classifier.

Everything stays inside `d:\\DevRDP\\My First App`:
  - Dataset:  ml_training/ingredient_dataset.csv
  - Outputs:  assets/models/ingredient_classifier.tflite
              assets/models/model_metadata.json

Feature vectorization uses deterministic FNV-1a 32-bit signed hashing over
word unigrams, word bigrams, and character 3-5 grams plus 1 mode bit
(food=0.0, cosmetic=1.0), so the Dart runtime reproduces input tensors exactly.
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
DATASET_PATH = ROOT / "ml_training" / "ingredient_dataset.csv"
OUTPUT_DIR = ROOT / "assets" / "models"
TFLITE_PATH = OUTPUT_DIR / "ingredient_classifier.tflite"
META_PATH = OUTPUT_DIR / "model_metadata.json"

LABELS = ["good", "moderate", "bad"]
LABEL_TO_ID = {name: i for i, name in enumerate(LABELS)}
HASH_DIM = 2048
INPUT_DIM = HASH_DIM + 1  # +1 mode indicator (0.0 food, 1.0 cosmetic)
CONFIDENCE_THRESHOLD = 0.55
SEED = 42


def normalize_text(raw: str) -> str:
    text = raw.lower().strip()
    text = re.sub(r"\(\s*\d+(?:\.\d+)?%\s*\)", " ", text)
    text = re.sub(r"\b\d+(?:\.\d+)?%\b", " ", text)
    text = re.sub(r"[^a-z0-9\s]", " ", text)
    text = re.sub(r"\s+", " ", text).strip()
    return text


def fnv1a_32(text: str) -> int:
    h = 0x811C9DC5
    for byte in text.encode("utf-8"):
        h = ((h ^ byte) * 0x01000193) & 0xFFFFFFFF
    return h


def add_hashed_feature(vec: np.ndarray, token: str, weight: float = 1.0) -> None:
    h = fnv1a_32(token)
    idx = h % HASH_DIM
    sign = 1.0 if ((h >> 31) & 1) == 0 else -1.0
    vec[idx] += sign * weight


def vectorize(raw_name: str, mode: str) -> np.ndarray:
    vec = np.zeros(INPUT_DIM, dtype=np.float32)
    text = normalize_text(raw_name)
    if text:
        words = text.split(" ")
        for w in words:
            add_hashed_feature(vec, f"w:{w}", 1.5)
        for i in range(len(words) - 1):
            add_hashed_feature(vec, f"b:{words[i]} {words[i + 1]}", 1.2)

        padded = f"<{text}>"
        for n in (3, 4, 5):
            if len(padded) >= n:
                for i in range(len(padded) - n + 1):
                    add_hashed_feature(vec, padded[i : i + n], 1.0)

        norm = float(np.linalg.norm(vec[:HASH_DIM]))
        if norm > 0.0:
            vec[:HASH_DIM] /= norm

    vec[HASH_DIM] = 1.0 if mode.lower().strip() == "cosmetic" else 0.0
    return vec


# Pure E/INS codes and short standalone acronyms are handled with 100% accuracy
# by Stage A (SQLite exact/alias lookup) and excluded from the ML text model.
CODE_REGEX = re.compile(r"^(?:e|ins)\s*\d+[a-z]?$", re.IGNORECASE)
SHORT_ACRONYMS = {
    "ada", "als", "bbp", "bha", "bht", "bpa", "bvo", "cmc", "datem", "dbp",
    "dea", "dehp", "dep", "dinp", "dmp", "edta", "hfcs", "hpmc", "ipbc",
    "mcit", "mea", "mit", "msg", "paba", "pgpr", "ppd", "pvp", "sles", "sls",
    "tbhq", "tphp", "tvp",
}


def load_dataset() -> tuple[np.ndarray, np.ndarray, list[tuple[str, str, str]]]:
    rows: list[tuple[str, str, str]] = []
    skipped_codes = 0
    with DATASET_PATH.open("r", encoding="utf-8", newline="") as f:
        reader = csv.DictReader(f)
        for row in reader:
            mode = row["mode"].strip().lower()
            name = row["name"].strip()
            label = row["label"].strip().lower()
            if label not in LABEL_TO_ID or not name:
                continue
            norm = normalize_text(name)
            if CODE_REGEX.match(norm) or norm in SHORT_ACRONYMS or len(norm) <= 3:
                skipped_codes += 1
                continue
            rows.append((mode, name, label))

    print(f"Excluded {skipped_codes} pure E/INS codes & short acronyms (owned by SQLite Stage A)")
    x = np.stack([vectorize(name, mode) for mode, name, _ in rows], axis=0)
    y = np.array([LABEL_TO_ID[label] for _, _, label in rows], dtype=np.int32)
    return x, y, rows


def stratified_split(
    y: np.ndarray, val_ratio: float = 0.2, seed: int = SEED
) -> tuple[np.ndarray, np.ndarray]:
    rng = np.random.default_rng(seed)
    train_idx: list[int] = []
    val_idx: list[int] = []
    for cls in sorted(set(y.tolist())):
        cls_indices = np.where(y == cls)[0]
        rng.shuffle(cls_indices)
        n_val = max(1, int(round(len(cls_indices) * val_ratio)))
        val_idx.extend(cls_indices[:n_val].tolist())
        train_idx.extend(cls_indices[n_val:].tolist())
    rng.shuffle(train_idx)
    rng.shuffle(val_idx)
    return np.array(train_idx), np.array(val_idx)


def main() -> None:
    tf.keras.utils.set_random_seed(SEED)
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    x, y, rows = load_dataset()
    train_idx, val_idx = stratified_split(y, val_ratio=0.2, seed=SEED)
    x_train, y_train = x[train_idx], y[train_idx]
    x_val, y_val = x[val_idx], y[val_idx]

    print(f"Dataset size: {len(rows)} samples (train={len(train_idx)}, val={len(val_idx)})")
    for cls_idx, label in enumerate(LABELS):
        print(f"  - {label}: {int(np.sum(y == cls_idx))}")

    model = tf.keras.Sequential(
        [
            tf.keras.layers.Input(shape=(INPUT_DIM,), name="ingredient_features"),
            tf.keras.layers.Dropout(0.15),
            tf.keras.layers.Dense(
                64,
                activation="relu",
                kernel_regularizer=tf.keras.regularizers.l2(1e-4),
            ),
            tf.keras.layers.Dropout(0.30),
            tf.keras.layers.Dense(len(LABELS), activation="softmax", name="rating_probs"),
        ]
    )

    model.compile(
        optimizer=tf.keras.optimizers.Adam(learning_rate=0.004),
        loss="sparse_categorical_crossentropy",
        metrics=["accuracy"],
    )

    early_stop = tf.keras.callbacks.EarlyStopping(
        monitor="val_accuracy",
        patience=15,
        restore_best_weights=True,
    )

    history = model.fit(
        x_train,
        y_train,
        validation_data=(x_val, y_val),
        epochs=80,
        batch_size=32,
        callbacks=[early_stop],
        verbose=0,
    )

    best_val_acc = float(max(history.history["val_accuracy"]))
    _, keras_val_acc = model.evaluate(x_val, y_val, verbose=0)
    print(f"Keras val accuracy: {keras_val_acc:.4f} (best epoch: {best_val_acc:.4f})")

    # Export real dynamic-range quantized TFLite model.
    converter = tf.lite.TFLiteConverter.from_keras_model(model)
    converter.optimizations = [tf.lite.Optimize.DEFAULT]
    tflite_bytes = converter.convert()
    TFLITE_PATH.write_bytes(tflite_bytes)
    print(f"Exported quantized TFLite: {TFLITE_PATH} ({len(tflite_bytes)} bytes)")

    # Verify the exported .tflite FlatBuffer with TFLite Interpreter.
    interpreter = tf.lite.Interpreter(model_path=str(TFLITE_PATH))
    interpreter.allocate_tensors()
    input_detail = interpreter.get_input_details()[0]
    output_detail = interpreter.get_output_details()[0]

    correct = 0
    accepted_correct = 0
    accepted_total = 0
    high_conf_correct = 0
    high_conf_total = 0
    for xi, yi in zip(x_val, y_val):
        interpreter.set_tensor(input_detail["index"], xi.reshape(1, -1))
        interpreter.invoke()
        probs = interpreter.get_tensor(output_detail["index"])[0]
        pred = int(np.argmax(probs))
        conf = float(probs[pred])
        if pred == int(yi):
            correct += 1
        if conf >= CONFIDENCE_THRESHOLD:
            accepted_total += 1
            if pred == int(yi):
                accepted_correct += 1
        if conf >= 0.75:
            high_conf_total += 1
            if pred == int(yi):
                high_conf_correct += 1
    tflite_val_acc = correct / len(y_val)
    accepted_acc = (accepted_correct / accepted_total) if accepted_total else 0.0
    high_conf_acc = (high_conf_correct / high_conf_total) if high_conf_total else 0.0
    print(f"TFLite quantized val accuracy: {tflite_val_acc:.4f} ({correct}/{len(y_val)})")
    print(
        f"TFLite accepted accuracy (@{CONFIDENCE_THRESHOLD:.2f}): "
        f"{accepted_acc:.4f} ({accepted_correct}/{accepted_total}, "
        f"coverage={accepted_total / len(y_val):.1%})"
    )
    print(
        f"TFLite high-confidence accuracy (@0.75): "
        f"{high_conf_acc:.4f} ({high_conf_correct}/{high_conf_total}, "
        f"coverage={high_conf_total / len(y_val):.1%})"
    )

    # Sanity-check unseen real-world ingredients.
    unseen_samples = [
        ("food", "organic sprouted oat flour"),
        ("food", "potassium benzoate preservative"),
        ("food", "red 40 lake"),
        ("food", "modified wheat starch"),
        ("cosmetic", "heptylparaben"),
        ("cosmetic", "oat kernel oil"),
        ("cosmetic", "ammonium dodecyl sulfate"),
        ("cosmetic", "polyethylene glycol 150"),
    ]
    print("\nHeld-out unseen ingredient probes:")
    golden_samples = []
    for mode, name in unseen_samples:
        vec = vectorize(name, mode)
        interpreter.set_tensor(input_detail["index"], vec.reshape(1, -1))
        interpreter.invoke()
        probs = interpreter.get_tensor(output_detail["index"])[0]
        pred_idx = int(np.argmax(probs))
        conf = float(probs[pred_idx])
        status = LABELS[pred_idx] if conf >= CONFIDENCE_THRESHOLD else "unknown (below threshold)"
        print(f"  [{mode:8s}] {name:34s} -> {status:26s} ({conf:.3f})")

    # Store golden vectors for Dart <-> Python feature & inference parity tests.
    for mode, name in [
        ("food", "Whole Grain Oat Flour (10%)"),
        ("cosmetic", "Sodium Lauryl Sulfate"),
        ("cosmetic", "Butylparaben"),
    ]:
        vec = vectorize(name, mode)
        interpreter.set_tensor(input_detail["index"], vec.reshape(1, -1))
        interpreter.invoke()
        probs = interpreter.get_tensor(output_detail["index"])[0].tolist()
        golden_samples.append(
            {
                "mode": mode,
                "name": name,
                "norm_text": normalize_text(name),
                "expected_probs": [round(float(p), 5) for p in probs],
                "first_8_features": [round(float(v), 6) for v in vec[:8]],
                "checksum": round(float(math.fsum(float(v) for v in vec)), 6),
            }
        )

    metadata = {
        "version": "1.0.0",
        "model_file": "assets/models/ingredient_classifier.tflite",
        "labels": LABELS,
        "hash_dim": HASH_DIM,
        "input_dim": INPUT_DIM,
        "mode_feature_index": HASH_DIM,
        "ngram_sizes": [3, 4, 5],
        "confidence_threshold": CONFIDENCE_THRESHOLD,
        "hash_algorithm": "fnv1a_32_signed",
        "word_weight": 1.5,
        "bigram_weight": 1.2,
        "ngram_weight": 1.0,
        "dataset_size": len(rows),
        "val_accuracy": round(tflite_val_acc, 4),
        "model_size_bytes": len(tflite_bytes),
        "golden_samples": golden_samples,
    }
    META_PATH.write_text(json.dumps(metadata, indent=2), encoding="utf-8")
    print(f"Wrote metadata: {META_PATH}")


if __name__ == "__main__":
    main()
