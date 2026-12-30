"""Normalize Fuji X Weekly source data into Fuji Recipe Studio's schema.

The parser produces raw `label` / `value` entries. This module maps labels and
values to the enum strings, numeric ranges and generation support rules used
by the Swift app, and records every unmapped, invalid or unsupported item as a
warning instead of silently dropping it.
"""

from __future__ import annotations

import re
from typing import Any

from .errors import NormalizationError
from .schema import (
    CAMERA_MODEL_GENERATIONS,
    CAMERA_MODEL_KEYS,
    CATEGORY_SENSOR_LABELS,
    ENUM_PARAMETER_VALUES,
    FILM_SIMULATION_ALIASES,
    FILM_SIMULATION_MIN_GENERATION,
    FILM_SIMULATIONS,
    LABEL_ALIASES,
    LEGACY_CAMERA_MODEL_GENERATIONS,
    PARAMETER_GENERATION_LIMITS,
    PARAMETER_KEYS,
    PARAMETER_RANGES,
    SENSOR_GENERATION,
    WHITE_BALANCE_ALIASES,
    WHITE_BALANCE_MIN_GENERATION,
    alias_key,
    is_valid_http_url,
    label_key,
)
from .utils import canonical_url

_NUMBER_RE = re.compile(r"^\s*([+-]?)\s*(\d+(?:\.\d+)?)")
_MINUSES = str.maketrans({"−": "-", "–": "-", "—": "-", "﹣": "-"})


def warning(code: str, message: str, **details: Any) -> dict[str, Any]:
    item: dict[str, Any] = {"code": code, "message": message}
    for key, value in details.items():
        if value is not None:
            item[key] = value
    return item


def format_warning(item: dict[str, Any] | str) -> str:
    if isinstance(item, dict):
        code = item.get("code", "warning")
        message = item.get("message", "")
        return f"[{code}] {message}" if message else f"[{code}]"
    return str(item)


def _clean_value(value: Any) -> str:
    text = str(value or "").replace("\xa0", " ").replace("\u200b", "")
    return re.sub(r"\s+", " ", text).strip()


def _strip_parenthetical(value: str) -> str:
    return _clean_value(re.sub(r"\([^)]*\)", " ", value or ""))


def parse_number(value: Any) -> float | None:
    text = _clean_value(value).translate(_MINUSES)
    match = _NUMBER_RE.match(text)
    if not match:
        return None
    return float(f"{match.group(1) or ''}{match.group(2)}")


def normalize_camera_model(text: str | None) -> str:
    """Return the exact app raw value for supported cameras.

    Unsupported but recognized camera names are returned as their normalized
    key (for example ``x100f``); callers can resolve those through
    :func:`resolve_camera_model`.
    """

    if not text:
        return ""
    value = str(text).lower().replace("fujifilm", " ").replace("fuji", " ")
    key = re.sub(r"[^a-z0-9]+", "", value)
    if not key:
        return ""
    return CAMERA_MODEL_KEYS.get(key, key)


def _camera_raw_models(parsed: dict[str, Any]) -> list[str]:
    raw: list[str] = []
    models = parsed.get("camera_models")
    if isinstance(models, (list, tuple)):
        raw.extend(str(item) for item in models if item)
    elif models:
        raw.append(str(models))
    if parsed.get("camera_model"):
        raw.append(str(parsed["camera_model"]))
    result: list[str] = []
    seen: set[str] = set()
    for item in raw:
        cleaned = _clean_value(item)
        if not cleaned:
            continue
        dedupe = normalize_camera_model(cleaned)
        if dedupe and dedupe not in seen:
            seen.add(dedupe)
            result.append(cleaned)
    return result


def _generation_from_sensors(sensors: list[str] | tuple[str, ...] | None) -> tuple[int | None, str | None]:
    for label in sensors or []:
        cleaned = _clean_value(label)
        if not cleaned:
            continue
        canonical_sensor = CATEGORY_SENSOR_LABELS.get(cleaned.lower(), cleaned)
        if canonical_sensor in SENSOR_GENERATION:
            return SENSOR_GENERATION[canonical_sensor], canonical_sensor
        # Tolerate labels like "X-Trans IV" with different spacing/case.
        key = re.sub(r"[^a-z0-9]+", "", canonical_sensor.lower())
        for known, generation in SENSOR_GENERATION.items():
            if re.sub(r"[^a-z0-9]+", "", known.lower()) == key:
                return generation, known
    return None, None


