"""Build training & REAL held-out validation CSVs for PureCheck's line classifier.

Inputs:
  - ml_training/real_products_raw.json  (fetched from Open Food Facts & Open Beauty Facts)
  - ml_training/ingredient_dataset.csv  (existing ingredient names for realism)

Outputs:
  - ml_training/ocr_lines_train.csv     (templates + OCR augmentations + hard negatives + real train split)
  - ml_training/ocr_lines_val_real.csv  (strictly held-out REAL products, zero synthetic overlap)
"""

from __future__ import annotations

import csv
import json
import random
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RAW_PRODUCTS_PATH = ROOT / "ml_training" / "real_products_raw.json"
ING_DATASET_PATH = ROOT / "ml_training" / "ingredient_dataset.csv"
TRAIN_CSV = ROOT / "ml_training" / "ocr_lines_train.csv"
VAL_REAL_CSV = ROOT / "ml_training" / "ocr_lines_val_real.csv"

LABELS = [
    "ingredient_header",
    "ingredient_body",
    "allergen_notice",
    "nutrition",
    "marketing_claim",
    "directions_noise",
]

FIELDNAMES = ["text", "label", "y_center", "height", "width", "left", "source"]


def wrap_text_into_lines(text: str, rng: random.Random, min_chars: int = 24, max_chars: int = 48) -> list[str]:
    """Simulate realistic narrow back-of-pack wrapped OCR lines."""
    clean = re.sub(r"\s+", " ", text.replace("_", "")).strip()
    if not clean:
        return []
    words = clean.split(" ")
    lines: list[str] = []
    cur: list[str] = []
    target = rng.randint(min_chars, max_chars)
    cur_len = 0
    for w in words:
        add_len = len(w) + (1 if cur else 0)
        if cur and cur_len + add_len > target:
            lines.append(" ".join(cur))
            cur = [w]
            cur_len = len(w)
            target = rng.randint(min_chars, max_chars)
        else:
            cur.append(w)
            cur_len += add_len
    if cur:
        lines.append(" ".join(cur))
    return lines


def inject_ocr_noise(text: str, rng: random.Random, prob: float = 0.35) -> str:
    """Inject realistic ML Kit OCR glitches seen on curved/glossy packaging."""
    if rng.random() > prob or len(text) < 5:
        return text
    out = text
    noise_type = rng.choice(["sub", "drop_comma", "glyph", "case", "space", "truncate"])
    if noise_type == "sub":
        swaps = [
            ("l", "1"), ("I", "l"), ("o", "0"), ("m", "rn"), ("in", "m"),
            ("Oil", "Ojl"), ("i", "l"), ("ic", ":"), ("ce", "k:"), ("ss", "s"),
        ]
        src, dst = rng.choice(swaps)
        if src in out:
            out = out.replace(src, dst, 1)
    elif noise_type == "drop_comma" and "," in out:
        parts = out.split(",", 1)
        out = parts[0] + " " + parts[1].lstrip()
    elif noise_type == "glyph":
        out = out + rng.choice(["*", "•", "™", "®", "."])
    elif noise_type == "case":
        out = out.upper() if rng.random() < 0.65 else out.lower()
    elif noise_type == "space":
        out = out.replace(":", " :")
    elif noise_type == "truncate" and len(out) > 12:
        cut = rng.randint(2, min(6, len(out) - 8))
        out = out[:-cut].rstrip(",; ")
    return out.strip()


def make_garbled_ocr_noise(rng: random.Random) -> str:
    """Generate out-of-distribution garbled OCR strings from curved/glossy headers."""
    chunks = [
        "Gluco", "Bisc", "Pack", "Brand", "Choc", "Crisp", "Fresh", "Snack",
        "Cream", "Fruity", "Classic", "Gold", "Super", "Mini", "Prem", "Logo",
    ]
    noise_chars = ["'", "\\", "å", "é", "°", "~", "^", "§", "•", "*", "`", "1", "4", "0"]
    parts = []
    for _ in range(rng.randint(2, 4)):
        token = rng.choice(chunks)
        if rng.random() < 0.7:
            pos = rng.randint(1, len(token) - 1)
            token = token[:pos] + rng.choice(noise_chars) + token[pos + 1:]
        if rng.random() < 0.5:
            token += "".join(rng.choice(noise_chars) for _ in range(rng.randint(1, 3)))
        parts.append(token)
    return " ".join(parts)


