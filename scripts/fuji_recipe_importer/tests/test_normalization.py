from pathlib import Path

import pytest

from fuji_recipe_importer.errors import NormalizationError
from fuji_recipe_importer.normalization import normalize_recipe
from fuji_recipe_importer.parser import parse_recipe
from fuji_recipe_importer.schema import CAMERA_MODEL_GENERATIONS, FILM_SIMULATIONS
from fuji_recipe_importer.utils import canonical_url

FIXTURES = Path(__file__).parent / "fixtures"


def _parsed(raw_settings, *, name="Test Recipe", film="", camera_models=None, sensors=None, url="https://fujixweekly.com/test/"):
    return {
        "id": "test-id",
        "name": name,
        "source_url": url,
        "recipe_url": canonical_url(url),
        "camera_models": camera_models or [],
        "camera_model": (camera_models or [None])[0],
        "sensor_generations": sensors or [],
        "film_simulation": film,
        "raw_settings": [{"label": label, "value": value} for label, value in raw_settings],
        "parameters": {},
        "images": [],
        "extraction": {"recipe_blocks_found": 1},
    }


def _codes(normalized):
    return [w["code"] for w in normalized["warnings"]]


def test_normalize_real_world_xt5_article_fixture():
    html = (FIXTURES / "xt5_fujifilm_negative.html").read_text()
    parsed = parse_recipe(html, "https://fujixweekly.com/old-redirect/")
    normalized = normalize_recipe(parsed)

    assert normalized["camera_model"] == "xt5"
    assert normalized["camera_generation"] == 5
    assert normalized["source_camera_models"] == ["X-T5"]
    assert normalized["film_simulation"] == "REALA ACE"
    assert normalized["source_film_simulation"] == "Reala Ace"
    assert normalized["recipe_url"] == (
        "https://fujixweekly.com/2024/10/31/"
        "fujifilm-negative-fujifilm-x-t5-x-trans-v-film-simulation-recipe/"
    )
    assert normalized["parameters"] == {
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
    }
    assert normalized["unmapped_settings"] == []
    assert normalized["shooting_settings"] == {
        "isoSetting": "Auto, up to ISO 6400",
        "exposureCompensation": "+1/3 to +1 (typically)",
    }
    assert "unmapped_setting" not in _codes(normalized)


@pytest.mark.parametrize(
    "display, expected",
    [
        ("X-T1", "xt1"),
        ("X-T2", "xt2"),
        ("X-T3", "xt3"),
        ("X-T30", "xt30"),
        ("X-Pro2", "xpro2"),
        ("X-T4", "xt4"),
        ("X-Pro3", "xpro3"),
        ("X-E4", "xe4"),
        ("X-T30 II", "xt30ii"),
        ("X-S10", "xs10"),
        ("X100V", "x100v"),
        ("X-T5", "xt5"),
        ("X-H2", "xh2"),
        ("X-H2S", "xh2s"),
        ("X-T30 III", "xt30iii"),
        ("X100VI", "x100vi"),
        ("X-T6", "xt6"),
        ("GFX 50S", "gfx50s"),
        ("GFX 50R", "gfx50r"),
        ("GFX 100", "gfx100"),
        ("GFX 100S", "gfx100s"),
        ("GFX 50S II", "gfx50sii"),
        ("X-S20", "xs20"),
        ("GFX 100 II", "gfx100ii"),
        ("GFX 100S II", "gfx100sii"),
        ("X-M5", "xm5"),
        ("GFX 100RF", "gfx100rf"),
        ("GFX ETERNA 55", "gfxEterna55"),
    ],
)
def test_all_supported_camera_models_normalize(display, expected):
    normalized = normalize_recipe(
        _parsed([("Dynamic Range", "DR400")], camera_models=["Fujifilm " + display])
    )
    assert normalized["camera_model"] == expected
    assert normalized["camera_generation"] == CAMERA_MODEL_GENERATIONS[expected]
    assert "camera_model_approximated" not in _codes(normalized)
    assert "camera_model_fallback" not in _codes(normalized)


def test_legacy_camera_model_is_approximated_with_warning():
    normalized = normalize_recipe(
        _parsed([("Dynamic Range", "DR400")], camera_models=["X-Pro1"], sensors=["X-Trans I"])
    )
    assert normalized["camera_model"] == "xt1"
    assert normalized["camera_generation"] == 2
    assert "camera_model_approximated" in _codes(normalized)
    warning = next(w for w in normalized["warnings"] if w["code"] == "camera_model_approximated")
    assert warning["value"] == "X-Pro1"


