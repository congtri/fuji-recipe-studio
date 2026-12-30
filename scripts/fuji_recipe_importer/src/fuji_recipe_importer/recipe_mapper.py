"""Map a normalized recipe dictionary to Fuji Recipe Studio's recipe.json."""

from __future__ import annotations

import re
from datetime import datetime, timezone
from typing import Any
from uuid import NAMESPACE_URL, uuid5

from .errors import ValidationError
from .normalization import normalize_recipe, validate_recipe_json
from .schema import LABEL_ALIASES, PARAMETER_RANGES, is_valid_http_url, label_key
from .utils import canonical_url, recipe_file_stem

# Compatibility helper for callers that only need source label -> app key.
PARAMETER_ALIASES = LABEL_ALIASES


def parse_value(key: str, value: str):
    value = re.sub(r"\s+", " ", str(value or "")).strip()
    if key in PARAMETER_RANGES:
        spec = PARAMETER_RANGES[key]
        if spec["kind"] in ("int", "float") and re.fullmatch(r"[+-]?\d+(?:\.\d+)?", value):
            number = float(value)
            return int(number) if spec["kind"] == "int" and number.is_integer() else number
    return value


def map_parameter(label: str, value: str):
    app_key = LABEL_ALIASES.get(label_key(label))
    if not app_key or not str(value or "").strip():
        return None, None
    return app_key, parse_value(app_key, value)


def iso_now() -> str:
    return datetime.now(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")


def _stable_timestamp(value: Any) -> str:
    if not value:
        return "2000-01-01T00:00:00Z"
    try:
        parsed = datetime.fromisoformat(str(value).replace("Z", "+00:00"))
        if parsed.tzinfo is None:
            parsed = parsed.replace(tzinfo=timezone.utc)
        return parsed.astimezone(timezone.utc).replace(microsecond=0).isoformat().replace("+00:00", "Z")
    except (TypeError, ValueError):
        return "2000-01-01T00:00:00Z"


def build_recipe_json(parsed: dict[str, Any], recipe_id: str | None = None) -> dict[str, Any]:
    """Normalize ``parsed`` and build a validated app ``recipe.json`` object."""

    normalized = normalize_recipe(parsed)
    # The recipe name is the short name from the article title, e.g. "Grizzly Ride".
    name = recipe_file_stem(normalized.get("name") or "") if normalized.get("name") else "Untitled Recipe"
    recipe_url = normalized.get("recipe_url") or ""
    if recipe_url:
        recipe_url = canonical_url(recipe_url)
        if not is_valid_http_url(recipe_url):
            recipe_url = ""

    recipe_uuid = recipe_id or str(
        uuid5(
            NAMESPACE_URL,
            recipe_url or normalized.get("source_url") or str(normalized.get("name") or "recipe"),
        )
    ).upper()
    created_at = _stable_timestamp(normalized.get("published_at"))
    updated_at = _stable_timestamp(normalized.get("updated_at") or normalized.get("published_at"))
    parameters = dict(normalized.get("parameters") or {})

    recipe: dict[str, Any] = {
        "cameraModel": normalized.get("camera_model") or "",
        "cover_photo_id": "sample_01" if normalized.get("images") else None,
        "createdAt": created_at,
        "filmSimulation": normalized.get("film_simulation") or "",
        "id": recipe_uuid,
        "isFavorite": False,
        "name": name,
        "parameters": parameters,
        "previewMode": "reference",
        "updatedAt": updated_at,
    }
    if recipe_url:
        recipe["recipe_url"] = recipe_url
    # Source text for ISO and exposure compensation, kept as written for the
    # Recipe Editor's manual camera settings section.
    shooting_settings = normalized.get("shooting_settings") or {}
    additional_setting = {
        key: shooting_settings[key]
        for key in ("isoSetting", "exposureCompensation")
        if key in shooting_settings
    }
    if additional_setting:
        recipe["additionalSetting"] = additional_setting

    try:
        validate_recipe_json(
            recipe,
            url=recipe_url or normalized.get("source_url"),
            recipe_name=name,
        )
    except ValidationError:
        raise
    except Exception as exc:  # pragma: no cover - defensive
        raise ValidationError(str(exc), url=recipe_url or None, recipe_name=name) from exc
    return recipe
