"""Tests for the Tkinter window and the download job it drives.

The job tests run everywhere. The window test needs a display and is skipped
when Tk cannot open one (run it under ``xvfb-run`` on a headless Linux box).
"""

from __future__ import annotations

import json
import threading
import time
from pathlib import Path

import pytest

from fuji_recipe_importer import gui

FIXTURE = Path(__file__).parent / "fixtures" / "xt5_fujifilm_negative.html"


class _Response:
    def __init__(self, text: str, url: str) -> None:
        self.text = text
        self.url = url
        self.content = b""
        self.headers = {"content-type": "text/html"}


class _Client:
    """Serves the bundled article for every URL; no network access."""

    def __init__(self, *args, **kwargs) -> None:
        self.html = FIXTURE.read_text(encoding="utf-8")

    def get(self, url: str) -> _Response:
        return _Response(self.html, url)


class _Crawler:
    def __init__(self, *args, **kwargs) -> None:
        pass

    def discover(self, selected=None, should_cancel=None):
        return {"x-trans-v": ["https://fujixweekly.com/fake-recipe/"]}


class _EmptyCrawler(_Crawler):
    def discover(self, selected=None, should_cancel=None):
        return {"x-trans-v": []}


def _config() -> dict:
    return json.loads(gui.DEFAULT_CONFIG.read_text(encoding="utf-8"))


def test_empty_discovery_keeps_existing_manifests(tmp_path: Path) -> None:
    output = tmp_path / "out" / "recipes"
    output.mkdir(parents=True)
    manifest = tmp_path / "out" / "imported.json"
    manifest.write_text(json.dumps({"count": 1, "recipes": [{"name": "Kept"}]}), encoding="utf-8")

    options = gui.ImportOptions(categories=("x-trans-v",), output=output, download_images=False)
    result = gui.run_download_job(
        _config(),
        options,
        threading.Event(),
        lambda event: None,
        client_factory=_Client,
        crawler_factory=_EmptyCrawler,
    )

    assert result.discovered_count == 0
    assert json.loads(manifest.read_text(encoding="utf-8"))["count"] == 1


def test_download_job_writes_packages_and_manifests(tmp_path: Path) -> None:
    output = tmp_path / "out" / "recipes"
    options = gui.ImportOptions(categories=("x-trans-v",), output=output, download_images=False)
    result = gui.run_download_job(
        _config(),
        options,
        threading.Event(),
        lambda event: None,
        client_factory=_Client,
        crawler_factory=_Crawler,
    )

    assert len(result.imported) == 1
    assert list(output.glob("*.frecipe"))
    manifest = json.loads((tmp_path / "out" / "imported.json").read_text(encoding="utf-8"))
    assert manifest["count"] == 1


def test_window_runs_a_download_to_completion(tmp_path: Path) -> None:
    tkinter = pytest.importorskip("tkinter")
    try:
        root = tkinter.Tk()
    except tkinter.TclError:
        pytest.skip("no display available for Tk")

    app = None
    try:
        app = gui.RecipeImporterApp(
            _config(),
            output=tmp_path / "recipes",
            root=root,
            client_factory=_Client,
            crawler_factory=_Crawler,
        )
        app.download_images_var.set(False)
        app._start_download()

        deadline = time.monotonic() + 30
        while app._running and time.monotonic() < deadline:
            root.update()
            time.sleep(0.02)
        root.update()

        assert not app._running
        assert app.status_title_var.get() == "Download complete"
        assert list((tmp_path / "recipes").glob("*.frecipe"))
    finally:
        if app is not None:
            app.shutdown()
        root.destroy()