def test_camera_inferred_from_sensor_and_explicit_fallback_warning():
    inferred = normalize_recipe(
        _parsed([("Dynamic Range", "DR200")], sensors=["X-Trans V"], name="Sensor Only")
    )
    assert inferred["camera_model"] == "xt5"
    assert inferred["camera_generation"] == 5
    assert "camera_model_inferred" in _codes(inferred)

    fallback = normalize_recipe(
        _parsed([("Dynamic Range", "DR200")], name="No Camera Info")
    )
    assert fallback["camera_model"] == "xt4"
    assert "camera_model_fallback" in _codes(fallback)


@pytest.mark.parametrize(
    "raw, expected",
    [
        ("Provia/STD", "PROVIA / Standard"),
        ("Provia", "PROVIA / Standard"),
        ("Classic Negative", "Classic Neg."),
        ("Classic Chrome", "Classic Chrome"),
        ("Velvia", "Velvia / Vivid"),
        ("ASTIA", "ASTIA / Soft"),
        ("PRO Neg. Hi", "PRO Neg. Hi"),
        ("PRO Neg. Std", "PRO Neg. Std"),
        ("Nostalgic Negative", "Nostalgic Neg."),
        ("Reala Ace", "REALA ACE"),
        ("Eterna", "ETERNA / Cinema"),
        ("Eterna Bleach Bypass", "ETERNA Bleach Bypass"),
        ("ACROS", "ACROS"),
        ("MONOCHROME", "MONOCHROME"),
    ],
)
def test_film_simulation_aliases_normalize(raw, expected):
    normalized = normalize_recipe(
        _parsed([("Film Simulation", raw), ("Dynamic Range", "DR200")], camera_models=["X-T5"])
    )
    assert normalized["film_simulation"] == expected
    assert normalized["film_simulation"] in FILM_SIMULATIONS


def test_film_simulation_filter_variant_warns_and_keeps_base():
    normalized = normalize_recipe(
        _parsed([("Film Simulation", "ACROS+Y"), ("Dynamic Range", "DR200")], camera_models=["X-T3"])
    )
    assert normalized["film_simulation"] == "ACROS"
    assert "film_simulation_variant" in _codes(normalized)
    assert normalized["source_film_simulation"] == "ACROS+Y"


def test_unsupported_film_simulation_falls_back_but_is_preserved_in_diagnostics():
    normalized = normalize_recipe(
        _parsed(
            [("Film Simulation", "Forte Chrome"), ("Dynamic Range", "DR400"), ("Highlight", "-1")],
            camera_models=["X-T6"],
            name="Fortia Chrome",
        )
    )
    assert normalized["film_simulation"] == "PROVIA / Standard"
    assert normalized["source_film_simulation"] == "Forte Chrome"
    warning = next(w for w in normalized["warnings"] if w["code"] == "unsupported_film_simulation")
    assert warning["value"] == "Forte Chrome"
    assert normalized["camera_model"] == "xt6"


@pytest.mark.parametrize(
    "raw, expected_wb, kelvin, shift_r, shift_b",
    [
        ("Auto Ambience Priority, -2 Red & +2 Blue", "Auto Ambiance Priority", None, -2, 2),
        ("Auto White Priority, +3 Red & -5 Blue", "Auto White Priority", None, 3, -5),
        ("Daylight, +2 Red & -5 Blue", "Daylight", None, 2, -5),
        ("Daylight, 0 Red & -3 Blue", "Daylight", None, 0, -3),
        ("Auto, -1 Red & -2 Blue", "Auto", None, -1, -2),
        ("3200K, +8 Red & -8 Blue", "Color Temperature", 3200, 8, -8),
        ("5000K, 0 Red & -2 Blue", "Color Temperature", 5000, 0, -2),
        ("5600K, -3 Red (R/CY) & -1 Blue (B/Ye)", "Color Temperature", 5600, -3, -1),
        ("Shade", "Shade", None, None, None),
        ("Auto", "Auto", None, None, None),
    ],
)
def test_white_balance_variants(raw, expected_wb, kelvin, shift_r, shift_b):
    normalized = normalize_recipe(
        _parsed([("White Balance", raw), ("Dynamic Range", "DR400")], camera_models=["X-T5"])
    )
    params = normalized["parameters"]
    assert params["whiteBalance"] == expected_wb
    if kelvin is not None:
        assert params["whiteBalanceKelvin"] == kelvin
    else:
        assert "whiteBalanceKelvin" not in params
    if shift_r is not None:
        assert params["wbShiftR"] == shift_r
    if shift_b is not None:
        assert params["wbShiftB"] == shift_b


