"""Application schema constants and source-label aliases for Fuji Recipe Studio.

This module is the single source of truth for values the Swift app can decode.
Website parsing lives in :mod:`parser`; mapping source text into these values
lives in :mod:`normalization`. Keeping the tables here makes both sides easy to
extend when the app adds a camera model, film simulation or parameter.
"""

from __future__ import annotations

import re
from typing import Any
from urllib.parse import urlparse

# ---------------------------------------------------------------------------
# Camera models (must match FujiRecipeStudio/Domain/CameraModel.swift)
# ---------------------------------------------------------------------------

CAMERA_MODEL_GENERATIONS: dict[str, int] = {
    "xt1": 2,
    "xt2": 3,
    "xt3": 3,
    "xt30": 3,
    "xpro2": 3,
    "xt4": 4,
    "xpro3": 4,
    "xe4": 4,
    "xt30ii": 4,
    "xs10": 4,
    "x100v": 4,
    "xt5": 5,
    "xh2": 5,
    "xh2s": 5,
    "xt30iii": 5,
    "x100vi": 5,
    "xt6": 6,
    # SDK-listed GFX / newer X models.
    "gfx50s": 3,
    "gfx50r": 3,
    "gfx100": 4,
    "gfx100s": 4,
    "gfx50sii": 4,
    "xs20": 5,
    "gfx100ii": 5,
    "gfx100sii": 5,
    "xm5": 5,
    "gfx100rf": 5,
    "gfxEterna55": 5,
}

# Raw values accepted by Swift's CameraModel enum.
CAMERA_MODEL_RAW_VALUES = frozenset(CAMERA_MODEL_GENERATIONS)

# Normalized key -> exact Swift raw value.
CAMERA_MODEL_KEYS = {
    re.sub(r"[^a-z0-9]+", "", model.lower()): model
    for model in CAMERA_MODEL_GENERATIONS
}

# Older cameras that are not directly represented by the app's enum, mapped to
# the closest supported generation. The importer reports these as approximated
# instead of silently pretending the source named the representative model.
LEGACY_CAMERA_MODEL_GENERATIONS: dict[str, int] = {
    # X-Trans I (closest supported generation is Gen 2 / X-T1).
    "xpro1": 2,
    "xe1": 2,
    "xm1": 2,
    # X-Trans II / EXR-CMOS / early Bayer.
    "xt10": 2,
    "xe2": 2,
    "xe2s": 2,
    "x100": 2,
    "x100s": 2,
    "x100t": 2,
    "x70": 2,
    "x30": 2,
    "x20": 2,
    "x10": 2,
    "xf1": 2,
    "xq1": 2,
    "xq2": 2,
    "xa1": 2,
    "xa2": 2,
    "xa10": 2,
    "xa20": 2,
    # X-Trans III-era cameras (Gen 3).
    "x100f": 3,
    "xh1": 3,
    "xt20": 3,
    "xe3": 3,
    "xt100": 3,
    # Later Bayer / compact cameras use Gen 4-era controls.
    "xt200": 4,
    "xa3": 4,
    "xa5": 4,
    "xa7": 4,
    "xf10": 4,
}

GENERATION_REPRESENTATIVE: dict[int, str] = {
    2: "xt1",
    3: "xt3",
    4: "xt4",
    5: "xt5",
    6: "xt6",
}

GENERATION_NAMES: dict[int, str] = {
    2: "Gen 2 (X-Trans II)",
    3: "Gen 3 (X-Trans III)",
    4: "Gen 4 (X-Trans IV)",
    5: "Gen 5 (X-Trans V)",
    6: "Gen 6 (X-Trans VI)",
}

SENSOR_GENERATION: dict[str, int] = {
    "X-Trans II": 2,
    "X-Trans III": 3,
    "X-Trans IV": 4,
    "X-Trans V": 5,
    "X-Trans VI": 6,
    "EXR-CMOS": 2,
    "Bayer": 4,
    "GFX": 3,
    "Full Spectrum": 4,
}

# Crawler category key -> sensor label.
CATEGORY_SENSOR_LABELS: dict[str, str] = {
    "x-trans-vi": "X-Trans VI",
    "x-trans-v": "X-Trans V",
    "x-trans-iv": "X-Trans IV",
    "x-trans-iii": "X-Trans III",
    "x-trans-ii": "X-Trans II",
    "x-trans-i": "X-Trans I",
    "exr-cmos": "EXR-CMOS",
    "bayer": "Bayer",
    "gfx": "GFX",
    "full-spectrum-ir": "Full Spectrum",
}

# ---------------------------------------------------------------------------
# Enumerations (must match RecipeParameters.swift / SupportRules.swift)
# ---------------------------------------------------------------------------