def make_layout(label: str, rng: random.Random) -> tuple[float, float, float, float]:
    """Generate broadly overlapping bounding-box geometry so the model relies
    primarily on text rather than memorizing narrow synthetic box coordinates."""
    # 50% of the time sample tight-cropped / arbitrary panel geometry across all classes.
    if rng.random() < 0.50:
        return (
            round(rng.uniform(0.03, 0.96), 3),
            round(rng.uniform(0.025, 0.20), 3),
            round(rng.uniform(0.20, 1.00), 3),
            round(rng.uniform(0.00, 0.45), 3),
        )
    if label == "ingredient_header":
        return (
            round(rng.uniform(0.04, 0.55), 3),
            round(rng.uniform(0.030, 0.140), 3),
            round(rng.uniform(0.22, 0.96), 3),
            round(rng.uniform(0.00, 0.16), 3),
        )
    if label == "ingredient_body":
        return (
            round(rng.uniform(0.08, 0.94), 3),
            round(rng.uniform(0.024, 0.140), 3),
            round(rng.uniform(0.32, 0.99), 3),
            round(rng.uniform(0.00, 0.22), 3),
        )
    if label == "allergen_notice":
        return (
            round(rng.uniform(0.45, 0.92), 3),
            round(rng.uniform(0.026, 0.090), 3),
            round(rng.uniform(0.35, 0.95), 3),
            round(rng.uniform(0.00, 0.16), 3),
        )
    if label == "nutrition":
        return (
            round(rng.uniform(0.12, 0.88), 3),
            round(rng.uniform(0.024, 0.080), 3),
            round(rng.uniform(0.28, 0.85), 3),
            round(rng.uniform(0.02, 0.55), 3),
        )
    if label == "marketing_claim":
        return (
            round(rng.uniform(0.05, 0.65), 3),
            round(rng.uniform(0.032, 0.150), 3),
            round(rng.uniform(0.28, 0.85), 3),
            round(rng.uniform(0.00, 0.30), 3),
        )
    return (
        round(rng.uniform(0.03, 0.96), 3),
        round(rng.uniform(0.022, 0.160), 3),
        round(rng.uniform(0.22, 0.96), 3),
        round(rng.uniform(0.00, 0.35), 3),
    )


