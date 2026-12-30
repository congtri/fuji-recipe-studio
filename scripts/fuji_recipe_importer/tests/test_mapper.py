from __future__ import annotations

import json
import zipfile
from pathlib import Path
from unittest.mock import patch

import pytest

from fuji_recipe_importer.errors import ValidationError
from fuji_recipe_importer.package_builder import build_frecipe
from fuji_recipe_importer.parser import parse_recipe
from fuji_recipe_importer.recipe_mapper import build_recipe_json, map_parameter
from fuji_recipe_importer.normalization import normalize_recipe, validate_recipe_json

FIXTURES = Path(__file__).parent / "fixtures"


def _html(*, canonical: str | None = None, film: str = "Classic Chrome") -> str:
    meta = f'<link rel="canonical" href="{canonical}">' if canonical else ""
    return f"""
    <html><head>{meta}</head><body><article>
      <h1 class="entry-title">Test Recipe</h1>
      <p>Film Simulation: {film}<br>
      Dynamic Range: DR400<br>
      Highlight: +1<br>
      Shadow: -0.5<br>
      Color: +2<br>
      White Balance: Daylight, +1 Red &amp; -2 Blue</p>
      <img src="/sample.jpg" alt="sample">
    </article></body></html>
    """


def test_build_recipe_json_emits_exact_app_schema_and_recipe_url():
    source_url = "https://fujixweekly.com/2024/01/02/test-recipe/"
    parsed = parse_recipe(_html(canonical=source_url), "https://fujixweekly.com/redirect/")
    recipe = build_recipe_json(parsed)

    assert set(recipe) == {
        "cameraModel",
        "cover_photo_id",
        "createdAt",
        "filmSimulation",
        "id",
        "isFavorite",
        "name",
        "parameters",
        "previewMode",
        "recipe_url",
        "updatedAt",
    }
    assert recipe["name"] == "Test Recipe"
    assert recipe["cameraModel"] == "xt4"  # no camera info -> explicit fallback
    assert recipe["filmSimulation"] == "Classic Chrome"
    assert recipe["recipe_url"] == source_url
    assert recipe["cover_photo_id"] == "sample_01"
    assert recipe["previewMode"] == "reference"
    assert recipe["isFavorite"] is False
    assert recipe["parameters"] == {
        "dynamicRange": "DR400",
        "highlight": 1.0,
        "shadow": -0.5,
        "color": 2,
        "wbShiftR": 1,
        "wbShiftB": -2,
        "whiteBalance": "Daylight",
    }
    assert recipe["id"] == build_recipe_json(parsed)["id"]
    validate_recipe_json(recipe)


def test_build_recipe_json_omits_recipe_url_when_no_source_url_and_no_images():
    parsed = parse_recipe(
        """<html><body><article><h1 class="entry-title">No Link</h1>
        <p>Film Simulation: Velvia<br>Dynamic Range: DR200</p></article></body></html>""",
        "",
    )
    normalized = normalize_recipe(parsed)
    assert "invalid_recipe_url" not in [w["code"] for w in normalized["warnings"]]
    recipe = build_recipe_json(parsed)
    assert "recipe_url" not in recipe
    assert recipe["cover_photo_id"] is None
    validate_recipe_json(recipe)

    recipe_with_invalid = build_recipe_json(
        {
            "name": "Invalid URL",
            "source_url": "javascript:alert(1)",
            "camera_model": "X-T5",
            "film_simulation": "Classic Chrome",
            "raw_settings": [{"label": "Dynamic Range", "value": "DR200"}],
        }
    )
    assert "recipe_url" not in recipe_with_invalid


def test_invalid_recipe_url_warns_and_is_not_exported():
    normalized = normalize_recipe(
        {
            "name": "Bad URL",
            "recipe_url": "ftp://example.com/recipe.html",
            "camera_model": "X-T5",
            "film_simulation": "Classic Chrome",
            "raw_settings": [{"label": "Dynamic Range", "value": "DR200"}],
        }
    )
    assert normalized["recipe_url"] is None
    assert "invalid_recipe_url" in [w["code"] for w in normalized["warnings"]]
    recipe = build_recipe_json(
        {
            "name": "Bad URL",
            "recipe_url": "ftp://example.com/recipe.html",
            "camera_model": "X-T5",
            "film_simulation": "Classic Chrome",
            "raw_settings": [{"label": "Dynamic Range", "value": "DR200"}],
        }
    )
    assert "recipe_url" not in recipe


def test_build_recipe_json_accepts_legacy_parameters_dictionary():
    recipe = build_recipe_json(
        {
            "name": "Legacy",
            "source_url": "https://fujixweekly.com/legacy/",
            "camera_model": "X-T4",
            "film_simulation": "Classic Chrome",
            "parameters": {"highlight": 1, "shadow": -1.5, "color": 3},
        }
    )
    assert recipe["cameraModel"] == "xt4"
    assert recipe["filmSimulation"] == "Classic Chrome"
    assert recipe["parameters"] == {"highlight": 1.0, "shadow": -1.5, "color": 3}
    assert recipe["recipe_url"] == "https://fujixweekly.com/legacy/"


