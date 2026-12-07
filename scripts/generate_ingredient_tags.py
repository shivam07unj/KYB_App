"""Generate structured `tags` arrays for assets/data/merged_ingredients_final.json.

Tags generated (from id, name, clean aliases, and type — NEVER from free-text `effects`):
  - whole_food
  - sugar_source
  - sodium_source
  - fat_source
  - gluten_free
  - allergen:<group>  (milk, gluten/wheat, peanut, tree nuts, egg, soy, fish, shellfish, sesame, mustard)
"""

from __future__ import annotations

import json
import re
from pathlib import Path

JSON_PATH = Path(__file__).resolve().parent.parent / "assets" / "data" / "merged_ingredients_final.json"

# Entries with known scraped chemical-alias noise or non-allergen homonyms
NOISY_ALIAS_ENTRIES = {"gamma-butyrolactone", "lecithins", "azorubine"}

SUGAR_EXCLUSIONS = {
    "caramels",
    "caramel color",
    "sucrose esters of fatty acids",
    "4,6-benzylidene-d-glucose",
    "galloyl glucose",
    "sorbitol syrup",
    "polydextrose",
    "maltitol",
    "isomalt",
    "xylitol",
    "erythritol",
    "mannitol",
    "lactose",
    "dates",
    "watermelon",
}

SUGAR_EXACT_NAMES = {
    "sugar",
    "brown sugar",
    "cane sugar",
    "white sugar",
    "raw sugar",
    "icing sugar",
    "powdered sugar",
    "sucrose",
    "glucose",
    "d-glucose",
    "dextrose",
    "fructose",
    "glucose syrup",
    "corn syrup",
    "high fructose corn syrup",
    "hfcs",
    "invert sugar",
    "jaggery",
    "gur",
    "honey",
    "maltodextrin",
    "molasses",
    "treacle",
    "agave",
    "agave syrup",
    "maple syrup",
    "maltose",
    "rice syrup",
    "date syrup",
}

SODIUM_INS_CODES = {
    "E211", "INS 211",
    "E221", "INS 221",
    "E222", "INS 222",
    "E223", "INS 223",
    "E250", "INS 250",
    "E251", "INS 251",
    "E262", "INS 262",
    "E281", "INS 281",
    "E285", "INS 285",
    "E301", "INS 301",
    "E316", "INS 316",
    "E325", "INS 325",
    "E331", "INS 331",
    "E339", "INS 339",
    "E401", "INS 401",
    "E450", "INS 450",
    "E451", "INS 451",
    "E452", "INS 452",
    "E466", "INS 466",
    "E481", "INS 481",
    "E500", "INS 500",
    "E514", "INS 514",
    "E521", "INS 521",
    "E524", "INS 524",
    "E535", "INS 535",
    "E541", "INS 541",
    "E554", "INS 554",
    "E621", "INS 621",
    "E627", "INS 627",
    "E631", "INS 631",
    "E635", "INS 635",
    "E952", "INS 952",
    "E954", "INS 954",
}

SODIUM_EXACT_ENTRIES = {
    "salt",
    "black salt",
    "sea salt",
    "rock salt",
    "table salt",
    "sodium chloride",
    "baking soda",
    "sodium bicarbonate",
    "msg",
    "monosodium glutamate",
    "disodium guanylate",
    "disodium inosinate",
    "disodium ribonucleotides",
    "ssl",
    "soy sauce",
    "teriyaki sauce",
}

FAT_EXACT_ENTRIES = {
    "palm oil",
    "palm kernel oil",
    "hydrogenated vegetable oil",
    "partially hydrogenated oil",
    "butter",
    "ghee",
    "lard",
    "tallow",
    "margarine",
    "shortening",
    "vanaspati",
}

GLUTEN_FREE_GRAINS = {
    "oats",
    "rice",
    "corn",
    "maize",
    "quinoa",
    "buckwheat",
    "millet",
    "ragi",
    "jowar",
    "bajra",
    "sorghum",
    "tapioca",
    "cassava",
    "potato",
    "chickpea",
}

ALLERGEN_GROUP_PATTERNS = {
    "milk": [
        r"\bmilk\b",
        r"\bskimmed milk powder\b",
        r"\bfull cream milk powder\b",
        r"\bmilk solids\b",
        r"\bcasein\b",
        r"\bcaseinate\b",
        r"\bwhey\b",
        r"\blactose\b",
        r"\bbutter\b",
        r"\bghee\b",
        r"\bpaneer\b",
        r"\bcurd\b",
        r"\bdahi\b",
        r"\bcream\b",
        r"\bkhoya\b",
        r"\bmalai\b",
        r"\bcheese\b",
        r"\byogh?urt\b",
        r"\braita\b",
    ],
    "gluten/wheat": [
        r"\bwheat\b",
        r"\bmaida\b",
        r"\batta\b",
        r"\bsemolina\b",
        r"\bsuj[ii]\b",
        r"\bsooji\b",
        r"\brava\b",
        r"\bbarley\b",
        r"\bmalt\b",
        r"\bmalt extract\b",
        r"\brye\b",
        r"\bgluten\b",
        r"\brefined flour\b",
    ],
    "peanut": [
        r"\bpeanuts?\b",
        r"\bgroundnuts?\b",
        r"\barachis\b",
    ],
    "tree nuts": [
        r"\balmonds?\b",
        r"\bcashews?\b",
        r"\bwalnuts?\b",
        r"\bpistachios?\b",
        r"\bhazelnuts?\b",
        r"\bpecans?\b",
        r"\bmacadamia\b",
    ],
    "egg": [
        r"\beggs?\b",
        r"\balbum[ie]n\b",
        r"\bmayonnaise\b",
        r"\blysozyme\b",
    ],
    "soy": [
        r"\bsoya?\b",
        r"\bsoybean\b",
        r"\bsoy lecithin\b",
        r"\bsoy protein\b",
        r"\bsoy sauce\b",
        r"\bteriyaki sauce\b",
        r"\btofu\b",
        r"\bmiso\b",
        r"\bedamame\b",
    ],
    "fish": [
        r"\bfish\b",
        r"\banchov(?:y|ies)\b",
        r"\bcod\b",
        r"\bsalmon\b",
        r"\btuna\b",
        r"\bmackerel\b",
        r"\bsardines?\b",
        r"\bisinglass\b",
    ],
    "shellfish": [
        r"\bshellfish\b",
        r"\bshrimp\b",
        r"\bprawns?\b",
        r"\bcrab\b",
        r"\blobster\b",
        r"\bcrayfish\b",
        r"\bcrustaceans?\b",
        r"\bsquid\b",
    ],
    "sesame": [
        r"\bsesame\b",
        r"\btahini\b",
        r"\btil\b",
        r"\bgingelly\b",
    ],
    "mustard": [
        r"\bmustard\b",
        r"\bsarson\b",
    ],
}