FILM_SIMULATIONS = (
    "Classic Chrome",
    "PROVIA / Standard",
    "Velvia / Vivid",
    "ASTIA / Soft",
    "PRO Neg. Hi",
    "PRO Neg. Std",
    "Classic Neg.",
    "Nostalgic Neg.",
    "REALA ACE",
    "ETERNA / Cinema",
    "ETERNA Bleach Bypass",
    "ACROS",
    "MONOCHROME",
)

FILM_SIMULATION_MIN_GENERATION: dict[str, int] = {
    "PROVIA / Standard": 2,
    "Velvia / Vivid": 2,
    "ASTIA / Soft": 2,
    "PRO Neg. Hi": 2,
    "PRO Neg. Std": 2,
    "MONOCHROME": 2,
    "Classic Chrome": 2,
    "Classic Neg.": 3,
    "ACROS": 3,
    "ETERNA / Cinema": 4,
    "ETERNA Bleach Bypass": 4,
    "Nostalgic Neg.": 5,
    "REALA ACE": 5,
}

WHITE_BALANCES = (
    "Daylight",
    "Auto",
    "Auto Ambiance Priority",
    "Auto White Priority",
    "Shade",
    "Fluorescent 1",
    "Fluorescent 2",
    "Fluorescent 3",
    "Incandescent",
    "Underwater",
    "Color Temperature",
)

WHITE_BALANCE_MIN_GENERATION: dict[str, int] = {
    "Daylight": 2,
    "Auto": 2,
    "Shade": 2,
    "Fluorescent 1": 2,
    "Fluorescent 2": 2,
    "Fluorescent 3": 2,
    "Incandescent": 2,
    "Underwater": 2,
    "Color Temperature": 2,
    "Auto Ambiance Priority": 5,
    "Auto White Priority": 5,
}

DYNAMIC_RANGES = ("Auto", "DR100", "DR200", "DR400")
DRANGE_PRIORITIES = ("Off", "Auto", "Weak", "Strong")
ON_OFF_VALUES = ("Off", "On")
STRENGTHS = ("Off", "Weak", "Strong")
GRAIN_SIZES = ("Small", "Large")

# Parameter fields stored under `parameters` in the app's recipe JSON.
PARAMETER_RANGES: dict[str, dict[str, Any]] = {
    "whiteBalanceKelvin": {"kind": "int", "min": 2500, "max": 10000, "min_gen": 2},
    "wbShiftR": {"kind": "int", "min": -9, "max": 9, "min_gen": 2},
    "wbShiftB": {"kind": "int", "min": -9, "max": 9, "min_gen": 2},
    "highlight": {"kind": "float", "min": -2, "max": 4, "step": 0.5, "min_gen": 2},
    "shadow": {"kind": "float", "min": -2, "max": 4, "step": 0.5, "min_gen": 2},
    "color": {"kind": "int", "min": -4, "max": 4, "min_gen": 2},
    "sharpness": {"kind": "int", "min": -4, "max": 4, "min_gen": 2},
    "clarity": {"kind": "int", "min": -5, "max": 5, "min_gen": 4},
    "highISONR": {"kind": "int", "min": -4, "max": 4, "min_gen": 2},
    "monochromaticWC": {"kind": "int", "min": -9, "max": 9, "min_gen": 3},
    "monochromaticMG": {"kind": "int", "min": -9, "max": 9, "min_gen": 3},
    "colorChromeEffect": {"kind": "enum", "values": STRENGTHS, "min_gen": 3},
    "colorChromeFXBlue": {"kind": "enum", "values": STRENGTHS, "min_gen": 4},
    "grainRoughness": {"kind": "enum", "values": STRENGTHS, "min_gen": 3},
    "grainSize": {"kind": "enum", "values": GRAIN_SIZES, "min_gen": 4},
    "smoothSkin": {"kind": "enum", "values": STRENGTHS, "min_gen": 5},
}

ENUM_PARAMETER_VALUES: dict[str, tuple[str, ...]] = {
    "whiteBalance": WHITE_BALANCES,
    "dynamicRange": DYNAMIC_RANGES,
    "dRangePriority": DRANGE_PRIORITIES,
    "areaOptimalDRange": ON_OFF_VALUES,
    "colorChromeEffect": STRENGTHS,
    "colorChromeFXBlue": STRENGTHS,
    "grainRoughness": STRENGTHS,
    "grainSize": GRAIN_SIZES,
    "smoothSkin": STRENGTHS,
}

PARAMETER_KEYS = frozenset(PARAMETER_RANGES) | frozenset(ENUM_PARAMETER_VALUES)

