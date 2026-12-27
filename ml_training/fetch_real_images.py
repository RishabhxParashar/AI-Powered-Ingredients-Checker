"""Download real back-of-pack ingredient label photos from Open Food Facts
and Open Beauty Facts into gitignored `ml_training/real_images/`.

Uses individual `/api/v2/product/<code>.json` lookups because search endpoints
often omit `image_ingredients_url`. Every saved image is a real consumer
packaging ingredient panel (with curved wrappers, allergens, nutrition nearby).

Usage:
  ml_training/.venv/Scripts/python.exe ml_training/fetch_real_images.py
"""

from __future__ import annotations

import json
import urllib.parse
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT_DIR = ROOT / "ml_training" / "real_images"
MANIFEST_PATH = OUT_DIR / "manifest.json"

USER_AGENT = "PureCheck-Research/1.0 (https://github.com/RishabhxParashar/AI-Powered-Ingredients-Checker)"

SEED_BARCODES = [
    # Food (popular global & Indian packaged products with real back-of-pack photos)
    ("food", "https://world.openfoodfacts.org", "7622210449283"),  # Oreo
    ("food", "https://world.openfoodfacts.org", "3017620422003"),  # Nutella
    ("food", "https://world.openfoodfacts.org", "8901058851298"),  # Maggi Noodles
    ("food", "https://world.openfoodfacts.org", "5000168186849"),  # McVitie's Digestive
    ("food", "https://world.openfoodfacts.org", "8901491101837"),  # Lay's Magic Masala
    ("food", "https://world.openfoodfacts.org", "8901063142121"),  # Britannia Good Day / Marie
    ("food", "https://world.openfoodfacts.org", "8901030710544"),  # Horlicks / Kissan
    ("food", "https://world.openfoodfacts.org", "0016000275263"),  # Honey Nut Cheerios
    ("food", "https://world.openfoodfacts.org", "0030000010402"),  # Quaker Oats
    ("food", "https://world.openfoodfacts.org", "0028400047685"),  # Doritos
    ("food", "https://world.openfoodfacts.org", "5449000000996"),  # Coca-Cola
    ("food", "https://world.openfoodfacts.org", "8901719125478"),  # Parle-G
    # Cosmetics (Open Beauty Facts)
    ("cosmetic", "https://world.openbeautyfacts.org", "3337875597388"),  # CeraVe
    ("cosmetic", "https://world.openbeautyfacts.org", "4005808144112"),  # Nivea
    ("cosmetic", "https://world.openbeautyfacts.org", "3574661047409"),  # Neutrogena
    ("cosmetic", "https://world.openbeautyfacts.org", "3600523959655"),  # L'Oreal
]

SEARCH_SOURCES = [
    (
        "food",
        "https://in.openfoodfacts.org",
        "https://in.openfoodfacts.org/api/v2/search?states_tags=en:ingredients-photo-selected&fields=code&page_size=25",
        6,
    ),
    (
        "cosmetic",
        "https://world.openbeautyfacts.org",
        "https://world.openbeautyfacts.org/api/v2/search?states_tags=en:ingredients-photo-selected&fields=code&page_size=25",
        6,
    ),
]


def fetch_json(url: str) -> dict:
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=20) as resp:
        return json.loads(resp.read().decode("utf-8"))


def download_image(url: str, dest: Path) -> bool:
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=25) as resp:
        data = resp.read()
    if len(data) < 8000:
        return False
    dest.write_bytes(data)
    return True


def fetch_product(host: str, code: str) -> dict | None:
    fields = "code,product_name,brands,ingredients_text_en,ingredients_text,allergens,traces,image_ingredients_url,selected_images"
    url = f"{host}/api/v2/product/{urllib.parse.quote(code)}.json?fields={fields}"
    try:
        data = fetch_json(url)
    except Exception:
        return None
    if data.get("status") != 1:
        return None
    return data.get("product")


def pick_ingredients_image_url(product: dict) -> str:
    url = (product.get("image_ingredients_url") or "").strip()
    if url.startswith("http"):
        return url
    sel = product.get("selected_images") or {}
    ing = sel.get("ingredients") or {}
    display = ing.get("display") or {}
    for lang in ("en", "en_us", "en_gb"):
        cand = (display.get(lang) or "").strip()
        if cand.startswith("http"):
            return cand
    for cand in display.values():
        if isinstance(cand, str) and cand.startswith("http"):
            return cand
    return ""


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    candidates: list[tuple[str, str, str]] = list(SEED_BARCODES)

    for mode, host, search_url, limit in SEARCH_SOURCES:
        try:
            data = fetch_json(search_url)
            codes = [str(p.get("code") or "").strip() for p in data.get("products") or []]
            added = 0
            for c in codes:
                if c and all(c != existing[2] for existing in candidates):
                    candidates.append((mode, host, c))
                    added += 1
                    if added >= limit * 2:
                        break
        except Exception as exc:
            print(f"WARN: search failed ({search_url}): {exc}")

    manifest: list[dict] = []
    seen_codes: set[str] = set()
    mode_counts = {"food": 0, "cosmetic": 0}
    mode_limits = {"food": 12, "cosmetic": 8}

    for mode, host, code in candidates:
        if code in seen_codes or mode_counts[mode] >= mode_limits[mode]:
            continue
        p = fetch_product(host, code)
        if not p:
            continue
        img_url = pick_ingredients_image_url(p)
        if not img_url:
            continue
        # Only download jpg/png since Windows OCR decodes them natively without webp codecs.
        if ".webp" in img_url.lower():
            continue
        ext = ".png" if ".png" in img_url.lower() else ".jpg"
        sample_id = f"{mode}_{len(manifest) + 1:02d}_{code[-6:]}"
        dest = OUT_DIR / f"{sample_id}{ext}"

        try:
            ok = download_image(img_url, dest)
        except Exception as exc:
            print(f"WARN: download failed {code}: {exc}")
            continue
        if not ok:
            continue

        seen_codes.add(code)
        mode_counts[mode] += 1
        manifest.append(
            {
                "sample_id": sample_id,
                "file": dest.name,
                "mode": mode,
                "code": code,
                "product_name": (p.get("product_name") or "").strip(),
                "brands": (p.get("brands") or "").strip(),
                "allergens": (p.get("allergens") or "").strip(),
                "traces": (p.get("traces") or "").strip(),
                "ingredients_text": (p.get("ingredients_text_en") or p.get("ingredients_text") or "").strip(),
                "image_url": img_url,
            }
        )
        print(
            f"Downloaded {sample_id} ({dest.stat().st_size // 1024} KB) "
            f"[allg={'Y' if p.get('allergens') else 'N'}] - {(p.get('product_name') or '')[:40]}"
        )

    MANIFEST_PATH.write_text(json.dumps(manifest, indent=2, ensure_ascii=False), encoding="utf-8")
    print(f"Saved {len(manifest)} real ingredient photos (food={mode_counts['food']}, cosmetic={mode_counts['cosmetic']}) to {OUT_DIR}")


if __name__ == "__main__":
    main()