def rows_from_real_product(product: dict, rng: random.Random, source: str) -> list[dict]:
    rows: list[dict] = []
    mode = product.get("mode", "food")
    ing_text = (product.get("ingredients_text") or "").strip()
    if ing_text:
        headers = (
            ["Ingredients:", "INGREDIENTS:", "Ingredients", "Made with:"]
            if mode == "food"
            else ["Ingredients:", "INCI:", "Composition:", "Active Ingredients:"]
        )
        header = rng.choice(headers)
        lines = wrap_text_into_lines(ing_text, rng)
        if lines:
            # Mix inline header + standalone header styles
            if rng.random() < 0.45 and len(lines[0]) < 36:
                y, h, w, l = make_layout("ingredient_header", rng)
                rows.append({"text": f"{header} {lines[0]}", "label": "ingredient_header", "y_center": y, "height": h, "width": w, "left": l, "source": source})
                body_lines = lines[1:]
            else:
                y, h, w, l = make_layout("ingredient_header", rng)
                rows.append({"text": header, "label": "ingredient_header", "y_center": y, "height": h, "width": w, "left": l, "source": source})
                body_lines = lines
            for line in body_lines[:6]:
                if len(line) < 4:
                    continue
                y, h, w, l = make_layout("ingredient_body", rng)
                rows.append({"text": line, "label": "ingredient_body", "y_center": y, "height": h, "width": w, "left": l, "source": source})

    # Real allergen info from Open Food Facts
    allergens_raw = (product.get("allergens_from_ingredients") or "").strip()
    if allergens_raw:
        clean_all = [
            re.sub(r"^[a-z]{2}:", "", a.strip()).replace("-", " ").title()
            for a in allergens_raw.split(",")
            if a.strip()
        ]
        clean_all = list(dict.fromkeys(clean_all))[:5]
        if clean_all:
            template = rng.choice([
                f"Allergen Information: Contains {', '.join(clean_all)}.",
                f"CONTAINS: {', '.join(clean_all).upper()}",
                f"May contain traces of {', '.join(clean_all)}.",
                f"Allergen Advice: Contains {', '.join(clean_all)}.",
            ])
            y, h, w, l = make_layout("allergen_notice", rng)
            rows.append({"text": template, "label": "allergen_notice", "y_center": y, "height": h, "width": w, "left": l, "source": source})

    # Real nutrition values from Open Food Facts nutriments
    nut = product.get("nutriments") or {}
    nut_lines: list[str] = []
    if isinstance(nut, dict):
        if nut.get("energy-kcal_100g") is not None:
            nut_lines.append(f"Energy {nut['energy-kcal_100g']} kcal")
        if nut.get("fat_100g") is not None:
            nut_lines.append(f"Total Fat {nut['fat_100g']}g")
        if nut.get("saturated-fat_100g") is not None:
            nut_lines.append(f"Saturated Fat {nut['saturated-fat_100g']}g")
        if nut.get("carbohydrates_100g") is not None:
            nut_lines.append(f"Carbohydrates {nut['carbohydrates_100g']}g")
        if nut.get("sugars_100g") is not None:
            nut_lines.append(f"Total Sugars {nut['sugars_100g']}g")
        if nut.get("proteins_100g") is not None:
            nut_lines.append(f"Protein {nut['proteins_100g']}g")
        if nut.get("sodium_100g") is not None:
            mg = round(float(nut["sodium_100g"]) * 1000, 1)
            nut_lines.append(f"Sodium {mg}mg")
        elif nut.get("salt_100g") is not None:
            nut_lines.append(f"Salt {nut['salt_100g']}g")
    rng.shuffle(nut_lines)
    for nl in nut_lines[:3]:
        y, h, w, l = make_layout("nutrition", rng)
        rows.append({"text": nl, "label": "nutrition", "y_center": y, "height": h, "width": w, "left": l, "source": source})

    # Real conservation conditions -> directions_noise
    cons = (product.get("conservation_conditions") or "").strip()
    if cons and len(cons) >= 8:
        for cl in wrap_text_into_lines(cons, rng, 22, 46)[:2]:
            y, h, w, l = make_layout("directions_noise", rng)
            rows.append({"text": cl, "label": "directions_noise", "y_center": y, "height": h, "width": w, "left": l, "source": source})

    # Real labels/claims from Open Food Facts / Open Beauty Facts
    labels_raw = (product.get("labels") or "").strip()
    if labels_raw:
        label_parts = [x.strip() for x in labels_raw.split(",") if 4 <= len(x.strip()) <= 36]
        for lp in label_parts[:2]:
            if any(k in lp.lower() for k in ("free", "no ", "natural", "organic", "vegan", "vegetarian", "non-gmo", "dermatolog", "cruelty", "bio", "fair")):
                y, h, w, l = make_layout("marketing_claim", rng)
                rows.append({"text": lp, "label": "marketing_claim", "y_center": y, "height": h, "width": w, "left": l, "source": source})

    return rows


def load_ingredient_names() -> dict[str, list[str]]:
    by_mode = {"food": [], "cosmetic": []}
    if not ING_DATASET_PATH.exists():
        return by_mode
    with ING_DATASET_PATH.open("r", encoding="utf-8", newline="") as f:
        for r in csv.DictReader(f):
            m = (r.get("mode") or "food").strip().lower()
            n = (r.get("name") or "").strip()
            if m in by_mode and n:
                by_mode[m].append(n)
    return by_mode


