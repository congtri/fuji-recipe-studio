from pathlib import Path

import pytest

from fuji_recipe_importer.errors import ParseError
from fuji_recipe_importer.parser import parse_recipe

FIXTURES = Path(__file__).parent / "fixtures"


def test_parse_recipe_spanish_basic():
    html = """<html><body><article><h1 class="entry-title">Example Fujifilm X-Trans V Recipe</h1><p>Film Simulation: Classic Chrome</p><p>Dynamic Range: DR400</p><p>Highlight: -1</p><img src="https://example.com/sample.jpg" alt="Sample"></article></body></html>"""
    recipe = parse_recipe(html, "https://fujixweekly.com/example-recipe/")
    assert recipe["name"] == "Example Fujifilm X-Trans V Recipe"
    assert "X-Trans V" in recipe["sensor_generations"]
    assert recipe["film_simulation"] == "Classic Chrome"
    assert recipe["recipe_url"] == "https://fujixweekly.com/example-recipe/"
    entries = {entry["label"]: entry["value"] for entry in recipe["raw_settings"]}
    assert entries["Dynamic Range"] == "DR400"
    assert entries["Highlight"] == "-1"
    assert recipe["images"][0]["url"] == "https://example.com/sample.jpg"


def test_parse_br_separated_real_world_recipe_block_and_canonical_url():
    html = (FIXTURES / "xt5_fujifilm_negative.html").read_text()
    recipe = parse_recipe(
        html,
        "https://fujixweekly.com/redirect-old-slug/",
        response_url="https://fujixweekly.com/2024/10/31/redirected/",
    )
    assert recipe["name"].startswith("Fujifilm Negative")
    assert recipe["recipe_url"] == (
        "https://fujixweekly.com/2024/10/31/"
        "fujifilm-negative-fujifilm-x-t5-x-trans-v-film-simulation-recipe/"
    )
    assert recipe["source_url"] == "https://fujixweekly.com/redirect-old-slug/"
    assert recipe["film_simulation"] == "Reala Ace"
    assert recipe["camera_models"][0] == "X-T5"
    assert recipe["camera_model"] == "X-T5"
    assert "X-Trans V" in recipe["sensor_generations"]
    values = {(e["label"], e["value"]) for e in recipe["raw_settings"]}
    assert ("Dynamic Range", "DR400") in values
    assert ("Grain Effect", "Weak, Small") in values
    assert ("White Balance", "5000K, 0 Red & -2 Blue") in values
    assert ("Shadow", "-0.5") in values
    assert ("Color", "+2") in values
    assert ("Clarity", "-2") in values
    assert recipe["extraction"]["recipe_blocks_found"] == 1
    assert any(image["url"].endswith("/wp-content/uploads/sample-xt5.jpg") for image in recipe["images"])


def test_parse_unlabeled_film_simulation_and_parenthetical_continuations():
    html = """
    <html><body><article>
      <h1 class="entry-title">My Fujifilm X-T1 (X-Trans II) Kodachrome 64 Film Simulation Recipe</h1>
      <div class="entry-content">
        <p>Classic Chrome<br>
        Dynamic Range: DR400<br>
        Highlight: +2 (High)<br>
        Shadow: -1 (<br>Medium-Soft<br>)<br>
        Color: 0 (Medium)<br>
        Sharpness: 0 (Medium)<br>
        Noise Reduction: -2 (Low)<br>
        White Balance: Daylight, 0 Red &amp; -3 Blue<br>
        ISO: Auto, up to ISO 3200</p>
      </div>
    </article></body></html>
    """
    recipe = parse_recipe(html, "https://fujixweekly.com/example/")
    assert recipe["film_simulation"] == "Classic Chrome"
    assert recipe["camera_model"] == "X-T1"
    entries = {entry["label"]: entry["value"] for entry in recipe["raw_settings"]}
    assert entries[""] == "Classic Chrome"
    assert entries["Highlight"] == "+2 (High)"
    assert entries["Shadow"] == "-1 ( Medium-Soft )"
    assert entries["Color"] == "0 (Medium)"
    assert entries["Noise Reduction"] == "-2 (Low)"