def resolve_camera_model(
    parsed: dict[str, Any],
    warnings: list[dict[str, Any]],
) -> tuple[str, int]:
    """Resolve a valid app camera model and generation with visible warnings."""

    raw_models = _camera_raw_models(parsed)
    supported: list[tuple[str, str]] = []
    legacy: list[tuple[str, str, int]] = []
    for raw in raw_models:
        normalized = normalize_camera_model(raw)
        if normalized in CAMERA_MODEL_GENERATIONS:
            supported.append((raw, normalized))
        elif normalized in LEGACY_CAMERA_MODEL_GENERATIONS:
            legacy.append((raw, normalized, LEGACY_CAMERA_MODEL_GENERATIONS[normalized]))

    if supported:
        raw, model = supported[0]
        return model, CAMERA_MODEL_GENERATIONS[model]

    if legacy:
        raw, key, generation = legacy[0]
        model = _representative(generation)
        warnings.append(
            warning(
                "camera_model_approximated",
                f"Camera model '{raw}' is not in Fuji Recipe Studio; using "
                f"{_display_model(model)} (Gen {generation}) as the closest supported model.",
                field="cameraModel",
                value=raw,
            )
        )
        return model, CAMERA_MODEL_GENERATIONS[model]

    generation, sensor = _generation_from_sensors(parsed.get("sensor_generations"))
    if generation is not None:
        model = _representative(generation)
        warnings.append(
            warning(
                "camera_model_inferred",
                f"No supported camera model was named; inferred "
                f"{_display_model(model)} (Gen {generation}) from {sensor}.",
                field="cameraModel",
            )
        )
        return model, CAMERA_MODEL_GENERATIONS[model]

    # Never silently assume X-T4: record the fallback explicitly.
    warnings.append(
        warning(
            "camera_model_fallback",
            "No camera model or sensor generation was identified; using X-T4 as a fallback.",
            field="cameraModel",
        )
    )
    return "xt4", CAMERA_MODEL_GENERATIONS["xt4"]


def _representative(generation: int) -> str:
    from .schema import GENERATION_REPRESENTATIVE

    return GENERATION_REPRESENTATIVE.get(generation, "xt4")


def _display_model(model: str) -> str:
    display = {
        "xt1": "X-T1",
        "xt2": "X-T2",
        "xt3": "X-T3",
        "xt30": "X-T30",
        "xpro2": "X-Pro2",
        "xt4": "X-T4",
        "xpro3": "X-Pro3",
        "xe4": "X-E4",
        "xt30ii": "X-T30 II",
        "xs10": "X-S10",
        "x100v": "X100V",
        "xt5": "X-T5",
        "xh2": "X-H2",
        "xh2s": "X-H2S",
        "xt30iii": "X-T30 III",
        "x100vi": "X100VI",
        "xt6": "X-T6",
        "gfx50s": "GFX 50S",
        "gfx50r": "GFX 50R",
        "gfx100": "GFX 100",
        "gfx100s": "GFX 100S",
        "gfx50sii": "GFX 50S II",
        "xs20": "X-S20",
        "gfx100ii": "GFX 100 II",
        "gfx100sii": "GFX 100S II",
        "xm5": "X-M5",
        "gfx100rf": "GFX 100RF",
        "gfxEterna55": "GFX ETERNA 55",
    }
    return display.get(model, model)


# ---------------------------------------------------------------------------
# Enum / value normalization
# ---------------------------------------------------------------------------


def _canonical_from_alias(value: str, aliases: dict[str, str]) -> str | None:
    text = _clean_value(value)
    if not text:
        return None
    key = alias_key(text)
    if key in aliases:
        return aliases[key]
    stripped = _strip_parenthetical(text)
    if stripped and stripped != text:
        key = alias_key(stripped)
        if key in aliases:
            return aliases[key]
    return None