def test_dynamic_range_half_steps_parentheticals_grain_toning_and_numeric_formats():
    normalized = normalize_recipe(
        _parsed(
            [
                ("Film Simulation", "Classic Chrome"),
                ("Dynamic Range", "DR-Auto"),
                ("Highlight", "+2 (High)"),
                ("Shadow", "-0.5"),
                ("Color", "0 (Medium)"),
                ("Sharpness", "0 (Medium)"),
                ("Noise Reduction", "-2 (Low)"),
                ("Grain Effect", "Weak, Small"),
                ("Toning", "WC +1, MG 0"),
                ("ISO", "Auto, up to ISO 3200"),
                ("Exposure Compensation", "0 to +2/3 (typically)"),
            ],
            camera_models=["X-T4"],
        )
    )
    params = normalized["parameters"]
    assert params["dynamicRange"] == "Auto"
    assert params["highlight"] == 2.0
    assert params["shadow"] == -0.5
    assert params["color"] == 0
    assert params["sharpness"] == 0
    assert params["highISONR"] == -2
    assert params["grainRoughness"] == "Weak"
    assert params["grainSize"] == "Small"
    assert params["monochromaticWC"] == 1
    assert params["monochromaticMG"] == 0
    assert normalized["unmapped_settings"] == []
    assert normalized["shooting_settings"] == {
        "isoSetting": "Auto, up to ISO 3200",
        "exposureCompensation": "0 to +2/3 (typically)",
    }


def test_grain_off_and_aliases():
    normalized = normalize_recipe(
        _parsed(
            [
                ("Film Simulation", "Classic Chrome"),
                ("Grain Effect", "Off"),
                ("Color Chrome Effect", "Strong"),
                ("Color Chrome Effect Blue", "Weak"),
                ("Sharpening", "+1"),
                ("High ISO NR", "-4"),
            ],
            camera_models=["X-T4"],
        )
    )
    params = normalized["parameters"]
    assert params["grainRoughness"] == "Off"
    assert "grainSize" not in params
    assert params["colorChromeEffect"] == "Strong"
    assert params["colorChromeFXBlue"] == "Weak"
    assert params["sharpness"] == 1
    assert params["highISONR"] == -4


def test_out_of_range_and_invalid_values_warn_and_clamp_or_skip():
    normalized = normalize_recipe(
        _parsed(
            [
                ("Film Simulation", "Classic Chrome"),
                ("Highlight", "+9"),
                ("Color", "+9"),
                ("Sharpness", "not-a-number"),
                ("WB Shift R", "-20"),
                ("WB Shift B", "+12"),
                ("Color Chrome FX Blue", "Extreme"),
            ],
            camera_models=["X-T5"],
        )
    )
    params = normalized["parameters"]
    assert params["highlight"] == 4.0
    assert params["color"] == 4
    assert "sharpness" not in params
    assert params["wbShiftR"] == -9
    assert params["wbShiftB"] == 9
    assert "colorChromeFXBlue" not in params
    codes = _codes(normalized)
    assert codes.count("value_out_of_range") == 4
    assert "invalid_value" in codes
    assert "unmapped_value" in codes


def test_unsupported_generation_settings_are_preserved_with_warnings():
    normalized = normalize_recipe(
        _parsed(
            [
                ("Film Simulation", "Classic Chrome"),
                ("Clarity", "+2"),
                ("Color Chrome FX Blue", "Weak"),
                ("Grain Effect", "Strong, Large"),
                ("Area Optimal Dynamic Range", "On"),
                ("Dynamic Range", "DR400"),
            ],
            camera_models=["X-T1"],
        )
    )
    params = normalized["parameters"]
    assert params["clarity"] == 2
    assert params["colorChromeFXBlue"] == "Weak"
    assert params["grainRoughness"] == "Strong"
    assert params["grainSize"] == "Large"
    assert params["areaOptimalDRange"] == "On"
    unsupported = [w for w in normalized["warnings"] if w["code"] == "setting_unsupported_for_generation"]
    assert {w["field"] for w in unsupported} >= {
        "clarity",
        "colorChromeFXBlue",
        "grainRoughness",
        "grainSize",
        "areaOptimalDRange",
    }


