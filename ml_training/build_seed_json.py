"""Build `assets/data/ingredients_seed.json` by merging the 105 richly curated
records in `lib/data/database/ingredient_seed_data.dart` with cleaned,
deduplicated real-world entries from `ml_training/ingredient_dataset.csv`.

Usage:
  ml_training/.venv/Scripts/python.exe ml_training/build_seed_json.py
"""

from __future__ import annotations

import csv
import json
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DART_SEED_PATH = ROOT / "lib" / "data" / "database" / "ingredient_seed_data.dart"
CSV_PATH = ROOT / "ml_training" / "ingredient_dataset.csv"
OUT_PATH = ROOT / "assets" / "data" / "ingredients_seed.json"

# Entries with synthetic training suffixes/qualifiers that don't appear on real labels.
NOISY_SUFFIXES = (
    " cosmetic",
    " synthetic harsh",
    " drying",
    " edible",
    " artificial",
    " pure food",
)
NOISY_EXACT = {
    "artificial color red",
    "artificial color yellow",
    "artificial color blue",
    "artificial flavor",
    "artificial flavour",
    "artificial creamer solids",
}


def norm(text: str) -> str:
    s = text.lower().strip()
    s = re.sub(r"\(\s*\d+(?:\.\d+)?%\s*\)", " ", s)
    s = re.sub(r"\b\d+(?:\.\d+)?%\b", " ", s)
    s = re.sub(r"[^a-z0-9\-\s]", " ", s)
    s = re.sub(r"\s+", " ", s).strip()
    return s


def unescape_dart_str(s: str) -> str:
    return s.replace("\\'", "'").replace('\\"', '"').replace("\\\\", "\\")


def parse_existing_dart_records(path: Path) -> list[dict]:
    src = path.read_text(encoding="utf-8")
    blocks = re.findall(r"IngredientRecord\((.*?)\n\s*\),", src, flags=re.S)
    records: list[dict] = []

    def get_str(block: str, field: str) -> str:
        # Handle single-quoted Dart strings (including adjacent concatenated lines).
        m = re.search(rf"\b{field}\s*:\s*\n?\s*'((?:\\'|[^'])*)'", block)
        return unescape_dart_str(m.group(1)) if m else ""

    for block in blocks:
        name = get_str(block, "name")
        if not name:
            continue
        aliases = get_str(block, "aliases")
        short_reason = get_str(block, "shortReason")
        concerns = get_str(block, "concerns")
        m_type = re.search(r"ProductMode\.(\w+)", block)
        m_rating = re.search(r"IngredientRating\.(\w+)", block)
        m_impact = re.search(r"scoreImpact\s*:\s*(-?\d+(?:\.\d+)?)", block)
        if not m_type or not m_rating or not m_impact:
            raise ValueError(f"Could not parse fields for seed record: {name!r}")
        records.append(
            {
                "name": name,
                "aliases": aliases,
                "type": m_type.group(1),
                "rating": m_rating.group(1),
                "score_impact": float(m_impact.group(1)),
                "short_reason": short_reason,
                "concerns": concerns,
                "source": "curated",
            }
        )
    return records


def smart_title(raw: str) -> str:
    s = raw.strip()
    m_code = re.match(r"^(e|ins)\s*(\d+[a-z]?)$", s, flags=re.I)
    if m_code:
        prefix = m_code.group(1).upper()
        return f"{prefix} {m_code.group(2).upper()}" if prefix == "INS" else f"E{m_code.group(2).upper()}"

    acronyms = {
        "bha": "BHA",
        "bht": "BHT",
        "bpa": "BPA",
        "bvo": "BVO",
        "cmc": "CMC",
        "datem": "DATEM",
        "dea": "DEA",
        "dha": "DHA",
        "edta": "EDTA",
        "epa": "EPA",
        "hfcs": "HFCS",
        "hpmc": "HPMC",
        "mct": "MCT",
        "mea": "MEA",
        "mit": "MIT",
        "msg": "MSG",
        "paba": "PABA",
        "peg": "PEG",
        "pgpr": "PGPR",
        "ppd": "PPD",
        "ppg": "PPG",
        "pvp": "PVP",
        "sd": "SD",
        "sles": "SLES",
        "sls": "SLS",
        "tbhq": "TBHQ",
        "tvp": "TVP",
        "uv": "UV",
        "eos": "EOS",
        "np": "NP",
        "ap": "AP",
        "eop": "EOP",
        "ii": "II",
        "iii": "III",
        "iv": "IV",
        "b1": "B1",
        "b2": "B2",
        "b3": "B3",
        "b5": "B5",
        "b6": "B6",
        "b7": "B7",
        "b9": "B9",
        "b12": "B12",
        "d2": "D2",
        "d3": "D3",
        "k1": "K1",
        "k2": "K2",
    }
    words = s.split()
    out = []
    for w in words:
        wl = w.lower()
        out.append(acronyms.get(wl, w[:1].upper() + w[1:].lower()))
    return " ".join(out)