# Minimum/maximum camera generation for picker parameters.
PARAMETER_GENERATION_LIMITS: dict[str, tuple[int, int | None]] = {
    "dynamicRange": (2, None),
    "dRangePriority": (3, 5),
    "areaOptimalDRange": (6, None),
    "colorChromeEffect": (3, None),
    "colorChromeFXBlue": (4, None),
    "grainRoughness": (3, None),
    "grainSize": (4, None),
    "smoothSkin": (5, None),
    "clarity": (4, None),
    "monochromaticWC": (3, None),
    "monochromaticMG": (3, None),
    "whiteBalance": (2, None),
    "whiteBalanceKelvin": (2, None),
    "wbShiftR": (2, None),
    "wbShiftB": (2, None),
    "highlight": (2, None),
    "shadow": (2, None),
    "color": (2, None),
    "sharpness": (2, None),
    "highISONR": (2, None),
}

# ---------------------------------------------------------------------------
# Normalization helpers and source aliases
# ---------------------------------------------------------------------------


def alias_key(value: str) -> str:
    """Case/punctuation-insensitive key used to match source values."""

    text = (value or "").lower().replace("&", " and ")
    text = text.replace("+", " plus ")
    text = re.sub(r"[^a-z0-9]+", " ", text)
    return re.sub(r"\s+", " ", text).strip()


def label_key(label: str) -> str:
    """Case/punctuation-insensitive key used to match source labels."""

    text = (label or "").lower().replace("&", " and ")
    text = re.sub(r"[^a-z0-9]+", " ", text)
    return re.sub(r"\s+", " ", text).strip()


# Source label -> app parameter key (or special composite key handled by the
# normalizer). Keep aliases here rather than in per-article code.
LABEL_ALIASES: dict[str, str] = {
    "film simulation": "filmSimulation",
    "film sim": "filmSimulation",
    "simulation": "filmSimulation",
    "white balance": "whiteBalance",
    "white balance kelvin": "whiteBalanceKelvin",
    "color temperature": "whiteBalanceKelvin",
    "color temp": "whiteBalanceKelvin",
    "kelvin": "whiteBalanceKelvin",
    "wb shift r": "wbShiftR",
    "wb shift red": "wbShiftR",
    "white balance shift red": "wbShiftR",
    "white balance shift r": "wbShiftR",
    "red shift": "wbShiftR",
    "wb shift b": "wbShiftB",
    "wb shift blue": "wbShiftB",
    "white balance shift blue": "wbShiftB",
    "white balance shift b": "wbShiftB",
    "blue shift": "wbShiftB",
    "dynamic range": "dynamicRange",
    "dr": "dynamicRange",
    "dynamic range priority": "dRangePriority",
    "d range priority": "dRangePriority",
    "drange priority": "dRangePriority",
    "d range": "dRangePriority",
    "area optimal dynamic range": "areaOptimalDRange",
    "area optimal d range": "areaOptimalDRange",
    "area optimal drange": "areaOptimalDRange",
    "highlight": "highlight",
    "highlights": "highlight",
    "shadow": "shadow",
    "shadows": "shadow",
    "color": "color",
    "colour": "color",
    "sharpness": "sharpness",
    "sharpening": "sharpness",
    "clarity": "clarity",
    "high iso nr": "highISONR",
    "high iso noise reduction": "highISONR",
    "noise reduction": "highISONR",
    "nr": "highISONR",
    "monochromatic color wc": "monochromaticWC",
    "monochromatic wc": "monochromaticWC",
    "monochromatic wc shift": "monochromaticWC",
    "warm cool": "monochromaticWC",  # only when explicitly paired; unused otherwise
    "monochromatic color mg": "monochromaticMG",
    "monochromatic mg": "monochromaticMG",
    "magenta green": "monochromaticMG",
    "color chrome effect": "colorChromeEffect",
    "color chrome": "colorChromeEffect",
    "color chrome fx blue": "colorChromeFXBlue",
    "color chrome effect blue": "colorChromeFXBlue",
    "color chrome blue": "colorChromeFXBlue",
    "color chrome fx b": "colorChromeFXBlue",
    "grain effect": "grainRoughness",
    "grain roughness": "grainRoughness",
    "grain": "grainRoughness",
    "grain size": "grainSize",
    "grain effect size": "grainSize",
    "smooth skin effect": "smoothSkin",
    "smooth skin": "smoothSkin",
    "toning": "toning",
    "monochromatic color": "toning",
}

# Labels that are intentionally outside the app schema (common article
# metadata). They are reported as unmapped rather than treated as parse
# failures, so the recipe can still be imported.
KNOWN_UNMAPPED_LABELS = {
    "iso",
    "exposure compensation",
    "area optimal dynamic range night",
    "area optimal dynamic range day",
    "custom settings",
    "file format",
    "image size",
    "image quality",
    "film simulation recipe",
    "white balance shift",
    "wb shift",
    "monochrome color",
}

FILM_SIMULATION_ALIASES: dict[str, str] = {}


def _register_film_aliases(canonical: str, *aliases: str) -> None:
    for alias in (canonical, *aliases):
        FILM_SIMULATION_ALIASES[alias_key(alias)] = canonical