def test_unknown_setting_and_unlabeled_line_are_visible_warnings():
    normalized = normalize_recipe(
        _parsed(
            [
                ("Film Simulation", "Classic Chrome"),
                ("Dynamic Range", "DR400"),
                ("Custom Color Tone", "Warm"),
            ],
            camera_models=["X-T5"],
        )
    )
    assert normalized["unmapped_settings"] == [{"label": "Custom Color Tone", "value": "Warm"}]
    assert "unmapped_setting" in _codes(normalized)
    assert "custom color tone" in normalized["warnings"][0]["message"].lower()

    unlabeled = normalize_recipe(
        {
            **_parsed([("Dynamic Range", "DR400")], camera_models=["X-T5"]),
            "film_simulation": "Classic Chrome",
            "raw_settings": [
                {"label": "", "value": "Classic Chrome"},
                {"label": "", "value": "stray note"},
                {"label": "Dynamic Range", "value": "DR400"},
            ],
        }
    )
    assert "unlabeled_setting" in _codes(unlabeled)


def test_multiple_recipe_blocks_warn_and_first_is_used():
    parsed = _parsed([("Film Simulation", "Classic Chrome"), ("Dynamic Range", "DR200")], camera_models=["X-T5"])
    parsed["extraction"] = {"recipe_blocks_found": 2}
    normalized = normalize_recipe(parsed)
    assert "multiple_recipes_detected" in _codes(normalized)
    assert normalized["parameters"]["dynamicRange"] == "DR200"


def test_missing_film_simulation_warns_and_falls_back():
    parsed = _parsed([("Dynamic Range", "DR200")], camera_models=["X-T5"])
    normalized = normalize_recipe(parsed)
    assert normalized["film_simulation"] == "PROVIA / Standard"
    assert "film_simulation_missing" in _codes(normalized)


def test_no_recipe_settings_raises_categorized_normalization_error():
    parsed = _parsed([], camera_models=["X-T5"], name="Empty")
    with pytest.raises(NormalizationError) as error:
        normalize_recipe(parsed)
    assert error.value.category == "normalization"
    assert error.value.recipe_name == "Empty"
    assert error.value.url == "https://fujixweekly.com/test/"


def test_legacy_parameters_dictionary_is_normalized_and_validated():
    parsed = {
        "name": "Legacy Mapper Input",
        "source_url": "https://fujixweekly.com/legacy/",
        "camera_model": "X-T4",
        "film_simulation": "Classic Chrome",
        "parameters": {"highlight": 1, "shadow": -1.5, "color": 3},
    }
    normalized = normalize_recipe(parsed)
    assert normalized["camera_model"] == "xt4"
    assert normalized["film_simulation"] == "Classic Chrome"
    assert normalized["parameters"] == {"highlight": 1.0, "shadow": -1.5, "color": 3}


def test_label_case_punctuation_whitespace_and_plus_spacing_variants():
    normalized = normalize_recipe(
        _parsed(
            [
                ("  FILM   SIMULATION ", " classic   chrome "),
                ("dynamic-range", "dr400"),
                ("HIGHLIGHT", "+ 1 (High)"),
                ("SHADOW", "- 0.5"),
                ("COLOUR", " +2 "),
                ("sharpening", "+1"),
                ("HIGH ISO NOISE REDUCTION", "-2"),
                ("white balance", "daylight, +1 red & -2 blue"),
                ("Color Chrome Effect Blue", " strong "),
            ],
            camera_models=["Fujifilm X-T5"],
        )
    )
    assert normalized["camera_model"] == "xt5"
    assert normalized["film_simulation"] == "Classic Chrome"
    assert normalized["parameters"] == {
        "dynamicRange": "DR400",
        "highlight": 1.0,
        "shadow": -0.5,
        "color": 2,
        "sharpness": 1,
        "highISONR": -2,
        "wbShiftR": 1,
        "wbShiftB": -2,
        "whiteBalance": "Daylight",
        "colorChromeFXBlue": "Strong",
    }


def test_sparse_recipe_with_only_film_simulation_is_valid():
    normalized = normalize_recipe(
        _parsed([], film="Classic Chrome", camera_models=["X-T5"], name="Sparse Recipe")
    )
    assert normalized["parameters"] == {}
    assert normalized["film_simulation"] == "Classic Chrome"
    assert normalized["warnings"] == []


def test_non_http_recipe_url_warns_and_is_omitted_from_normalized_record():
    normalized = normalize_recipe(
        _parsed(
            [("Dynamic Range", "DR400")],
            camera_models=["X-T5"],
            url="ftp://example.com/recipe/",
        )
    )
    assert normalized["recipe_url"] is None
    assert any(w["code"] == "invalid_recipe_url" for w in normalized["warnings"])