def test_parse_table_and_definition_list_settings():
    html = """
    <html><body><article>
      <h1 class="entry-title">Fujifilm X-T5 Recipe</h1>
      <table>
        <tr><th>Film Simulation</th><td>Classic Chrome</td></tr>
        <tr><th>Dynamic Range</th><td>DR200</td></tr>
        <tr><th>Highlight</th><td>-1</td></tr>
      </table>
      <dl>
        <dt>Film Simulation</dt><dd>Classic Neg.</dd>
        <dt>Dynamic Range</dt><dd>DR400</dd>
        <dt>Shadow</dt><dd>+1</dd>
      </dl>
    </article></body></html>
    """
    recipe = parse_recipe(html, "https://fujixweekly.com/table/")
    assert recipe["film_simulation"] == "Classic Chrome"
    assert recipe["extraction"]["recipe_blocks_found"] == 2
    entries = {(e["label"], e["value"]) for e in recipe["raw_settings"]}
    assert ("Dynamic Range", "DR200") in entries
    assert ("Highlight", "-1") in entries


def test_parse_separate_paragraphs_fallback_and_multiple_blocks():
    html = """
    <html><body><article>
      <h1 class="entry-title">Two Fujifilm X-Trans IV Film Simulation Recipes: Kodachrome II</h1>
      <p>Classic Chrome</p><p>Dynamic Range: DR200</p><p>Highlight: +1</p><p>Color: +1</p>
      <p>This paragraph is ordinary prose and breaks the run.</p>
      <p>Classic Chrome</p><p>Dynamic Range: DR400</p><p>Highlight: -1</p>
    </article></body></html>
    """
    recipe = parse_recipe(html, "https://fujixweekly.com/two/")
    assert recipe["extraction"]["recipe_blocks_found"] == 2
    assert recipe["film_simulation"] == "Classic Chrome"
    entries = {e["label"]: e["value"] for e in recipe["raw_settings"]}
    assert entries["Dynamic Range"] == "DR200"
    assert "Highlight" in entries
    assert "X-Trans IV" in recipe["sensor_generations"]


def test_canonical_url_prefers_metadata_then_redirect_then_source():
    html = '<html><head>{extra}</head><body><article><h1 class="entry-title">Recipe</h1></article></body></html>'
    canonical = parse_recipe(
        html.format(extra='<link rel="canonical" href="/canonical-path/">'),
        "https://fujixweekly.com/requested/",
        response_url="https://fujixweekly.com/redirected/",
    )
    assert canonical["recipe_url"] == "https://fujixweekly.com/canonical-path/"

    og = parse_recipe(
        html.format(extra='<meta property="og:url" content="https://fujixweekly.com/og-path/">'),
        "https://fujixweekly.com/requested/",
        response_url="https://fujixweekly.com/redirected/",
    )
    assert og["recipe_url"] == "https://fujixweekly.com/og-path/"

    redirected = parse_recipe(
        html.format(extra=""),
        "https://fujixweekly.com/requested/?utm_source=x",
        response_url="https://fujixweekly.com/final-path/?ref=feed",
    )
    assert redirected["recipe_url"] == "https://fujixweekly.com/final-path/?ref=feed"
    assert redirected["source_url"] == "https://fujixweekly.com/requested/?utm_source=x"

    source_only = parse_recipe(
        html.format(extra=""),
        "https://fujixweekly.com/source-path/",
    )
    assert source_only["recipe_url"] == "https://fujixweekly.com/source-path/"


def test_parse_missing_title_raises_categorized_parse_error():
    with pytest.raises(ParseError) as error:
        parse_recipe("<html><body><article><p>No title here</p></article></body></html>", "https://fujixweekly.com/no-title/")
    assert error.value.category == "parse"
    assert error.value.url == "https://fujixweekly.com/no-title/"


def test_parse_camera_models_title_preferred_and_legacy_models_supported():
    html = """
    <html><body><article>
      <h1 class="entry-title">Fujifilm X-H1 (X-Trans III + X-T3 &amp; X-30) Film Simulation Recipe: Improved Velvia</h1>
      <p>This also works on the X-T4 and X100V.</p>
    </article></body></html>
    """
    recipe = parse_recipe(html, "https://fujixweekly.com/xh1/")
    assert recipe["camera_models"][:3] == ["X-H1", "X-T3", "X-30"]
    assert recipe["camera_model"] == "X-H1"
    assert recipe["sensor_generations"] == ["X-Trans III"]

    gfx = parse_recipe(
        """<html><body><article><h1 class="entry-title">Fujifilm GFX-50S Film Simulation Recipe</h1></article></body></html>""",
        "https://fujixweekly.com/gfx/",
    )
    assert gfx["camera_models"][0] == "GFX-50S"
    assert gfx["sensor_generations"] == ["GFX"]