_register_film_aliases(
    "Classic Chrome", "classic chrome", "classic-chrome", "cc"
)
_register_film_aliases(
    "PROVIA / Standard",
    "provia",
    "provia / standard",
    "provia/standard",
    "provia standard",
    "provia/std",
    "provia std",
    "standard",
    "std",
    "fujifilm provia",
)
_register_film_aliases(
    "Velvia / Vivid",
    "velvia",
    "velvia / vivid",
    "velvia/vivid",
    "velvia vivid",
    "vivid",
)
_register_film_aliases(
    "ASTIA / Soft",
    "astia",
    "astia / soft",
    "astia/soft",
    "astia soft",
    "soft",
)
_register_film_aliases(
    "PRO Neg. Hi",
    "pro neg hi",
    "pro neg. hi",
    "pro neg high",
    "pro neg. high",
    "pro negative high",
)
_register_film_aliases(
    "PRO Neg. Std",
    "pro neg std",
    "pro neg. std",
    "pro neg standard",
    "pro neg. standard",
    "pro negative std",
    "pro negative standard",
)
_register_film_aliases(
    "Classic Neg.",
    "classic neg",
    "classic neg.",
    "classic negative",
    "classic negative film simulation",
)
_register_film_aliases(
    "Nostalgic Neg.",
    "nostalgic neg",
    "nostalgic neg.",
    "nostalgic negative",
)
_register_film_aliases("REALA ACE", "reala ace", "reala-ace", "reala")
_register_film_aliases(
    "ETERNA / Cinema",
    "eterna",
    "eterna / cinema",
    "eterna/cinema",
    "eterna cinema",
)
_register_film_aliases(
    "ETERNA Bleach Bypass",
    "eterna bleach bypass",
    "eterna bleach-bypass",
    "eterna bb",
)
_register_film_aliases(
    "ACROS",
    "acros",
    "acros+g",
    "acros + g",
    "acros plus g",
    "acros+g filter",
    "acros+y",
    "acros + y",
    "acros plus y",
    "acros+r",
    "acros + r",
    "acros plus r",
)
_register_film_aliases(
    "MONOCHROME",
    "monochrome",
    "mono",
    "monochrome + y",
    "monochrome + r",
    "monochrome + g",
)

WHITE_BALANCE_ALIASES: dict[str, str] = {}


def _register_wb_aliases(canonical: str, *aliases: str) -> None:
    for alias in (canonical, *aliases):
        WHITE_BALANCE_ALIASES[alias_key(alias)] = canonical


_register_wb_aliases("Daylight", "daylight", "fine", "sunny", "daylight/sunny")
_register_wb_aliases("Auto", "auto", "auto wb", "automatic")
_register_wb_aliases(
    "Auto Ambiance Priority",
    "auto ambience priority",
    "auto ambience",
    "auto ambiance priority",
    "awb ambience priority",
    "auto ambient priority",
)
_register_wb_aliases(
    "Auto White Priority",
    "auto white priority",
    "auto white",
    "awb white priority",
)
_register_wb_aliases("Shade", "shade", "cloudy")
_register_wb_aliases(
    "Fluorescent 1",
    "fluorescent 1",
    "fluorescent 1 daylight",
    "daylight fluorescent",
    "fluorescent daylight",
)
_register_wb_aliases(
    "Fluorescent 2",
    "fluorescent 2",
    "warm white fluorescent",
    "fluorescent warm white",
)
_register_wb_aliases(
    "Fluorescent 3",
    "fluorescent 3",
    "cool white fluorescent",
    "fluorescent cool white",
)
_register_wb_aliases("Incandescent", "incandescent", "tungsten")
_register_wb_aliases("Underwater", "underwater")
_register_wb_aliases(
    "Color Temperature", "color temperature", "colour temperature", "kelvin"
)


def is_known_label(label: str) -> bool:
    return label_key(label) in LABEL_ALIASES


def is_known_film_simulation(value: str) -> bool:
    key = alias_key(value)
    if key in FILM_SIMULATION_ALIASES:
        return True
    base = _strip_variant_suffix(value)
    return alias_key(base) in FILM_SIMULATION_ALIASES


def is_known_white_balance(value: str) -> bool:
    return alias_key(value) in WHITE_BALANCE_ALIASES


def _strip_variant_suffix(value: str) -> str:
    """Remove a parenthetical filter/tone suffix such as '(+Y, +R, +G)'."""

    text = re.sub(r"\([^)]*\)", " ", value or "")
    return re.sub(r"\s+", " ", text).strip()


def is_valid_http_url(value: str | None) -> bool:
    if not isinstance(value, str) or not value.strip():
        return False
    try:
        parsed = urlparse(value.strip())
    except ValueError:
        return False
    return parsed.scheme in ("http", "https") and bool(parsed.netloc)