def infer_concerns(name_lower: str, mode: str) -> str:
    tags: list[str] = []
    if mode == "food":
        is_plant_butter = bool(
            re.search(
                r"\b(almond|peanut|cashew|walnut|hazelnut|pistachio|cocoa|cacao|shea|sunflower|sesame|seed|nut)\s+butter\b",
                name_lower,
            )
        )
        if (
            (not is_plant_butter and re.search(r"\b(milk|buttermilk|dairy|whey|casein|butter|cheese|paneer|cream|yogurt|curd|lactose|ghee)\b", name_lower))
            or "buttermilk" in name_lower
        ):
            tags.extend(["dairy", "allergen"])
        if re.search(r"\b(wheat|gluten|barley|rye|spelt|kamut|farro|bulgur|semolina|maida)\b", name_lower):
            tags.extend(["gluten", "allergen"])
        if re.search(r"\b(almonds?|walnuts?|cashews?|pistachios?|pecans?|hazelnuts?|macadamias?|brazil nuts?|filberts?)\b", name_lower):
            tags.extend(["tree_nut", "allergen"])
        if re.search(r"\b(peanut|groundnut)\b", name_lower):
            tags.extend(["peanut", "allergen"])
        if re.search(r"\b(soy|soya|soybean|edamame|tofu|tempeh)\b", name_lower):
            tags.extend(["soy", "allergen"])
        if re.search(r"\b(sesame|tahini)\b", name_lower):
            tags.extend(["sesame", "allergen"])
        if re.search(r"\beggs?\b", name_lower):
            tags.extend(["egg", "allergen"])
        if re.search(r"\b(sugar|syrup|fructose|sucrose|dextrose|glucose|maltose|honey|jaggery|molasses)\b", name_lower):
            tags.append("added_sugar")
        if re.search(r"\b(red|yellow|blue|tartrazine|allura|sunset|carmoisine|amaranth|ponceau|erythrosine)\b", name_lower) or re.match(r"^(?:e|ins)\s*1\d{2}", name_lower):
            tags.append("artificial_color")
        if re.search(r"\b(benzoate|sorbate|sulfite|sulphite|metabisulfite|nitrite|nitrate|propionate|gallate|bha|bht|tbhq)\b", name_lower) or re.match(r"^(?:e|ins)\s*2\d{2}", name_lower):
            tags.append("preservative")
        if re.search(r"\b(palm oil|palmolein|hydrogenated|trans fat)\b", name_lower):
            tags.append("palm_or_trans_fat")
        if re.search(r"\b(fiber|whole grain|whole wheat|whole oat|millet|ragi|quinoa|flax|chia|lentil|chickpea|bean)\b", name_lower):
            tags.append("whole_food")
        if re.search(r"\b(probiotic|lactobacillus|bifidobacterium|saccharomyces|kefir)\b", name_lower):
            tags.append("probiotic")
    else:
        if "paraben" in name_lower:
            tags.append("paraben")
        if "sulfate" in name_lower or "sulphate" in name_lower or name_lower in {"sls", "sles"}:
            tags.append("sulfate")
        if "phthalate" in name_lower or name_lower in {"dbp", "dep", "bbp", "dehp", "dinp", "dmp"}:
            tags.append("phthalate")
        if re.search(r"\b(fragrance|parfum|perfume|linalool|limonene|farnesol|geraniol|citronellol|eugenol|coumarin|lyral)\b", name_lower):
            tags.append("fragrance")
        if re.search(r"\b(sd alcohol|alcohol denat|isopropyl alcohol|ethanol)\b", name_lower):
            tags.append("drying_alcohol")
        if re.search(r"\b(dimethicone|methicone|siloxane|cyclomethicone|cyclopentasiloxane)\b", name_lower):
            tags.append("silicone")
        if re.search(r"\bpeg[\s\-]?\d+", name_lower):
            tags.append("peg")
        if re.search(r"\b(ceramide|peptide|hyaluron|panthenol|squalane|glycerin|niacinamide|centella|allantoin|oat|ferment|amino)\b", name_lower):
            tags.append("gentle")
        if re.search(r"\b(formaldehyde|triclosan|benzene|toluene|xylene|styrene|coal tar|hydroquinone|mercury|lead)\b", name_lower):
            tags.append("harsh_additive")

    # Preserve order while deduplicating.
    return ", ".join(dict.fromkeys(tags))


def default_impact_and_reason(mode: str, rating: str, name_lower: str) -> tuple[float, str]:
    is_code = bool(re.match(r"^(?:e|ins)\s*\d+[a-z]?$", name_lower))
    if mode == "food":
        if rating == "good":
            return (
                4.0,
                "Recognized food additive generally considered safe."
                if is_code
                else "Wholesome or nutrient-supportive food ingredient.",
            )
        if rating == "moderate":
            return (
                -4.0,
                "Food additive best consumed in moderation."
                if is_code
                else "Processed food ingredient best limited in regular diets.",
            )
        return (
            -9.0,
            "Restricted or controversial food additive; best avoided."
            if is_code
            else "Additive or ingredient frequently flagged as best avoided.",
        )

    if rating == "good":
        return (4.0, "Gentle, soothing, or skin-supportive cosmetic ingredient.")
    if rating == "moderate":
        return (-4.0, "Common cosmetic ingredient that may irritate sensitive skin.")
    return (-9.0, "Harsh or restricted cosmetic additive; best avoided.")


