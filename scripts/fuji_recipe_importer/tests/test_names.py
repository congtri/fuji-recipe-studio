"""Recipe names, raw ISO / exposure text and white balance fallback."""

import pytest

from fuji_recipe_importer.normalization import normalize_recipe
from fuji_recipe_importer.recipe_mapper import build_recipe_json
from fuji_recipe_importer.utils import recipe_file_stem


@pytest.mark.parametrize(
    ("title", "expected"),
    [
        ("Fujifilm X-E4 X-Trans IV Film Simulation Recipe – Grizzly Ride", "Grizzly Ride"),
        ("Fujifilm X-M1 X-Trans I Film Simulation Recipe – Classic Analog", "Classic Analog"),
        ("Fujifilm Negative — Fujifilm X-T5 (X-Trans V) Film Simulation Recipe", "Fujifilm Negative"),
        ("Fortia Chrome — A Fujifilm X-T6 Film Simulation Recipe", "Fortia Chrome"),
        ("Two Fujifilm X-Trans IV Film Simulation Recipes: Kodachrome II", "Kodachrome II"),
        ("My Fujifilm X-T1 (X-Trans II) Kodachrome 64 Film Simulation Recipe", "Kodachrome 64"),
        ("Fujifilm GFX 100S Film Simulation Recipe: Velvia/Vivid?", "Velvia Vivid"),
        ("Same Recipe", "Same Recipe"),
    ],
)
def test_recipe_file_stem_keeps_only_the_recipe_name(title, expected):
    assert recipe_file_stem(title) == expected


def test_recipe_file_stem_never_returns_empty():
    assert recipe_file_stem("   ") == "Recipe"


def _parsed(settings, camera="X-T4"):
    return {
        "id": "t",
        "name": "Fujifilm X-E4 X-Trans IV Film Simulation Recipe – Grizzly Ride",
        "source_url": "https://fujixweekly.com/t/",
        "recipe_url": "https://fujixweekly.com/t/",
        "film_simulation": "Classic Chrome",
        "raw_settings": [{"label": k, "value": v} for k, v in settings],
        "camera_models": [camera],
        "parameters": None,
    }


def test_recipe_json_uses_short_name_and_keeps_raw_iso_and_exposure():
    recipe = build_recipe_json(
        _parsed(
            [
                ("ISO", "Auto, up to ISO 6400"),
                ("Exposure Compensation", "+1/3 to +2/3 (typically)"),
            ]
        )
    )
    assert recipe["name"] == "Grizzly Ride"
    assert recipe["additionalSetting"] == {
        "isoSetting": "Auto, up to ISO 6400",
        "exposureCompensation": "+1/3 to +2/3 (typically)",
    }
    assert "isoSetting" not in recipe
    assert "exposureCompensation" not in recipe


def test_iso_and_exposure_are_not_reported_as_unmapped():
    normalized = normalize_recipe(
        _parsed([("ISO", "ISO 800"), ("Exposure Compensation", "0 to +1")])
    )
    assert normalized["unmapped_settings"] == []
    assert normalized["shooting_settings"] == {"isoSetting": "ISO 800", "exposureCompensation": "0 to +1"}


@pytest.mark.parametrize(
    ("value", "expected"),
    [
        ("Daylight/Auto", "Daylight"),        # xx is supported, so xx wins
        ("Auto Ambiance Priority/Shade", "Shade"),  # xx needs X-T5+, so yy is used
        ("Fancy Light/Shade", "Shade"),       # xx is unknown, so yy is used
        ("Fancy Light/Other Light", "Auto"),  # neither is known, so Auto
    ],
)
def test_white_balance_slash_options_fall_back_in_order(value, expected):
    recipe = build_recipe_json(
        _parsed([("White Balance", f"{value}, 0 Red & -2 Blue")], camera="X-T4")
    )
    assert recipe["parameters"]["whiteBalance"] == expected
    assert recipe["parameters"]["wbShiftR"] == 0
    assert recipe["parameters"]["wbShiftB"] == -2