def generate_synthetic_rows(rng: random.Random) -> list[dict]:
    rows: list[dict] = []
    ing_by_mode = load_ingredient_names()

    def add(text: str, label: str, noise_prob: float = 0.35) -> None:
        txt = inject_ocr_noise(text, rng, noise_prob)
        y, h, w, l = make_layout(label, rng)
        rows.append({"text": txt, "label": label, "y_center": y, "height": h, "width": w, "left": l, "source": "synthetic"})

    # 1. ingredient_header (diverse phrasings + OCR glitches)
    headers = [
        "Ingredients:", "INGREDIENTS:", "Ingredient List:", "Ingredients",
        "Composition:", "INCI:", "INCI List:", "Active Ingredients:",
        "Inactive Ingredients:", "Other Ingredients:", "Key Ingredients:",
        "What's Inside:", "Formulated With:", "Made With:", "Contains (Ingredients):",
        "mgredients:", "lngredients:", "Ingredlents:", "1ngredients:", "rngredients:",
        "Key Actives:", "FULL INGREDIENT LIST:", "Proprietary Blend:",
    ]
    for _ in range(380):
        base = rng.choice(headers)
        if rng.random() < 0.40:
            mode = rng.choice(["food", "cosmetic"])
            pool = ing_by_mode[mode] or ["Water", "Glycerin", "Sugar"]
            sample = ", ".join(rng.sample(pool, k=min(len(pool), rng.randint(1, 3))))
            add(f"{base} {sample}", "ingredient_header", 0.35)
        else:
            add(base, "ingredient_header", 0.40)

    # 2. ingredient_body (wrapped food & cosmetic lines)
    for _ in range(900):
        mode = rng.choice(["food", "cosmetic"])
        pool = ing_by_mode[mode] or ["Whole Wheat Flour", "Sugar", "Palm Oil", "Salt"]
        k = rng.randint(2, 6)
        chosen = rng.sample(pool, k=min(len(pool), k))
        formatted = []
        for item in chosen:
            if rng.random() < 0.14:
                formatted.append(f"{item} ({rng.randint(1, 65)}%)")
            elif rng.random() < 0.08:
                formatted.append(f"{item} (INS {rng.randint(100, 960)})")
            else:
                formatted.append(item)
        sep = rng.choice([", ", ", ", ", ", "; "])
        line = sep.join(formatted)
        if rng.random() < 0.35:
            line += rng.choice([",", "."])
        add(line, "ingredient_body", 0.48)

    # 2b. Functional ingredient-list clauses (common inside FDA/FSSAI lists;
    #     must NOT be mistaken for front-of-pack marketing claims!)
    body_clauses = [
        "Added to preserve freshness.",
        "To maintain freshness and quality.",
        "Added as a preservative.",
        "To retain moisture.",
        "To prevent caking.",
        "Added for color.",
        "Added for flavor.",
        "Contains less than 2% of:",
        "Contains 2% or less of:",
        "Vitamins and Minerals: Calcium",
        "Emulsifier of vegetable origin",
        "Raising agents (INS 503(ii), 500(ii))",
        "Flour treatment agent",
        "Contains added flavour (nature identical)",
        "Mineral nutrients",
        "As an antioxidant",
        "For acidity regulation",
    ]
    for _ in range(180):
        add(rng.choice(body_clauses), "ingredient_body", 0.35)

    # 3. allergen_notice
    allergen_items = [
        "Milk", "Wheat", "Soy", "Soybeans", "Peanuts", "Tree Nuts", "Cashew Nuts",
        "Almonds", "Eggs", "Sesame", "Gluten", "Mustard", "Fish", "Shellfish",
        "Barley", "Oats", "Sulphites", "Hazelnuts", "Dairy",
    ]
    allergen_templates = [
        "Allergen Information: Contains {items}.",
        "Allergen Advice: Contains {items}.",
        "Allergy Warning: May contain {items}.",
        "May contain traces of {items}.",
        "Processed in a facility that handles {items}.",
        "Manufactured on equipment that also processes {items}.",
        "CONTAINS: {items}.",
        "Allergens: For allergens, see ingredients in bold: {items}.",
        "Contains {items} and derivatives.",
    ]
    for _ in range(420):
        items = ", ".join(rng.sample(allergen_items, k=rng.randint(1, 4)))
        tmpl = rng.choice(allergen_templates)
        text = tmpl.format(items=items)
        if rng.random() < 0.25:
            text = text.upper()
        add(text, "allergen_notice", 0.30)

    # 4. nutrition (including hard negatives containing "Sugar", "Salt", "Fat", "Sodium", "Protein")
    nutrition_templates = [
        "Nutrition Facts",
        "Nutritional Information (Approx. Values)",
        "Typical Values per 100g",
        "Serving Size: {n}g",
        "Servings Per Pack: {n}",
        "Energy {kcal} kcal / {kj} kJ",
        "Energy Value: {kcal} kcal",
        "Calories {kcal}",
        "Total Fat {f}g ({rda}% RDA)",
        "Saturated Fat {f}g",
        "Trans Fat {f}g",
        "Cholesterol {mg}mg",
        "Carbohydrate {f}g",
        "Total Carbohydrate {f}g",
        "Dietary Fiber {f}g",
        "Total Sugars {f}g",
        "Added Sugars {f}g",
        "Protein {f}g",
        "Sodium {mg}mg ({rda}% RDA)",
        "Salt {f}g",
        "Vitamin C {mg}mg",
        "Calcium {mg}mg",
        "Iron {f}mg",
        "Potassium {mg}mg",
        "Protein {f}g, Sugar {f2}g, Fat {f3}g",
        "Per Serve % RDA*",
        "Amounts Per Serving",
        "Calories from Fat {kcal}",
        "Monounsaturated Fat {f}g",
        "Polyunsaturated Fat {f}g",
    ]
    for _ in range(620):
        t = rng.choice(nutrition_templates)
        text = t.format(
            n=rng.randint(1, 100),
            kcal=rng.randint(15, 620),
            kj=rng.randint(60, 2600),
            f=round(rng.uniform(0.0, 55.0), 1),
            f2=round(rng.uniform(0.0, 30.0), 1),
            f3=round(rng.uniform(0.0, 25.0), 1),
            mg=rng.randint(1, 950),
            rda=rng.randint(1, 45),
        )
        add(text, "nutrition", 0.30)

    # 5. marketing_claim (CRITICAL hard negatives containing ingredient words!)
    claims = [
        "No Added Sugar",
        "NO ADDED SUGAR",
        "Zero Added Sugars",
        "Sugar-Free",
        "Gluten-Free",
        "Dairy-Free",
        "Paraben-Free",
        "Sulfate-Free & Paraben-Free",
        "Silicone-Free, Alcohol-Free",
        "Fragrance-Free Formula",
        "No Artificial Colors or Flavors",
        "No Added Preservatives",
        "No Palm Oil",
        "0% Trans Fat",
        "Trans Fat Free",
        "100% Natural Ingredients",
        "100% Whole Grain Goodness",
        "Made with Real Honey & Oats",
        "Enriched with Vitamin E & Niacinamide",
        "Rich in Protein and Fiber",
        "Clinically Proven & Dermatologically Tested",
        "Hypoallergenic • Non-Comedogenic",
        "Cruelty-Free & Vegan",
        "Non-GMO Project Verified",
        "Without Mineral Oil or Phthalates",
        "Free from SLS, SLES and Parabens",
        "Zero Cholesterol",
        "Low Sodium Snack",
        "Keto Friendly • Plant Based",
        "Organic Certified",
        "Freshness Guaranteed",
        "No MSG Added",
        "Safe for Sensitive Skin",
        "Pesticide-Free & Chemical-Free",
        "100% Vegetarian",
        "No Synthetic Fragrance or Dyes",
        "Boosted with Hyaluronic Acid",
        "Contains Zero Artificial Sweeteners",
    ]
    for _ in range(560):
        base = rng.choice(claims)
        if rng.random() < 0.2:
            base = base.replace("-", " ")
        add(base, "marketing_claim", 0.30)

    # 6. directions_noise (storage, usage, legal, batch/dates, FSSAI, addresses, URLs)
    noise_templates = [
        "Store in a cool and dry place away from sunlight.",
        "Keep out of reach of children.",
        "For external use only.",
        "Directions for use: Apply generously on clean skin.",
        "How to use: Massage gently morning and evening.",
        "Avoid direct contact with eyes. Rinse if contact occurs.",
        "Discontinue use if irritation develops.",
        "Patch test before first use.",
        "Manufactured by: ABC Foods Pvt. Ltd., Mumbai 400001",
        "Marketed by: FreshCare Consumer Products Limited",
        "Packed by: Global Snacks India Pvt Ltd",
        "Distributed by: PureLife Wellness Inc.",
        "FSSAI Lic. No. 1001502004287",
        "JSSaL k Na: 1001S02004287",
        "Lic. No. 12721055000421",
        "MRP Rs. {price} (incl. of all taxes)",
        "Net Wt. {w}g / {oz} oz",
        "Net Content: {w} ml",
        "Batch No.: B{batch}A",
        "Lot No.: L{batch}",
        "MFD: {d}.{m}.{y}",
        "PKD: {d}/{m}/{y}",
        "EXP: {d}/{m}/{y2}",
        "Best before {m} months from packaging.",
        "Use by {d}-{m}-{y2}",
        "Country of Origin: India",
        "Customer Care: 1800-123-4567",
        "Email: care@examplefoods.com",
        "Visit us at www.examplebrand.com",
        "Transfer contents to an airtight container after opening.",
        "Once opened, consume within 15 days.",
        "Refrigerate after opening.",
        "Shake well before use.",
        "Recyclable packaging. Please dispose responsibly.",
        "Barcode: 8901491101837",
        "11:3 J526/NA",
        "OTHER $223) 05.10.26",
        "See bottom of pack for date and batch code.",
        "All trademarks are registered.",
        "Registered trademark of",
        "Manufacturing unit address:",
        "Mfg. unit address see pack",
        "See first two characters of batch code for unit address",
        "Proprietary Food",
        "Proprietary Food - Biscuit (5.2)",
        "Product image for illustration purpose only.",
    ]
    for _ in range(720):
        t = rng.choice(noise_templates)
        text = t.format(
            price=rng.randint(10, 999),
            w=rng.randint(15, 1000),
            oz=round(rng.uniform(0.5, 32.0), 1),
            batch=rng.randint(1000, 99999),
            d=f"{rng.randint(1, 28):02d}",
            m=f"{rng.randint(1, 12):02d}",
            y=rng.randint(24, 26),
            y2=rng.randint(26, 29),
        )
        add(text, "directions_noise", 0.40)

    # 6b. Heavily garbled OCR junk lines (logos, curved foil, low-res banners)
    for _ in range(180):
        y, h, w, l = make_layout("directions_noise", rng)
        rows.append({
            "text": make_garbled_ocr_noise(rng),
            "label": "directions_noise",
            "y_center": y,
            "height": h,
            "width": w,
            "left": l,
            "source": "synthetic_garbled",
        })

    return rows


