"""Regression tests built from real, gzip-compressed FUJI X WEEKLY articles."""

from __future__ import annotations

import gzip
from pathlib import Path

import pytest

from fuji_recipe_importer.normalization import normalize_recipe
from fuji_recipe_importer.parser import parse_recipe
from fuji_recipe_importer.recipe_mapper import build_recipe_json

REAL_FIXTURES = Path(__file__).parent / "fixtures" / "real_world"


def _load(name: str) -> str:
    with gzip.open(REAL_FIXTURES / name, "rt", encoding="utf-8") as handle:
        return handle.read()


CASES = [
    pytest.param(
        "fujixweekly_xt5_fujifilm_negative.html.gz",
        "https://fujixweekly.com/2024/10/31/fujifilm-negative-fujifilm-x-t5-x-trans-v-film-simulation-recipe/",
        "xt5",
        "REALA ACE",
        {
            "dynamicRange": "DR400",
            "grainRoughness": "Weak",
            "grainSize": "Small",
            "colorChromeEffect": "Strong",
            "colorChromeFXBlue": "Off",
            "whiteBalance": "Color Temperature",
            "whiteBalanceKelvin": 5000,
            "wbShiftR": 0,
            "wbShiftB": -2,
            "highlight": -1.0,
            "shadow": -0.5,
            "color": 2,
            "sharpness": -1,
            "highISONR": -4,
            "clarity": -2,
        },
        id="xt5-modern",
    ),
    pytest.param(
        "fujixweekly_xt1_kodachrome64.html.gz",
        "https://fujixweekly.com/2020/02/03/my-fujifilm-x-t1-x-trans-ii-kodachrome-64-film-simulation-recipe/",
        "xt1",
        "Classic Chrome",
        {
            "dynamicRange": "DR400",
            "highlight": 2.0,
            "shadow": 1.0,
            "color": 0,
            "sharpness": 0,
            "highISONR": -2,
            "wbShiftR": 0,
            "wbShiftB": -3,
            "whiteBalance": "Daylight",
        },
        id="xt1-legacy-parentheticals",
    ),
    pytest.param(
        "fujixweekly_xt6_fortia_chrome.html.gz",
        "https://fujixweekly.com/2026/12/02/fortia-chrome-a-fujifilm-x-t6-film-simulation-recipe/",
        "xt6",
        "PROVIA / Standard",
        {
            "grainRoughness": "Weak",
            "grainSize": "Small",
            "colorChromeEffect": "Strong",
            "colorChromeFXBlue": "Off",
            "whiteBalance": "Auto Ambiance Priority",
            "wbShiftR": -2,
            "wbShiftB": 2,
            "dynamicRange": "DR400",
            "areaOptimalDRange": "Off",
            "highlight": -1.0,
            "shadow": -1.0,
            "color": 2,
            "sharpness": 1,
            "highISONR": -4,
            "clarity": 2,
        },
        id="xt6-unsupported-fortia",
    ),
    pytest.param(
        "fujixweekly_xtrans_iv_two_recipes.html.gz",
        "https://fujixweekly.com/2021/04/05/two-fujifilm-x-trans-iv-film-simulation-recipes-kodachrome-ii/",
        "x100v",
        "Classic Chrome",
        {
            "dynamicRange": "DR200",
            "highlight": 1.0,
            "shadow": 2.0,
            "color": 1,
            "highISONR": -4,
            "sharpness": 1,
            "clarity": -2,
            "grainRoughness": "Weak",
            "grainSize": "Small",
            "colorChromeEffect": "Strong",
            "colorChromeFXBlue": "Weak",
            "whiteBalance": "Auto",
            "wbShiftR": 3,
            "wbShiftB": -4,
        },
        id="xtrans-iv-multiple-recipes",
    ),
]


@pytest.mark.parametrize("filename, expected_url, camera, film, expected_parameters", CASES)
def test_real_article_parses_normalizes_and_exports(
    filename, expected_url, camera, film, expected_parameters
):
    html = _load(filename)
    parsed = parse_recipe(
        html,
        "https://fujixweekly.com/redirected-old-link/",
        response_url="https://fujixweekly.com/redirected-old-link/",
    )
    # The canonical link in the page wins over the requested/redirect URL.
    assert parsed["recipe_url"] == expected_url
    assert parsed["source_url"] == "https://fujixweekly.com/redirected-old-link/"

    normalized = normalize_recipe(parsed)
    assert normalized["recipe_url"] == expected_url
    assert normalized["camera_model"] == camera
    assert normalized["film_simulation"] == film
    assert normalized["parameters"] == expected_parameters

    recipe = build_recipe_json(parsed)
    assert recipe["recipe_url"] == expected_url
    assert recipe["cameraModel"] == camera
    assert recipe["filmSimulation"] == film
    assert recipe["parameters"] == expected_parameters


def test_real_xt6_article_preserves_unsupported_film_simulation_as_warning():
    parsed = parse_recipe(_load("fujixweekly_xt6_fortia_chrome.html.gz"), "https://fujixweekly.com/x/")
    normalized = normalize_recipe(parsed)
    assert normalized["source_film_simulation"] == "Forte Chrome"
    warning = next(w for w in normalized["warnings"] if w["code"] == "unsupported_film_simulation")
    assert warning["value"] == "Forte Chrome"
    labels = {item["label"] for item in normalized["unmapped_settings"]}
    assert "Area Optimal Dynamic Range (Night)" in labels
    assert "ISO" not in labels and "Exposure Compensation" not in labels


def test_real_article_with_two_blocks_warns_without_losing_first_block():
    parsed = parse_recipe(_load("fujixweekly_xtrans_iv_two_recipes.html.gz"), "https://fujixweekly.com/x/")
    assert parsed["extraction"]["recipe_blocks_found"] == 2
    normalized = normalize_recipe(parsed)
    assert any(w["code"] == "multiple_recipes_detected" for w in normalized["warnings"])
    assert normalized["parameters"]["dynamicRange"] == "DR200"