def normalize_film_simulation(value: Any) -> tuple[str | None, str | None]:
    """Return (canonical app value, variant note) for a raw film simulation."""

    text = _clean_value(value)
    if not text:
        return None, None
    key = alias_key(text)
    canonical = FILM_SIMULATION_ALIASES.get(key)
    if canonical is None:
        stripped = _strip_parenthetical(text)
        if stripped and stripped != text:
            canonical = FILM_SIMULATION_ALIASES.get(alias_key(stripped))
            if canonical:
                return canonical, f"Filter/tone suffix stripped from '{text}'"
        return None, None
    variant = None
    if re.search(r"(?:\+|\bplus\b)\s*(?:g|y|r)\b|\([^)]*\)", text, re.I) or key != alias_key(canonical):
        # Only note real filter variants, not harmless punctuation/spacing.
        if re.search(r"(?:\+|\bplus\b)\s*(?:g|y|r)\b|\([^)]*\)", text, re.I):
            variant = f"Filter/tone variant '{text}' mapped to base film simulation '{canonical}'"
    return canonical, variant


def normalize_white_balance_mode(value: Any) -> str | None:
    text = _clean_value(value)
    if not text:
        return None
    # Numeric Kelvin ("3200K", "5600 K", "5000") is Color Temperature.
    if re.fullmatch(r"\d{4,5}\s*k?", text, re.I):
        return "Color Temperature"
    canonical = _canonical_from_alias(text, WHITE_BALANCE_ALIASES)
    return canonical


def _normalize_dynamic_range(raw: str) -> str | None:
    key = re.sub(r"[^a-z0-9]+", "", raw.lower())
    if key in ("drauto", "auto"):
        return "Auto"
    mapping = {"dr100": "DR100", "dr200": "DR200", "dr400": "DR400"}
    return mapping.get(key)


def _normalize_enum_choice(key: str, raw: str) -> str | None:
    text = _clean_value(raw)
    if not text:
        return None
    lowered = text.lower()
    if key == "dynamicRange":
        return _normalize_dynamic_range(text)
    if key in ("dRangePriority",):
        for value in ENUM_PARAMETER_VALUES[key]:
            if lowered == value.lower():
                return value
        aliases = {"none": "Off", "off": "Off", "auto": "Auto", "weak": "Weak", "strong": "Strong"}
        return aliases.get(lowered)
    if key == "areaOptimalDRange":
        if lowered in ("on", "yes", "true", "enabled"):
            return "On"
        if lowered in ("off", "no", "false", "disabled"):
            return "Off"
        return None
    if key in ("colorChromeEffect", "colorChromeFXBlue", "grainRoughness", "smoothSkin"):
        aliases = {
            "off": "Off",
            "none": "Off",
            "weak": "Weak",
            "low": "Weak",
            "light": "Weak",
            "strong": "Strong",
            "high": "Strong",
        }
        return aliases.get(lowered)
    if key == "grainSize":
        aliases = {"small": "Small", "s": "Small", "large": "Large", "l": "Large"}
        return aliases.get(lowered)
    for value in ENUM_PARAMETER_VALUES.get(key, ()):
        if lowered == value.lower():
            return value
    return None


# ---------------------------------------------------------------------------
# Numeric / parameter helpers
# ---------------------------------------------------------------------------


def _clamp_and_warn_int(
    key: str,
    raw: str,
    warnings: list[dict[str, Any]],
) -> int | None:
    spec = PARAMETER_RANGES[key]
    number = parse_number(raw)
    if number is None:
        warnings.append(
            warning(
                "invalid_value",
                f"{key}: could not parse number from '{raw}'; value skipped.",
                field=key,
                value=raw,
            )
        )
        return None
    if abs(number - round(number)) > 1e-9:
        warnings.append(
            warning(
                "invalid_value",
                f"{key}: expected a whole number but found '{raw}'; value skipped.",
                field=key,
                value=raw,
            )
        )
        return None
    value = int(round(number))
    low, high = spec["min"], spec["max"]
    if value < low or value > high:
        clamped = max(low, min(high, value))
        warnings.append(
            warning(
                "value_out_of_range",
                f"{key}: '{raw}' is outside {low}...{high}; clamped to {clamped}.",
                field=key,
                value=raw,
            )
        )
        value = clamped
    return value


def _clamp_and_warn_step(
    key: str,
    raw: str,
    warnings: list[dict[str, Any]],
) -> float | None:
    spec = PARAMETER_RANGES[key]
    number = parse_number(raw)
    if number is None:
        warnings.append(
            warning(
                "invalid_value",
                f"{key}: could not parse number from '{raw}'; value skipped.",
                field=key,
                value=raw,
            )
        )
        return None
    low, high, step = spec["min"], spec["max"], spec["step"]
    snapped = round(number / step) * step
    if abs(snapped - number) > 1e-6:
        warnings.append(
            warning(
                "value_snapped_to_step",
                f"{key}: '{raw}' is not a {step:g} step; snapped to {snapped:g}.",
                field=key,
                value=raw,
            )
        )
    if snapped < low or snapped > high:
        clamped = max(low, min(high, snapped))
        warnings.append(
            warning(
                "value_out_of_range",
                f"{key}: '{raw}' is outside {low:g}...{high:g}; clamped to {clamped:g}.",
                field=key,
                value=raw,
            )
        )
        snapped = clamped
    return float(snapped)