ALLERGEN_EXCLUSIONS = {
    "milk": {
        "lactic acid",
        "potassium bitartrate",
        "coconut milk",
        "coconut cream",
        "almond milk",
        "oat milk",
        "soy milk",
        "peanut butter",
        "tahini",
        "tahini paste",
        "avocado",
        "chocolate",
        "cocoa butter",
        "shea butter",
        "margarine",
        "gamma-butyrolactone",
    },
    "gluten/wheat": {
        "buckwheat",
        "gamma-butyrolactone",
    },
    "tree nuts": {
        "benzaldehyde",
        "gamma-butyrolactone",
    },
    "egg": {
        "lecithins",
        "gamma-butyrolactone",
    },
    "soy": {
        "lecithins",
        "gamma-butyrolactone",
    },
    "mustard": {
        "brilliant blue fcf",
        "gamma-butyrolactone",
    },
}


def compute_tags(key: str, entry: dict) -> list[str]:
    tags: list[str] = []
    key_lower = key.lower().strip()
    name_lower = str(entry.get("name", "")).lower().strip()
    ing_type = str(entry.get("type", "")).lower().strip()
    raw_aliases = entry.get("aliases", []) or []
    aliases_lower = [] if key_lower in NOISY_ALIAS_ENTRIES else [str(a).lower().strip() for a in raw_aliases]

    primary_text = f"{key_lower} | {name_lower}"
    all_text = " | ".join([key_lower, name_lower, *aliases_lower])

    # 1. whole_food
    if ing_type == "whole food":
        tags.append("whole_food")

    # 2. sugar_source
    if key_lower not in SUGAR_EXCLUSIONS and ing_type not in {"color", "colorant", "emulsifier"}:
        if (
            key_lower in SUGAR_EXACT_NAMES
            or name_lower in SUGAR_EXACT_NAMES
            or any(a in SUGAR_EXACT_NAMES for a in aliases_lower)
        ):
            tags.append("sugar_source")

    # 3. sodium_source
    ins_hit = any(code.lower() in aliases_lower or code.lower() == key_lower for code in SODIUM_INS_CODES)
    if (
        key_lower in SODIUM_EXACT_ENTRIES
        or name_lower in SODIUM_EXACT_ENTRIES
        or re.search(r"\b(?:mono|di|tri|tetra|penta)?sodium\b", primary_text)
        or (key_lower not in NOISY_ALIAS_ENTRIES and ins_hit)
    ):
        tags.append("sodium_source")

    # 4. fat_source (saturated / trans / solid cooking fats relevant to heart disease & obesity)
    if (
        key_lower in FAT_EXACT_ENTRIES
        or name_lower in FAT_EXACT_ENTRIES
        or re.search(r"\b(?:partially\s+)?hydrogenated\b", primary_text)
        or re.search(r"\btrans\s*fat\b", primary_text)
        or re.search(r"\bpalm\s+(?:kernel\s+)?oil\b", primary_text)
    ):
        tags.append("fat_source")

    # 5. gluten_free
    if key_lower in GLUTEN_FREE_GRAINS or name_lower in GLUTEN_FREE_GRAINS:
        tags.append("gluten_free")

    # 6. allergen:<group>
    for group, patterns in ALLERGEN_GROUP_PATTERNS.items():
        if key_lower in ALLERGEN_EXCLUSIONS.get(group, set()):
            continue
        search_target = primary_text if key_lower in NOISY_ALIAS_ENTRIES else all_text
        if any(re.search(pat, search_target) for pat in patterns):
            tags.append(f"allergen:{group}")

    return tags


def main() -> None:
    data = json.loads(JSON_PATH.read_text(encoding="utf-8"))
    counts: dict[str, int] = {}

    for key, entry in data.items():
        tags = compute_tags(key, entry)
        entry["tags"] = tags
        for t in tags:
            counts[t] = counts.get(t, 0) + 1

    JSON_PATH.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Updated {len(data)} entries in {JSON_PATH}")
    for tag, count in sorted(counts.items()):
        print(f"  {tag}: {count}")


if __name__ == "__main__":
    main()