@pytest.mark.parametrize(
    "mutate, message",
    [
        (lambda r: r.update(cameraModel="unknown"), "Invalid cameraModel"),
        (lambda r: r.update(filmSimulation="Forte Chrome"), "Invalid filmSimulation"),
        (lambda r: r.update(previewMode="other"), "Invalid previewMode"),
        (lambda r: r.update(name=""), "Recipe name is missing"),
        (lambda r: r.update(id=""), "Recipe id is missing"),
        (lambda r: r.update(createdAt=""), "createdAt is missing"),
        (lambda r: r.update(recipe_url="file:///tmp/a"), "Invalid recipe_url"),
        (lambda r: r.update(additionalSetting="ISO 800"), "additionalSetting must be an object"),
        (lambda r: r.update(additionalSetting={"isoSetting": 800}), "additionalSetting.isoSetting must be a string"),
        (lambda r: r.update(additionalSetting={"unknown": "x"}), "Unsupported additionalSetting"),
        (lambda r: r["parameters"].update(highlight=-2.5), "outside"),
        (lambda r: r["parameters"].update(highlight=0.25), "multiple of"),
        (lambda r: r["parameters"].update(color=2.5), "must be an integer"),
        (lambda r: r["parameters"].update(color=9), "outside"),
        (lambda r: r["parameters"].update(whiteBalance="Alien"), "invalid value"),
        (lambda r: r["parameters"].update(notAKey=1), "Unsupported parameter"),
        (lambda r: r.update(parameters=[]), "parameters must be an object"),
    ],
)
def test_validate_recipe_json_rejects_values_the_app_cannot_decode(mutate, message):
    recipe = {
        "cameraModel": "xt4",
        "cover_photo_id": None,
        "createdAt": "2026-01-01T00:00:00Z",
        "filmSimulation": "Classic Chrome",
        "id": "A1000000-0000-4000-8000-000000000001",
        "isFavorite": False,
        "name": "Valid",
        "parameters": {"highlight": 1.0, "shadow": -0.5, "color": 2, "whiteBalance": "Daylight"},
        "previewMode": "reference",
        "updatedAt": "2026-01-01T00:00:00Z",
    }
    mutate(recipe)
    with pytest.raises(ValidationError) as error:
        validate_recipe_json(recipe, url="https://fujixweekly.com/x/", recipe_name="Valid")
    assert error.value.category == "validation"
    assert message in error.value.message
    assert error.value.url == "https://fujixweekly.com/x/"
    assert error.value.recipe_name == "Valid"


def test_build_recipe_json_raises_validation_error_when_normalizer_output_is_invalid():
    invalid = {
        "normalized": True,
        "name": "Broken",
        "source_url": "https://fujixweekly.com/broken/",
        "recipe_url": "https://fujixweekly.com/broken/",
        "camera_model": "not-a-camera",
        "film_simulation": "Classic Chrome",
        "parameters": {},
    }
    with patch("fuji_recipe_importer.recipe_mapper.normalize_recipe", return_value=invalid):
        with pytest.raises(ValidationError) as error:
            build_recipe_json({"name": "Broken"})
    assert error.value.category == "validation"
    assert error.value.url == "https://fujixweekly.com/broken/"
    assert error.value.recipe_name == "Broken"
    assert "Invalid cameraModel" in error.value.message


def test_map_parameter_helper_keeps_label_alias_behavior():
    assert map_parameter("Noise Reduction", "-4") == ("highISONR", -4)
    assert map_parameter("Highlight", "+1") == ("highlight", 1.0)
    assert map_parameter("Unknown", "1") == (None, None)


def test_package_builder_preserves_recipe_url_in_recipe_json(tmp_path):
    recipe = build_recipe_json(
        parse_recipe(
            (FIXTURES / "xt5_fujifilm_negative.html").read_text(),
            "https://fujixweekly.com/redirect/",
        )
    )
    destination = tmp_path / "linked.frecipe"
    build_frecipe(recipe, [], destination)
    with zipfile.ZipFile(destination) as archive:
        assert set(archive.namelist()) == {"manifest.json", "recipe.json"}
        embedded = json.loads(archive.read("recipe.json"))
        manifest = json.loads(archive.read("manifest.json"))
    assert embedded["recipe_url"] == (
        "https://fujixweekly.com/2024/10/31/"
        "fujifilm-negative-fujifilm-x-t5-x-trans-v-film-simulation-recipe/"
    )
    assert embedded["cover_photo_id"] is None
    assert manifest["recipe_id"] == recipe["id"]