def _generation_supported(key: str, value: Any, generation: int) -> bool:
    if key == "filmSimulation" and isinstance(value, str):
        return generation >= FILM_SIMULATION_MIN_GENERATION.get(value, 2)
    if key == "whiteBalance" and isinstance(value, str):
        return generation >= WHITE_BALANCE_MIN_GENERATION.get(value, 2)
    if key not in PARAMETER_GENERATION_LIMITS:
        return True
    minimum, maximum = PARAMETER_GENERATION_LIMITS[key]
    if generation < minimum:
        return False
    if maximum is not None and generation > maximum:
        return False
    return True


def _warn_if_unsupported(
    key: str,
    value: Any,
    generation: int,
    model: str,
    warnings: list[dict[str, Any]],
) -> None:
    if not _generation_supported(key, value, generation):
        warnings.append(
            warning(
                "setting_unsupported_for_generation",
                f"{key} = {value} is preserved but not supported by {_display_model(model)} "
                f"(Gen {generation}); the app will store it and omit it when writing to the camera.",
                field=key,
                value=value,
            )
        )


def _store_parameter(
    params: dict[str, Any],
    key: str,
    value: Any,
    generation: int,
    model: str,
    warnings: list[dict[str, Any]],
) -> None:
    params[key] = value
    _warn_if_unsupported(key, value, generation, model, warnings)