def write_csv(path: Path, rows: list[dict]) -> None:
    with path.open("w", encoding="utf-8", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=FIELDNAMES)
        writer.writeheader()
        writer.writerows(rows)


def main() -> None:
    rng = random.Random(42)
    real_products: list[dict] = []
    if RAW_PRODUCTS_PATH.exists():
        real_products = json.loads(RAW_PRODUCTS_PATH.read_text(encoding="utf-8"))
        rng.shuffle(real_products)

    print(f"Loaded {len(real_products)} real products from {RAW_PRODUCTS_PATH.name}")

    # Strict product-level split: 35% of REAL products held out ONLY for validation.
    split_idx = int(len(real_products) * 0.65)
    real_train_products = real_products[:split_idx]
    real_val_products = real_products[split_idx:]

    val_rows: list[dict] = []
    for p in real_val_products:
        val_rows.extend(rows_from_real_product(p, rng, source="real_val"))

    train_rows: list[dict] = []
    for p in real_train_products:
        train_rows.extend(rows_from_real_product(p, rng, source="real_train"))

    train_rows.extend(generate_synthetic_rows(rng))
    rng.shuffle(train_rows)
    rng.shuffle(val_rows)

    write_csv(TRAIN_CSV, train_rows)
    write_csv(VAL_REAL_CSV, val_rows)

    print(f"Wrote {len(train_rows)} rows to {TRAIN_CSV}")
    print(f"Wrote {len(val_rows)} REAL held-out validation rows to {VAL_REAL_CSV}")
    for split_name, subset in [("train", train_rows), ("val_real", val_rows)]:
        counts = {lbl: 0 for lbl in LABELS}
        for r in subset:
            counts[r["label"]] += 1
        print(f"  {split_name} class counts: {counts}")


if __name__ == "__main__":
    main()
