"""Fetch real back-of-pack product label text from Open Food Facts & Open Beauty Facts.

Saves raw product JSON records to `ml_training/real_products_raw.json` so
`build_line_dataset.py` can construct an authentic held-out real-world
validation set (`ocr_lines_val_real.csv`) plus training diversity without
requiring network access during training.
"""

from __future__ import annotations

import json
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_PATH = ROOT / "ml_training" / "real_products_raw.json"

USER_AGENT = "PureCheck-Research/1.0 (offline-ingredient-classifier)"

QUERIES = [
    (
        "food",
        "https://world.openfoodfacts.org/api/v2/search",
        {
            "categories_tags": "en:biscuits",
            "fields": "product_name,ingredients_text,ingredients_text_en,allergens_from_ingredients,labels,nutriments,conservation_conditions,brands",
            "page_size": "50",
            "lc": "en",
        },
    ),
    (
        "food",
        "https://world.openfoodfacts.org/api/v2/search",
        {
            "categories_tags": "en:chips-and-fries",
            "fields": "product_name,ingredients_text,ingredients_text_en,allergens_from_ingredients,labels,nutriments,conservation_conditions,brands",
            "page_size": "50",
            "lc": "en",
        },
    ),
    (
        "food",
        "https://world.openfoodfacts.org/api/v2/search",
        {
            "categories_tags": "en:breakfast-cereals",
            "fields": "product_name,ingredients_text,ingredients_text_en,allergens_from_ingredients,labels,nutriments,conservation_conditions,brands",
            "page_size": "40",
            "lc": "en",
        },
    ),
    (
        "food",
        "https://world.openfoodfacts.org/api/v2/search",
        {
            "categories_tags": "en:sauces",
            "fields": "product_name,ingredients_text,ingredients_text_en,allergens_from_ingredients,labels,nutriments,conservation_conditions,brands",
            "page_size": "40",
            "lc": "en",
        },
    ),
    (
        "cosmetic",
        "https://world.openbeautyfacts.org/api/v2/search",
        {
            "fields": "product_name,ingredients_text,ingredients_text_en,labels,brands,categories",
            "page_size": "80",
            "lc": "en",
        },
    ),
]


def fetch_json(base_url: str, params: dict[str, str]) -> dict:
    url = f"{base_url}?{urllib.parse.urlencode(params)}"
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=25) as resp:
        return json.loads(resp.read().decode("utf-8"))


def main() -> None:
    collected: list[dict] = []
    seen_texts: set[str] = set()

    for mode, base_url, params in QUERIES:
        try:
            data = fetch_json(base_url, params)
        except Exception as exc:
            print(f"WARN: failed {base_url} ({params.get('categories_tags', 'all')}): {exc}")
            continue

        products = data.get("products") or []
        kept = 0
        for p in products:
            ing = (p.get("ingredients_text_en") or p.get("ingredients_text") or "").strip()
            if len(ing) < 15:
                continue
            key = ing.lower()
            if key in seen_texts:
                continue
            seen_texts.add(key)
            collected.append(
                {
                    "mode": mode,
                    "product_name": (p.get("product_name") or "").strip(),
                    "brands": (p.get("brands") or "").strip(),
                    "ingredients_text": ing,
                    "allergens_from_ingredients": (p.get("allergens_from_ingredients") or "").strip(),
                    "labels": (p.get("labels") or "").strip(),
                    "conservation_conditions": (p.get("conservation_conditions") or "").strip(),
                    "nutriments": p.get("nutriments") or {},
                }
            )
            kept += 1
        print(f"Fetched {kept} unique {mode} products from {params.get('categories_tags', 'openbeautyfacts')}")

    OUT_PATH.write_text(json.dumps(collected, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"Saved {len(collected)} real products to {OUT_PATH}")


if __name__ == "__main__":
    main()