def _normalize_white_balance(
    raw: str,
    params: dict[str, Any],
    generation: int,
    model: str,
    warnings: list[dict[str, Any]],
) -> None:
    value = _clean_value(raw)
    if not value:
        return

    def find_shift(axis: str) -> int | None:
        names = ("Red", "R") if axis == "R" else ("Blue", "B")
        joined = "|".join(names)
        # "+2 Red" / "-5 Blue" (most Fuji X Weekly pages).
        match = re.search(rf"([+-]?\s*\d+)\s*(?:{joined})\b", value, re.I)
        if not match:
            # "Red: +2" / "B: -5" forms.
            match = re.search(rf"\b(?:{joined})\s*[:=]?\s*([+-]?\s*\d+)\b", value, re.I)
        if not match:
            return None
        number = parse_number(match.group(1))
        if number is None:
            return None
        return int(round(number))

    shift_r = find_shift("R")
    shift_b = find_shift("B")
    if shift_r is not None:
        value_r = max(-9, min(9, shift_r))
        if value_r != shift_r:
            warnings.append(
                warning(
                    "value_out_of_range",
                    f"wbShiftR: '{shift_r}' is outside -9...9; clamped to {value_r}.",
                    field="wbShiftR",
                    value=shift_r,
                )
            )
        _store_parameter(params, "wbShiftR", value_r, generation, model, warnings)
    if shift_b is not None:
        value_b = max(-9, min(9, shift_b))
        if value_b != shift_b:
            warnings.append(
                warning(
                    "value_out_of_range",
                    f"wbShiftB: '{shift_b}' is outside -9...9; clamped to {value_b}.",
                    field="wbShiftB",
                    value=shift_b,
                )
            )
        _store_parameter(params, "wbShiftB", value_b, generation, model, warnings)

    kelvin_match = re.search(r"\b(\d{4,5})\s*k\b", value, re.I)
    if not kelvin_match:
        # "White Balance: 5000, 0 Red & -2 Blue" style.
        head = re.split(r"[,;]", value, maxsplit=1)[0].strip()
        if re.fullmatch(r"\d{4,5}", head):
            kelvin_match = re.match(r"(\d{4,5})", head)
    if kelvin_match:
        kelvin_raw = int(kelvin_match.group(1))
        kelvin = max(2500, min(10000, kelvin_raw))
        if kelvin != kelvin_raw:
            warnings.append(
                warning(
                    "value_out_of_range",
                    f"whiteBalanceKelvin: '{kelvin_raw}' is outside 2500...10000; clamped to {kelvin}.",
                    field="whiteBalanceKelvin",
                    value=kelvin_raw,
                )
            )
        _store_parameter(params, "whiteBalanceKelvin", kelvin, generation, model, warnings)

    # The mode is the leading comma/semicolon segment with any shift phrases
    # and Kelvin expression removed.
    head = re.split(r"[,;]", value, maxsplit=1)[0].strip()
    head = re.sub(r"\b\d{4,5}\s*k\b", " ", head, flags=re.I)
    head = re.sub(
        r"[\s,&]*(?:[+-]?\s*\d+\s*(?:Red|Blue|R|B)\b|(?:Red|Blue|R|B)\s*[:=]?\s*[+-]?\s*\d+\b)",
        " ",
        head,
        flags=re.I,
    )
    head = re.sub(r"\([^)]*\)", " ", head)
    head = _clean_value(head).strip(" ,&;-")

    # "xx/yy": use xx if this camera supports it, otherwise yy, otherwise Auto.
    options = [part.strip() for part in re.split(r"\s*/\s*", head) if part.strip()] if head else []
    if len(options) > 1:
        chosen = next(
            (
                mode_option
                for mode_option in (normalize_white_balance_mode(option) for option in options)
                if mode_option and _generation_supported("whiteBalance", mode_option, generation)
            ),
            None,
        )
        if chosen is None:
            warnings.append(
                warning(
                    "white_balance_fallback",
                    f"whiteBalance: none of '{' / '.join(options)}' is available for "
                    f"{_display_model(model)}; using Auto.",
                    field="whiteBalance",
                    value=raw,
                )
            )
            chosen = "Auto"
        _store_parameter(params, "whiteBalance", chosen, generation, model, warnings)
        return

    mode: str | None
    if kelvin_match and (not head or head.lower() in ("kelvin", "color temperature", "colour temperature")):
        mode = "Color Temperature"
    elif head:
        mode = normalize_white_balance_mode(head)
    else:
        mode = None

    if mode:
        _store_parameter(params, "whiteBalance", mode, generation, model, warnings)
    elif head:
        warnings.append(
            warning(
                "unmapped_value",
                f"whiteBalance: could not map mode '{head}' from '{raw}'; value skipped.",
                field="whiteBalance",
                value=raw,
            )
        )
    elif shift_r is None and shift_b is None:
        warnings.append(
            warning(
                "invalid_value",
                f"whiteBalance: could not parse '{raw}'; value skipped.",
                field="whiteBalance",
                value=raw,
            )
        )


def _normalize_grain(
    raw: str,
    params: dict[str, Any],
    generation: int,
    model: str,
    warnings: list[dict[str, Any]],
) -> None:
    value = _clean_value(raw)
    if not value:
        return
    parts = [_clean_value(part) for part in re.split(r"[,;/]", value) if _clean_value(part)]
    if not parts:
        return
    for part in parts:
        strength = _normalize_enum_choice("grainRoughness", part)
        if strength is not None:
            _store_parameter(params, "grainRoughness", strength, generation, model, warnings)
            continue
        size = _normalize_enum_choice("grainSize", part)
        if size is not None:
            _store_parameter(params, "grainSize", size, generation, model, warnings)
            continue
        warnings.append(
            warning(
                "unmapped_value",
                f"grain effect: could not map '{part}' from '{raw}'; value skipped.",
                field="grainRoughness",
                value=raw,
            )
        )


def _normalize_toning(
    raw: str,
    params: dict[str, Any],
    generation: int,
    model: str,
    warnings: list[dict[str, Any]],
) -> None:
    value = _clean_value(raw)
    found = False
    for field, pattern in (
        ("monochromaticWC", r"\bWC\s*[:=]?\s*([+-]?\s*\d+)\b"),
        ("monochromaticMG", r"\bMG\s*[:=]?\s*([+-]?\s*\d+)\b"),
    ):
        match = re.search(pattern, value, re.I)
        if not match:
            continue
        found = True
        parsed = _clamp_and_warn_int(field, match.group(1), warnings)
        if parsed is not None:
            _store_parameter(params, field, parsed, generation, model, warnings)
    if not found:
        warnings.append(
            warning(
                "unmapped_value",
                f"toning: could not parse WC/MG values from '{raw}'; value skipped.",
                field="monochromaticWC",
                value=raw,
            )
        )


