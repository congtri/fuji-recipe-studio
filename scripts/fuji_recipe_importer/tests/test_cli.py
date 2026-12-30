from __future__ import annotations

import gzip
import io
import json
import logging
import sys
import zipfile
from pathlib import Path
from types import SimpleNamespace

import pytest
from PIL import Image

import fuji_recipe_importer.cli as cli
from fuji_recipe_importer.errors import ValidationError

REAL_FIXTURES = Path(__file__).parent / "fixtures" / "real_world"
GOOD_URL = "https://fujixweekly.com/requested-old-link/"
GOOD_CANONICAL = (
    "https://fujixweekly.com/2024/10/31/"
    "fujifilm-negative-fujifilm-x-t5-x-trans-v-film-simulation-recipe/"
)


def _real_html(name: str) -> str:
    with gzip.open(REAL_FIXTURES / name, "rt", encoding="utf-8") as handle:
        return handle.read()


def _jpeg_bytes() -> bytes:
    buffer = io.BytesIO()
    Image.new("RGB", (320, 240), "white").save(buffer, format="JPEG")
    return buffer.getvalue()


class FakeResponse:
    def __init__(self, text: str = "", *, url: str, content: bytes = b"", headers: dict | None = None):
        self.text = text
        self.url = url
        self.content = content
        self.headers = headers or {}


class FakeClient:
    def __init__(self, pages: dict[str, object], image_bytes: bytes | None = None):
        self.pages = pages
        self.image_bytes = image_bytes
        self.requests: list[str] = []

    def get(self, url: str):
        self.requests.append(url)
        value = self.pages.get(url)
        if isinstance(value, Exception):
            raise value
        if value is None:
            if self.image_bytes is not None:
                return FakeResponse(url=url, content=self.image_bytes, headers={"content-type": "image/jpeg"})
            raise RuntimeError(f"unexpected URL {url}")
        return value


def _simple_page(name: str, settings: str, *, canonical: str | None = None) -> str:
    meta = f'<link rel="canonical" href="{canonical}">' if canonical else ""
    return f"""<html><head>{meta}</head><body><article>
      <h1 class="entry-title">{name}</h1>
      <p>{settings}</p>
    </article></body></html>"""


def test_import_recipes_end_to_end_downloads_normalizes_and_exports(tmp_path):
    html = _real_html("fujixweekly_xt5_fujifilm_negative.html.gz")
    page = FakeResponse(
        html,
        url="https://fujixweekly.com/redirected/",
    )
    client = FakeClient({GOOD_URL: page}, image_bytes=_jpeg_bytes())
    output = tmp_path / "output" / "recipes"

    imported, failed = cli.import_recipes(client, [GOOD_URL], output, download_images=True, max_photos=1)

    assert failed == []
    assert len(imported) == 1
    item = imported[0]
    assert item["name"] == "Fujifilm Negative"
    assert item["recipe_url"] == GOOD_CANONICAL
    assert item["source_url"] == GOOD_URL
    assert item["final_url"] == "https://fujixweekly.com/redirected/"
    assert item["camera_model"] == "xt5"
    assert item["film_simulation"] == "REALA ACE"
    assert item["parameter_count"] == 15
    assert item["photo_count"] == 1
    assert item["warning_count"] == 0
    assert item["shooting_settings"] == {
        "isoSetting": "Auto, up to ISO 6400",
        "exposureCompensation": "+1/3 to +1 (typically)",
    }
    assert item["unmapped_settings"] == []

    package = Path(item["package"])
    assert package.exists()
    with zipfile.ZipFile(package) as archive:
        names = set(archive.namelist())
        recipe = json.loads(archive.read("recipe.json"))
        manifest = json.loads(archive.read("manifest.json"))
    assert names == {"manifest.json", "recipe.json", "photos/sample_01.jpg", "thumbnail.jpg"}
    assert recipe["recipe_url"] == GOOD_CANONICAL
    assert recipe["cover_photo_id"] == "sample_01"
    assert recipe["additionalSetting"] == {
        "isoSetting": "Auto, up to ISO 6400",
        "exposureCompensation": "+1/3 to +1 (typically)",
    }
    assert recipe["parameters"]["whiteBalanceKelvin"] == 5000
    assert manifest["recipe_id"] == recipe["id"]
    assert manifest["photos"][0]["id"] == "sample_01"