def is_clean_csv_name(name_lower: str) -> bool:
    if not name_lower or len(name_lower) < 2:
        return False
    if name_lower in NOISY_EXACT:
        return False
    if any(name_lower.endswith(sfx) for sfx in NOISY_SUFFIXES):
        return False
    return True


def main() -> None:
    if DART_SEED_PATH.exists() and "IngredientRecord(" in DART_SEED_PATH.read_text(encoding="utf-8"):
        curated = parse_existing_dart_records(DART_SEED_PATH)
        print(f"Parsed {len(curated)} rich curated records from {DART_SEED_PATH.name}")
    elif OUT_PATH.exists():
        existing_payload = json.loads(OUT_PATH.read_text(encoding="utf-8"))
        curated = existing_payload.get("records", [])
        print(f"Loaded {len(curated)} existing curated records from {OUT_PATH.name}")
    else:
        raise FileNotFoundError("No seed source found to merge.")

    seen_keys: set[tuple[str, str]] = set()
    for rec in curated:
        # Avoid ambiguous cosmetic "BHA" collision: on INCI labels, BHA is
        # Butylated Hydroxyanisole (bad), not Salicylic Acid (good).
        if rec["type"] == "cosmetic" and rec["name"] == "Salicylic Acid":
            rec["aliases"] = ", ".join(
                a.strip()
                for a in rec["aliases"].split(",")
                if a.strip().lower() != "bha"
            )
        m = rec["type"]
        seen_keys.add((m, norm(rec["name"])))
        for alias in re.split(r"(?<!\d),(?!\d)|,\s+", rec["aliases"]):
            na = norm(alias)
            if na:
                seen_keys.add((m, na))

    added = 0
    skipped_noise = 0
    skipped_dup = 0
    records = list(curated)

    with CSV_PATH.open("r", encoding="utf-8", newline="") as f:
        for row in csv.DictReader(f):
            mode = (row.get("mode") or "").strip().lower()
            raw_name = (row.get("name") or "").strip()
            rating = (row.get("label") or "").strip().lower()
            if mode not in ("food", "cosmetic") or rating not in ("good", "moderate", "bad"):
                continue

            lower = raw_name.lower()
            if not is_clean_csv_name(lower):
                skipped_noise += 1
                continue

            key = (mode, norm(raw_name))
            if not key[1] or key in seen_keys:
                skipped_dup += 1
                continue

            seen_keys.add(key)
            display = smart_title(raw_name)
            impact, reason = default_impact_and_reason(mode, rating, lower)
            concerns = infer_concerns(lower, mode)

            # Pair simple E/INS aliases when unambiguous so labels in both regions match.
            aliases = lower
            m_e = re.match(r"^e(\d+[a-z]?)$", lower)
            m_ins = re.match(r"^ins\s*(\d+[a-z]?)$", lower)
            if m_e:
                ins_alt = f"ins {m_e.group(1)}"
                aliases = f"{lower}, {ins_alt}, e {m_e.group(1)}"
            elif m_ins:
                e_alt = f"e{m_ins.group(1)}"
                aliases = f"{lower}, {e_alt}"

            records.append(
                {
                    "name": display,
                    "aliases": aliases,
                    "type": mode,
                    "rating": rating,
                    "score_impact": impact,
                    "short_reason": reason,
                    "concerns": concerns,
                    "source": "curated",
                }
            )
            added += 1

    # Deduplicate exact (name, type) collisions that could violate SQLite UNIQUE index.
    unique_records: list[dict] = []
    final_name_keys: set[tuple[str, str]] = set()
    for rec in records:
        nk = (rec["type"], rec["name"].lower())
        if nk in final_name_keys:
            continue
        final_name_keys.add(nk)
        unique_records.append(rec)

    OUT_PATH.parent.mkdir(parents=True, exist_ok=True)
    payload = {
        "version": "2.0.0",
        "count": len(unique_records),
        "records": unique_records,
    }
    OUT_PATH.write_text(json.dumps(payload, indent=2, ensure_ascii=False), encoding="utf-8")

    counts = {"food": 0, "cosmetic": 0}
    for r in unique_records:
        counts[r["type"]] += 1
    print(
        f"Wrote {len(unique_records)} curated records "
        f"(food={counts['food']}, cosmetic={counts['cosmetic']}, "
        f"added={added}, skipped_dup={skipped_dup}, skipped_noise={skipped_noise}) "
        f"to {OUT_PATH} ({OUT_PATH.stat().st_size // 1024} KB)"
    )


if __name__ == "__main__":
    main()