def _normalize_single_parameter(
    key: str,
    raw: str,
    params: dict[str, Any],
    generation: int,
    model: str,
    warnings: list[dict[str, Any]],
) -> None:
    value = _clean_value(raw)
    if not value:
        warnings.append(
            warning("missing_value", f"{key}: empty value; setting skipped.", field=key)
        )
        return

    if key in PARAMETER_RANGES:
        spec = PARAMETER_RANGES[key]
        if spec["kind"] == "int":
            parsed = _clamp_and_warn_int(key, value, warnings)
        elif spec["kind"] == "float":
            parsed = _clamp_and_warn_step(key, value, warnings)
        else:
            parsed = _normalize_enum_choice(key, value)
            if parsed is None:
                warnings.append(
                    warning(
                        "unmapped_value",
                        f"{key}: could not map '{value}' to one of {', '.join(spec['values'])}; value skipped.",
                        field=key,
                        value=value,
                    )
                )
                return
        if parsed is not None:
            _store_parameter(params, key, parsed, generation, model, warnings)
        return

    if key in ENUM_PARAMETER_VALUES:
        parsed = _normalize_enum_choice(key, value)
        if parsed is None:
            warnings.append(
                warning(
                    "unmapped_value",
                    f"{key}: could not map '{value}' to one of {', '.join(ENUM_PARAMETER_VALUES[key])}; value skipped.",
                    field=key,
                    value=value,
                )
            )
            return
        _store_parameter(params, key, parsed, generation, model, warnings)


# ---------------------------------------------------------------------------
# Top-level normalization
# ---------------------------------------------------------------------------


# Label key -> recipe.json field that keeps the source text for comments.
# The text is stored exactly as written in the article, e.g.
# "+1/3 to +2/3 (typically)" or "Auto, up to ISO 6400".
SHOOTING_SETTING_LABELS = {
    "iso": "isoSetting",
    "exposure compensation": "exposureCompensation",
}