def test_import_recipes_continues_after_categorized_failures(tmp_path, monkeypatch, caplog):
    fetch_url = "https://fujixweekly.com/fetch-fails/"
    parse_url = "https://fujixweekly.com/parse-fails/"
    normalize_url = "https://fujixweekly.com/normalize-fails/"
    validation_url = "https://fujixweekly.com/validation-fails/"
    export_url = "https://fujixweekly.com/export-fails/"
    good_url = "https://fujixweekly.com/good/"

    pages = {
        fetch_url: RuntimeError("network down"),
        parse_url: FakeResponse(
            "<html><body><article><p>No title here</p></article></body></html>", url=parse_url
        ),
        normalize_url: FakeResponse(
            _simple_page("No Settings Recipe", "Just some prose without a recipe."), url=normalize_url
        ),
        validation_url: FakeResponse(
            _simple_page(
                "Validation Recipe",
                "Film Simulation: Classic Chrome<br>Dynamic Range: DR400",
                canonical="https://fujixweekly.com/2024/01/01/validation-recipe/",
            ),
            url=validation_url,
        ),
        export_url: FakeResponse(
            _simple_page(
                "Export Recipe",
                "Film Simulation: Classic Chrome<br>Dynamic Range: DR400",
                canonical="https://fujixweekly.com/2024/01/02/export-recipe/",
            ),
            url=export_url,
        ),
        good_url: FakeResponse(
            _real_html("fujixweekly_xtrans_iv_two_recipes.html.gz"), url=good_url
        ),
    }
    client = FakeClient(pages)

    real_build_recipe = cli.build_recipe_json

    def fake_build_recipe(parsed):
        if parsed.get("name") == "Validation Recipe":
            # Omit name/url here to verify CLI fills them from parse context.
            raise ValidationError("Exported recipe is invalid")
        return real_build_recipe(parsed)

    real_build_frecipe = cli.build_frecipe

    def fake_build_frecipe(recipe, photos, destination):
        if recipe.get("name") == "Export Recipe":
            raise OSError("disk full")
        return real_build_frecipe(recipe, photos, destination)

    monkeypatch.setattr(cli, "build_recipe_json", fake_build_recipe)
    monkeypatch.setattr(cli, "build_frecipe", fake_build_frecipe)

    output = tmp_path / "recipes"
    with caplog.at_level(logging.WARNING, logger="fuji_recipe_importer"):
        imported, failed = cli.import_recipes(
            client,
            [fetch_url, parse_url, normalize_url, validation_url, export_url, good_url],
            output,
        )

    assert len(imported) == 1
    assert imported[0]["recipe_url"] == (
        "https://fujixweekly.com/2021/04/05/"
        "two-fujifilm-x-trans-iv-film-simulation-recipes-kodachrome-ii/"
    )
    assert imported[0]["camera_model"] == "x100v"

    by_url = {entry["url"]: entry for entry in failed}
    assert set(by_url) == {fetch_url, parse_url, normalize_url, validation_url, export_url}
    assert by_url[fetch_url]["category"] == "fetch"
    assert by_url[fetch_url]["recipe_url"] == fetch_url
    assert by_url[parse_url]["category"] == "parse"
    assert by_url[normalize_url]["category"] == "normalization"
    assert by_url[normalize_url]["name"] == "No Settings Recipe"
    assert by_url[normalize_url]["recipe_url"] == normalize_url
    assert by_url[validation_url]["category"] == "validation"
    assert by_url[validation_url]["name"] == "Validation Recipe"
    assert by_url[validation_url]["recipe_url"] == "https://fujixweekly.com/2024/01/01/validation-recipe/"
    assert "invalid" in by_url[validation_url]["error"]
    assert by_url[export_url]["category"] == "export"
    assert by_url[export_url]["name"] == "Export Recipe"
    assert by_url[export_url]["recipe_url"] == "https://fujixweekly.com/2024/01/02/export-recipe/"
    assert "disk full" in by_url[export_url]["error"]

    packages = list(output.glob("*.frecipe"))
    assert len(packages) == 1

    log_text = caplog.text
    for category in ("fetch", "parse", "normalization", "validation", "export"):
        assert f"[{category}]" in log_text
    assert "No Settings Recipe" in log_text
    assert "https://fujixweekly.com/2024/01/02/export-recipe/" in log_text
    # The package is named after the recipe itself, not the whole article title.
    assert "two-fujifilm-x-trans-iv-film-simulation-recipes-kodachrome-ii" in log_text