def normalize_recipe(parsed: dict[str, Any]) -> dict[str, Any]:
    """Normalize one parsed article into app-schema values plus warnings."""

    if not isinstance(parsed, dict):
        raise NormalizationError("Parsed recipe is not an object")
    if parsed.get("normalized") is True:
        return dict(parsed)

    warnings: list[dict[str, Any]] = list(parsed.get("warnings") or [])
    unmapped_settings: list[dict[str, str]] = []
    name = _clean_value(parsed.get("name")) or "Untitled Recipe"
    raw_source_url = _clean_value(parsed.get("source_url"))
    raw_recipe_url = _clean_value(parsed.get("recipe_url")) or raw_source_url
    recipe_url = canonical_url(raw_recipe_url) if raw_recipe_url else ""
    if recipe_url and not is_valid_http_url(recipe_url):
        warnings.append(
            warning(
                "invalid_recipe_url",
                f"Source URL '{raw_recipe_url}' is not an absolute http/https URL; it will not be exported.",
                field="recipe_url",
                value=raw_recipe_url,
            )
        )
        recipe_url = ""
    source_url = canonical_url(raw_source_url) if raw_source_url else recipe_url
    if source_url and not is_valid_http_url(source_url):
        source_url = recipe_url

    camera_model, generation = resolve_camera_model(parsed, warnings)
    params: dict[str, Any] = {}
    shooting: dict[str, str] = {}
    film_raw = _clean_value(parsed.get("film_simulation")) or None
    raw_settings = parsed.get("raw_settings")
    legacy_parameters = parsed.get("parameters") if raw_settings is None else None
    used_settings = False

    if isinstance(legacy_parameters, dict) and legacy_parameters:
        used_settings = True
        for key, value in legacy_parameters.items():
            if key == "filmSimulation":
                film_raw = _clean_value(value)
            elif key in PARAMETER_KEYS:
                # Already-mapped app values (used by direct mapper callers)
                # still go through the same range/enum validation.
                _normalize_single_parameter(
                    key, str(value), params, generation, camera_model, warnings
                )
            else:
                unmapped_settings.append({"label": str(key), "value": str(value)})
                warnings.append(
                    warning(
                        "unmapped_setting",
                        f"Unmapped setting ignored: {key}: {value}",
                        field=str(key),
                        value=str(value),
                    )
                )
    elif isinstance(raw_settings, (list, tuple)):
        used_settings = True
        for entry in raw_settings:
            if not isinstance(entry, dict):
                continue
            label = _clean_value(entry.get("label"))
            raw_value = _clean_value(entry.get("value"))
            if not raw_value:
                continue
            if not label:
                # A standalone line before the labeled settings is normally the
                # film simulation (Classic Chrome, Provia/STD, ...).
                if film_raw is None:
                    film_raw = raw_value
                elif alias_key(raw_value) != alias_key(film_raw):
                    warnings.append(
                        warning(
                            "unlabeled_setting",
                            f"Unlabeled block line ignored: {raw_value}",
                            value=raw_value,
                        )
                    )
                continue
            shooting_field = SHOOTING_SETTING_LABELS.get(label_key(label))
            if shooting_field is not None:
                shooting[shooting_field] = raw_value
                continue
            key = LABEL_ALIASES.get(label_key(label))
            if key is None:
                unmapped_settings.append({"label": label, "value": raw_value})
                warnings.append(
                    warning(
                        "unmapped_setting",
                        f"Unmapped setting ignored: {label}: {raw_value}",
                        field=label,
                        value=raw_value,
                    )
                )
                continue
            if key == "filmSimulation":
                film_raw = raw_value
            elif key == "whiteBalance":
                _normalize_white_balance(raw_value, params, generation, camera_model, warnings)
            elif key == "toning":
                _normalize_toning(raw_value, params, generation, camera_model, warnings)
            elif key == "grainRoughness":
                _normalize_grain(raw_value, params, generation, camera_model, warnings)
            elif key == "whiteBalanceKelvin":
                parsed_kelvin = _clamp_and_warn_int("whiteBalanceKelvin", raw_value, warnings)
                if parsed_kelvin is not None:
                    _store_parameter(
                        params, "whiteBalanceKelvin", parsed_kelvin, generation, camera_model, warnings
                    )
                    if "whiteBalance" not in params:
                        _store_parameter(
                            params, "whiteBalance", "Color Temperature", generation, camera_model, warnings
                        )
            else:
                _normalize_single_parameter(
                    key, raw_value, params, generation, camera_model, warnings
                )

    if parsed.get("extraction", {}).get("recipe_blocks_found", 1) > 1:
        warnings.append(
            warning(
                "multiple_recipes_detected",
                f"{parsed['extraction']['recipe_blocks_found']} recipe blocks were found; "
                "only the first one was normalized. Export the other block separately if needed.",
            )
        )

    if not used_settings and not film_raw:
        raise NormalizationError(
            "No recipe settings were found in the article",
            url=recipe_url or source_url or None,
            recipe_name=name,
        )

    film_value = film_raw or ""
    canonical_film: str
    if not film_value:
        canonical_film = "PROVIA / Standard"
        warnings.append(
            warning(
                "film_simulation_missing",
                "Film simulation was not found; using PROVIA / Standard as a fallback.",
                field="filmSimulation",
            )
        )
    else:
        canonical_film, variant_note = normalize_film_simulation(film_value)
        if canonical_film is None:
            canonical_film = "PROVIA / Standard"
            warnings.append(
                warning(
                    "unsupported_film_simulation",
                    f"Film simulation '{film_value}' is not in Fuji Recipe Studio; using "
                    "PROVIA / Standard as a fallback.",
                    field="filmSimulation",
                    value=film_value,
                )
            )
        else:
            if variant_note:
                warnings.append(
                    warning(
                        "film_simulation_variant",
                        variant_note,
                        field="filmSimulation",
                        value=film_value,
                    )
                )
            _warn_if_unsupported(
                "filmSimulation", canonical_film, generation, camera_model, warnings
            )

    if not params and not film_value:
        raise NormalizationError(
            "No recognizable recipe parameters were found in the article",
            url=recipe_url or source_url or None,
            recipe_name=name,
        )

    extraction = dict(parsed.get("extraction") or {})
    extraction.update(
        {
            "settings_count": len(raw_settings) if isinstance(raw_settings, (list, tuple)) else len(params),
            "recognized_parameter_count": len(params),
            "unmapped_setting_count": len(unmapped_settings),
            "warning_count": len(warnings),
            "normalization_version": "0.3.0",
        }
    )
    normalized = dict(parsed)
    normalized.update(
        {
            "normalized": True,
            "id": parsed.get("id") or "",
            "name": name,
            "source_url": source_url or recipe_url or None,
            "recipe_url": recipe_url or None,
            "camera_model": camera_model,
            "camera_generation": generation,
            "source_camera_models": [m.strip() for m in _camera_raw_models(parsed)],
            "film_simulation": canonical_film,
            "source_film_simulation": film_value or None,
            "parameters": params,
            "shooting_settings": shooting,
            "warnings": warnings,
            "unmapped_settings": unmapped_settings,
            "extraction": extraction,
        }
    )
    return normalized


# ---------------------------------------------------------------------------
# Validation of the exported recipe.json
# ---------------------------------------------------------------------------


def validate_recipe_json(
    recipe: dict[str, Any],
    *,
    url: str | None = None,
    recipe_name: str | None = None,
) -> None:
    """Raise :class:`ValidationError` when a recipe cannot be decoded by the app."""

    from .errors import ValidationError
    from .schema import CAMERA_MODEL_RAW_VALUES, is_valid_http_url

    name = recipe_name or (str(recipe.get("name")) if isinstance(recipe, dict) else None)
    source = url or (recipe.get("recipe_url") if isinstance(recipe, dict) else None)

    def fail(message: str) -> None:
        raise ValidationError(message, url=source or None, recipe_name=name)

    if not isinstance(recipe, dict):
        fail("Exported recipe is not a JSON object")
    if not isinstance(recipe.get("name"), str) or not recipe["name"].strip():
        fail("Recipe name is missing")
    if not isinstance(recipe.get("id"), str) or not recipe["id"]:
        fail("Recipe id is missing")
    if recipe.get("cameraModel") not in CAMERA_MODEL_RAW_VALUES:
        fail(f"Invalid cameraModel '{recipe.get('cameraModel')}'")
    if recipe.get("filmSimulation") not in FILM_SIMULATIONS:
        fail(f"Invalid filmSimulation '{recipe.get('filmSimulation')}'")
    if recipe.get("previewMode") not in ("reference", "live"):
        fail(f"Invalid previewMode '{recipe.get('previewMode')}'")
    for field in ("createdAt", "updatedAt"):
        if not isinstance(recipe.get(field), str) or not recipe[field]:
            fail(f"{field} is missing")
    recipe_url = recipe.get("recipe_url")
    if recipe_url is not None and (not isinstance(recipe_url, str) or not is_valid_http_url(recipe_url)):
        fail(f"Invalid recipe_url '{recipe_url}'")
    additional_setting = recipe.get("additionalSetting")
    if additional_setting is not None:
        if not isinstance(additional_setting, dict):
            fail("additionalSetting must be an object")
        for key, value in additional_setting.items():
            if key not in ("isoSetting", "exposureCompensation"):
                fail(f"Unsupported additionalSetting '{key}'")
            if not isinstance(value, str):
                fail(f"additionalSetting.{key} must be a string")
    for legacy_key in ("isoSetting", "exposureCompensation"):
        if legacy_key in recipe and not isinstance(recipe[legacy_key], str):
            fail(f"{legacy_key} must be a string")

    parameters = recipe.get("parameters")
    if not isinstance(parameters, dict):
        fail("parameters must be an object")
    for key, value in parameters.items():
        if key not in PARAMETER_KEYS:
            fail(f"Unsupported parameter '{key}'")
        if key in ENUM_PARAMETER_VALUES:
            if value not in ENUM_PARAMETER_VALUES[key]:
                fail(f"{key} has invalid value '{value}'")
            continue
        spec = PARAMETER_RANGES[key]
        kind = spec["kind"]
        if kind == "enum":
            if value not in spec["values"]:
                fail(f"{key} has invalid value '{value}'")
            continue
        if isinstance(value, bool) or not isinstance(value, (int, float)):
            fail(f"{key} must be a number, got '{value}'")
            continue
        if kind == "int":
            if not isinstance(value, int):
                fail(f"{key} must be an integer, got '{value}'")
            else:
                if not (spec["min"] <= value <= spec["max"]):
                    fail(f"{key} value {value} is outside {spec['min']}...{spec['max']}")
        else:
            number = float(value)
            if not (spec["min"] <= number <= spec["max"]):
                fail(f"{key} value {value} is outside {spec['min']}...{spec['max']}")
            step = spec.get("step")
            if step and abs(round(number / step) * step - number) > 1e-6:
                fail(f"{key} value {value} is not a multiple of {step}")