def test_import_recipes_unique_slugs_for_different_recipes_and_overwrite_same_recipe(tmp_path):
    first_url = "https://fujixweekly.com/first/"
    second_url = "https://fujixweekly.com/second/"
    first = FakeResponse(
        _simple_page(
            "Same Recipe",
            "Film Simulation: Classic Chrome<br>Dynamic Range: DR400",
            canonical=first_url,
        ),
        url=first_url,
    )
    second = FakeResponse(
        _simple_page(
            "Same Recipe",
            "Film Simulation: Classic Chrome<br>Dynamic Range: DR200",
            canonical=second_url,
        ),
        url=second_url,
    )
    client = FakeClient({first_url: first, second_url: second})
    output = tmp_path / "recipes"

    imported, failed = cli.import_recipes(client, [first_url, second_url], output)
    assert failed == []
    assert len(imported) == 2
    paths = {Path(item["package"]).name for item in imported}
    assert len(paths) == 2
    assert "Same-Recipe.frecipe" in paths
    assert len(list(output.glob("*.frecipe"))) == 2

    # Re-importing the same canonical article updates its existing package.
    imported_again, failed_again = cli.import_recipes(client, [first_url], output)
    assert failed_again == []
    assert Path(imported_again[0]["package"]).name == Path(imported[0]["package"]).name
    assert len(list(output.glob("*.frecipe"))) == 2


def test_main_writes_imported_and_failed_manifests(tmp_path, monkeypatch):
    good_url = "https://fujixweekly.com/good-recipe/"
    bad_url = "https://fujixweekly.com/bad-recipe/"
    good = FakeResponse(
        _simple_page(
            "Good Recipe",
            "Film Simulation: Classic Chrome<br>Dynamic Range: DR400",
            canonical=good_url,
        ),
        url=good_url,
    )
    bad = RuntimeError("boom")
    client = FakeClient({good_url: good, bad_url: bad})

    config = tmp_path / "sources.json"
    config.write_text(
        json.dumps(
            {
                "base_url": "https://fujixweekly.com",
                "index_url": "https://fujixweekly.com/",
                "categories": {"x-trans-v": ["https://fujixweekly.com/category/x-trans-v/"]},
                "request": {"timeout_seconds": 1, "delay_seconds": 0, "user_agent": "test"},
            }
        ),
        encoding="utf-8",
    )

    class StubCrawler:
        def __init__(self, *args, **kwargs):
            pass

        def discover(self, selected):
            return {"x-trans-v": [bad_url, good_url]}

    monkeypatch.setattr(cli, "HttpClient", lambda *args, **kwargs: client)
    monkeypatch.setattr(cli, "Crawler", StubCrawler)
    monkeypatch.setattr(
        sys,
        "argv",
        [
            "fuji-recipe-importer",
            "--config",
            str(config),
            "--output",
            str(tmp_path / "out" / "recipes"),
        ],
    )
    cli.main()

    imported = json.loads((tmp_path / "out" / "imported.json").read_text())
    failed = json.loads((tmp_path / "out" / "failed.json").read_text())
    assert imported["count"] == 1
    assert imported["recipes"][0]["recipe_url"] == good_url
    assert [w["code"] for w in imported["recipes"][0]["warning_details"]] == [
        "camera_model_fallback"
    ]
    assert imported["recipes"][0]["warning_details"][0]["message"].startswith(
        "No camera model or sensor generation"
    )
    assert failed["count"] == 1
    assert failed["failed"][0]["url"] == bad_url
    assert failed["failed"][0]["category"] == "fetch"
