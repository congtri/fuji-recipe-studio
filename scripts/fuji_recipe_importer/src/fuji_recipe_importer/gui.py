"""Standalone Tkinter desktop UI for the Fuji Recipe Importer.

The GUI is part of the independent ``fuji_recipe_importer`` support tool. It
never imports or modifies the Fuji Recipe Studio app: it only writes normal
``.frecipe`` packages, exactly like the command-line importer.
"""

from __future__ import annotations

import json
import logging
import os
import queue
import re
import subprocess
import sys
import threading
import webbrowser
from dataclasses import dataclass, field
from pathlib import Path
from typing import Any, Callable
from urllib.parse import urlparse

try:
    import tkinter as tk
    from tkinter import filedialog, messagebox, ttk
except Exception as exc:  # pragma: no cover - depends on how Python was built
    tk = None  # type: ignore[assignment]
    filedialog = None  # type: ignore[assignment]
    messagebox = None  # type: ignore[assignment]
    ttk = None  # type: ignore[assignment]
    _TK_IMPORT_ERROR: Exception | None = exc
else:
    _TK_IMPORT_ERROR = None

from .cli import DEFAULT_CONFIG, import_recipes
from .crawler import Crawler
from .http import HttpClient
from .storage import write_json

DEFAULT_OUTPUT = DEFAULT_CONFIG.parents[1] / "output" / "recipes"
LOGGER = logging.getLogger("fuji_recipe_importer")

# One palette for the whole window: every colour the UI uses comes from here.
PAGE_BG = "#F4F5F7"        # window background behind the cards
CARD_BG = "#FFFFFF"        # cards, inputs, tables
SUNKEN_BG = "#FAFAFB"      # log pane, scrollbar trough, table headings
BORDER = "#D5D9E2"         # card outlines, input and button outlines
DIVIDER = "#E8EAF0"        # separators, progress trough
TEXT = "#1D1F24"
MUTED = "#6B7280"
ACCENT = "#0B5CD5"         # primary button, selected state, progress bar
ACCENT_HOVER = "#0A4DB3"
ACCENT_SOFT = "#E9F1FD"    # common buttons, badges
ACCENT_PRESSED = "#D3E4FB"  # common buttons when pressed or hovered
NEUTRAL_BG = "#EEF0F4"     # Cancel, disabled controls
NEUTRAL_PRESSED = "#E1E4EA"
DISABLED_BG = "#EEF0F4"
WARN = "#8A5300"
WARN_BG = "#FFF6E0"
ERROR = "#B3261E"
ERROR_BG = "#FDF0EE"

# Shared geometry so every card, input and button lines up.
LEFT_CARD_WIDTH = 362
CARD_PAD_X = 18
HINT_WRAP = LEFT_CARD_WIDTH - 2 * CARD_PAD_X - 6
SETTING_BOX_WIDTH = 6  # both number boxes in "Download options" share this width

CATEGORY_DISPLAY_NAMES = {
    "x-trans-vi": "X-Trans VI",
    "x-trans-v": "X-Trans V",
    "x-trans-iv": "X-Trans IV",
    "x-trans-iii": "X-Trans III",
    "x-trans-ii": "X-Trans II",
    "x-trans-i": "X-Trans I",
    "exr-cmos": "EXR-CMOS",
    "bayer": "Bayer",
    "gfx": "GFX",
    "full-spectrum-ir": "Full Spectrum IR",
}

CAMERA_DISPLAY_NAMES = {
    "xt1": "X-T1",
    "xt2": "X-T2",
    "xt3": "X-T3",
    "xt30": "X-T30",
    "xt30ii": "X-T30 II",
    "xt30iii": "X-T30 III",
    "xpro2": "X-Pro2",
    "xpro3": "X-Pro3",
    "xt4": "X-T4",
    "xe4": "X-E4",
    "xs10": "X-S10",
    "x100v": "X100V",
    "xt5": "X-T5",
    "xt6": "X-T6",
    "xh2": "X-H2",
    "xh2s": "X-H2S",
    "x100vi": "X100VI",
    "xs20": "X-S20",
    "xm5": "X-M5",
    "gfx50s": "GFX 50S",
    "gfx50r": "GFX 50R",
    "gfx50sii": "GFX 50S II",
    "gfx100": "GFX 100",
    "gfx100s": "GFX 100S",
    "gfx100ii": "GFX 100 II",
    "gfx100sii": "GFX 100S II",
    "gfx100rf": "GFX 100RF",
    "gfxEterna55": "GFX ETERNA 55",
}


class OptionsError(ValueError):
    """A user-correctable problem with the download settings."""


@dataclass(frozen=True)
class ImportOptions:
    categories: tuple[str, ...]
    output: Path
    download_images: bool = True
    max_photos: int = 8
    max_recipes: int | None = None


@dataclass
class JobResult:
    imported: list[dict[str, Any]] = field(default_factory=list)
    failed: list[dict[str, Any]] = field(default_factory=list)
    discovered_count: int = 0
    output: Path | None = None
    cancelled: bool = False


def category_label(key: str) -> str:
    """Return a friendly label for a crawler category key."""

    return CATEGORY_DISPLAY_NAMES.get(key, key.replace("-", " ").replace("_", " ").title())


def camera_label(value: Any) -> str:
    """Return a human-readable camera name while keeping unknown values visible."""

    if not value:
        return "—"
    raw = str(value)
    return CAMERA_DISPLAY_NAMES.get(raw, raw)


def safe_http_url(value: Any) -> str | None:
    """Return ``value`` only when it is an absolute http(s) URL with a host."""

    if not isinstance(value, str):
        return None
    candidate = value.strip()
    if not candidate:
        return None
    parsed = urlparse(candidate)
    if parsed.scheme.lower() not in ("http", "https") or not parsed.netloc:
        return None
    return candidate


def parse_options(
    *,
    selected_categories: list[str] | tuple[str, ...],
    output_text: str | Path,
    download_images: bool = True,
    max_photos_text: str | int = "8",
    max_recipes_text: str | int = "",
) -> ImportOptions:
    """Validate and convert the GUI fields into job options."""

    categories = tuple(dict.fromkeys(str(item) for item in selected_categories if item))
    if not categories:
        raise OptionsError("Select at least one recipe category.")

    raw_output = str(output_text).strip()
    if not raw_output:
        raise OptionsError("Choose an output folder for the .frecipe packages.")
    output = Path(os.path.expandvars(os.path.expanduser(raw_output)))
    if output.exists() and not output.is_dir():
        raise OptionsError("The output path is not a folder. Choose a different folder.")

    photos_text = str(max_photos_text).strip()
    if not photos_text.isdigit():
        raise OptionsError("Max photos per recipe must be a whole number between 1 and 20.")
    max_photos = int(photos_text)
    if not 1 <= max_photos <= 20:
        raise OptionsError("Max photos per recipe must be between 1 and 20.")

    recipes_text = str(max_recipes_text).strip()
    max_recipes: int | None = None
    if recipes_text:
        cleaned = recipes_text.replace(",", "").replace("_", "").strip()
        if not cleaned.isdigit():
            raise OptionsError("Max recipes must be a positive number, or leave it blank for all.")
        max_recipes = int(cleaned)
        if max_recipes < 1:
            raise OptionsError("Max recipes must be a positive number, or leave it blank for all.")

    return ImportOptions(
        categories=categories,
        output=output,
        download_images=bool(download_images),
        max_photos=max_photos,
        max_recipes=max_recipes,
    )


class QueueLogHandler(logging.Handler):
    """Send log records from the worker thread to the Tk event queue."""

    def __init__(self, events: "queue.Queue[tuple[Any, ...]]") -> None:
        super().__init__(level=logging.INFO)
        self._events = events

    def emit(self, record: logging.LogRecord) -> None:
        try:
            self._events.put(("log", record.levelname, record.getMessage()))
        except Exception:
            self.handleError(record)


def _write_manifests(output: Path, imported: list[dict[str, Any]], failed: list[dict[str, Any]]) -> None:
    write_json(output.parent / "imported.json", {"count": len(imported), "recipes": imported})
    write_json(output.parent / "failed.json", {"count": len(failed), "failed": failed})


def run_download_job(
    config: dict[str, Any],
    options: ImportOptions,
    cancel_event: threading.Event,
    emit: Callable[[tuple[Any, ...]], None],
    *,
    client_factory: Callable[..., Any] | None = None,
    crawler_factory: Callable[..., Any] | None = None,
    importer: Callable[..., tuple[list[dict[str, Any]], list[dict[str, Any]]]] | None = None,
) -> JobResult:
    """Discover, import and export in a worker thread.

    ``emit`` receives ``("phase", ...)``, ``("progress", ...)``,
    ``("result", kind, entry)`` events. All filesystem writes live here, never
    on the Tk main thread.
    """

    output = options.output
    output.mkdir(parents=True, exist_ok=True)
    result = JobResult(output=output)

    emit(("phase", "discovering", None))
    LOGGER.info(
        "Discovering recipes in %d categor%s: %s",
        len(options.categories),
        "y" if len(options.categories) == 1 else "ies",
        ", ".join(category_label(category) for category in options.categories),
    )

    request_config = config.get("request") or {}
    make_client = client_factory or HttpClient
    client = make_client(
        request_config.get("timeout_seconds", 25),
        request_config.get("delay_seconds", 1.0),
        request_config.get("user_agent", "FujiRecipeImporter/0.3"),
    )
    make_crawler = crawler_factory or Crawler
    crawler = make_crawler(
        client,
        config["base_url"],
        config["index_url"],
        config["categories"],
        int(config.get("max_pages", 500)),
    )
    discovered = crawler.discover(list(options.categories), should_cancel=cancel_event.is_set)

    urls = sorted({url for values in discovered.values() for url in (values or [])})
    discovered_total = len(urls)
    if options.max_recipes is not None:
        urls = urls[: options.max_recipes]
    result.discovered_count = len(urls)
    write_json(output.parent / "discovered_urls.json", {"categories": discovered, "urls": urls})

    # Early exits leave imported.json / failed.json alone: packages from earlier
    # runs are still on disk, so an empty run must not erase their record.
    if cancel_event.is_set():
        LOGGER.info("Download cancelled during discovery.")
        result.cancelled = True
        return result

    if not urls:
        LOGGER.warning(
            "No recipe URLs were discovered. Check the network connection or choose another category."
        )
        return result

    if discovered_total > len(urls):
        LOGGER.info("Discovered %d recipe URLs; limiting this run to %d.", discovered_total, len(urls))
    else:
        LOGGER.info("Discovered %d recipe URL%s.", discovered_total, "" if discovered_total == 1 else "s")

    emit(("phase", "importing", {"total": len(urls)}))

    def report_progress(index: int, total: int, url: str) -> None:
        emit(("progress", index, total, url))

    def report_result(kind: str, entry: dict[str, Any]) -> None:
        emit(("result", kind, entry))

    run_import = importer or import_recipes
    imported, failed = run_import(
        client,
        urls,
        output,
        download_images=options.download_images,
        max_photos=options.max_photos,
        should_cancel=cancel_event.is_set,
        progress_callback=report_progress,
        result_callback=report_result,
    )
    result.imported = list(imported)
    result.failed = list(failed)
    result.cancelled = cancel_event.is_set() and (len(imported) + len(failed) < len(urls))
    _write_manifests(output, result.imported, result.failed)

    if result.cancelled:
        LOGGER.info(
            "Download cancelled after %d of %d recipe%s.",
            len(imported) + len(failed),
            len(urls),
            "" if len(urls) == 1 else "s",
        )
    else:
        LOGGER.info(
            "Finished: %d package%s, %d failed.",
            len(imported),
            "" if len(imported) == 1 else "s",
            len(failed),
        )
    return result


# ---------------------------------------------------------------------------
# Native file-manager and browser helpers
# ---------------------------------------------------------------------------


def _spawn(args: list[str]) -> None:
    subprocess.Popen(
        args,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        start_new_session=True,
    )


def open_folder(path: Path) -> None:
    """Create (if needed) and reveal a folder in the system file manager."""

    target = Path(path).expanduser()
    target.mkdir(parents=True, exist_ok=True)
    if sys.platform == "darwin":
        _spawn(["open", str(target)])
    elif os.name == "nt":
        starter = getattr(os, "startfile", None)
        if starter is None:  # pragma: no cover - Windows always has startfile
            _spawn(["explorer", str(target)])
        else:
            starter(str(target))
    else:
        _spawn(["xdg-open", str(target)])


def reveal_path(path: Path) -> None:
    """Reveal a package file (or its containing folder) in the file manager."""

    target = Path(path).expanduser()
    if sys.platform == "darwin":
        args = ["open", "-R", str(target)] if target.exists() else ["open", str(target.parent)]
    elif os.name == "nt":
        if target.exists():
            args = ["explorer", f"/select,{target}"]
        else:
            args = ["explorer", str(target.parent)]
    else:
        args = ["xdg-open", str(target if target.is_file() else target.parent)]
    _spawn(args)


def _short_url(url: str, limit: int = 76) -> str:
    compact = re.sub(r"^https?://(www\.)?", "", str(url or "")).rstrip("/")
    if len(compact) > limit:
        return compact[: limit - 1] + "…"
    return compact


# ---------------------------------------------------------------------------
# Tkinter application
# ---------------------------------------------------------------------------


class RecipeImporterApp:
    """Tkinter window around :func:`run_download_job`."""

    POLL_MS = 60

    def __init__(
        self,
        config: dict[str, Any],
        *,
        output: Path | str | None = None,
        root: Any | None = None,
        client_factory: Callable[..., Any] | None = None,
        crawler_factory: Callable[..., Any] | None = None,
        importer: Callable[..., Any] | None = None,
    ) -> None:
        if tk is None:
            raise RuntimeError(
                "Tkinter is not available in this Python installation"
                + (f" ({_TK_IMPORT_ERROR})" if _TK_IMPORT_ERROR else "")
                + ". Use a Tk-enabled Python, such as python.org Python or `brew install python-tk`."
            )
        if not isinstance(config, dict):
            raise ValueError("GUI configuration must be a dictionary.")
        self.config = config
        self._owns_root = root is None
        self.root = root if root is not None else tk.Tk()
        self._client_factory = client_factory
        self._crawler_factory = crawler_factory
        self._importer = importer

        self._events: "queue.Queue[tuple[Any, ...]]" = queue.Queue()
        self._cancel_event = threading.Event()
        self._running = False
        self._cancel_requested = False
        self._alive = True
        self._job_total = 0
        self._job_done = 0
        self._job_failed = 0
        self._entries: dict[str, tuple[str, dict[str, Any]]] = {}
        self._poll_id: str | None = None
        self._log_handler: QueueLogHandler | None = None
        self._saved_log_state: tuple[int, bool] | None = None
        self.category_checkbuttons: list[Any] = []
        self._link_buttons: list[Any] = []

        self._create_variables(output)
        self._setup_window()
        self._setup_style()
        self._build_ui()
        self._install_logging()
        self._append_log(
            "INFO",
            "Ready. Select camera categories and click Download Recipes. "
            "Packages can be opened in Fuji Recipe Studio.",
        )
        self._update_action_states()
        self.root.protocol("WM_DELETE_WINDOW", self._on_close)
        self._poll_id = self.root.after(self.POLL_MS, self._poll_events)
        if self._owns_root:
            self._finalize_window_geometry()

    # -- construction helpers ------------------------------------------------

    def _make_font(self, size: int, weight: str = "normal") -> tuple[str, int, str]:
        return (self._font_family, size, weight)

    def _create_variables(self, output: Path | str | None) -> None:
        self.output_var = tk.StringVar(master=self.root, value=str(output) if output else str(DEFAULT_OUTPUT))
        self.download_images_var = tk.BooleanVar(master=self.root, value=True)
        self.max_photos_var = tk.StringVar(master=self.root, value="8")
        self.max_recipes_var = tk.StringVar(master=self.root, value="10")
        self.progress_var = tk.DoubleVar(master=self.root, value=0.0)
        self.status_title_var = tk.StringVar(master=self.root, value="Ready to download")
        self.status_counts_var = tk.StringVar(master=self.root, value="")
        self.status_detail_var = tk.StringVar(
            master=self.root,
            value="Pick categories for your camera, then click Download Recipes.",
        )
        self.category_vars = {
            key: tk.BooleanVar(master=self.root, value=True)
            for key in self.config.get("categories", {})
        }

    def _setup_window(self) -> None:
        self.root.title("Fuji Recipe Importer")
        self.root.configure(background=PAGE_BG)
        windowing = str(self.root.tk.call("tk", "windowingsystem"))
        self._is_aqua = windowing == "aqua"
        if self._is_aqua:
            self._font_family = ".AppleSystemUIFont"
            self._mono_family = "Menlo"
        else:
            try:
                import tkinter.font as tkfont

                self._font_family = tkfont.nametofont("TkDefaultFont").actual("family")
                self._mono_family = tkfont.nametofont("TkFixedFont").actual("family")
            except Exception:
                self._font_family = "Helvetica"
                self._mono_family = "Courier"
        self.font_body = self._make_font(13)
        self.font_body_bold = self._make_font(13, "bold")
        self.font_small = self._make_font(11)
        self.font_small_bold = self._make_font(11, "bold")
        self.font_section = self._make_font(12, "bold")
        self.font_title = self._make_font(24, "bold")
        self.font_status = self._make_font(15, "bold")
        self.font_badge = self._make_font(10, "bold")
        self.font_log = (self._mono_family, 11)
        self._apply_app_icon()

    def _apply_app_icon(self) -> None:
        """Use the bundled icon for the window (title bar, taskbar and dock where supported)."""

        assets = Path(__file__).resolve().parent / "assets"
        png = assets / "app_icon.png"
        if png.exists():
            try:
                self._icon_image = tk.PhotoImage(master=self.root, file=str(png))
                self.root.iconphoto(True, self._icon_image)
            except tk.TclError:
                pass
        ico = assets / "app_icon.ico"
        if os.name == "nt" and ico.exists():
            try:
                self.root.iconbitmap(default=str(ico))
            except tk.TclError:
                pass

    def _setup_style(self) -> None:
        style = ttk.Style(self.root)
        # "clam" is the only built-in theme that honours these colours on every
        # platform; the native macOS and Windows themes ignore button colours,
        # which made the buttons clash with the rest of the window.
        if "clam" in style.theme_names():
            style.theme_use("clam")

        def outline(name: str, colour: str = BORDER, focus: str = ACCENT) -> None:
            style.configure(
                name,
                bordercolor=colour,
                lightcolor=colour,
                darkcolor=colour,
                focuscolor=focus,
            )
            style.map(
                name,
                bordercolor=[("focus", focus), ("!focus", colour)],
                lightcolor=[("focus", focus), ("!focus", colour)],
                darkcolor=[("focus", focus), ("!focus", colour)],
            )

        # Checkboxes: the indicator uses the accent colour when ticked.
        style.configure(
            "Importer.TCheckbutton",
            font=self.font_body,
            background=CARD_BG,
            foreground=TEXT,
        )
        style.map(
            "Importer.TCheckbutton",
            background=[("active", ACCENT_SOFT), ("!active", CARD_BG)],
            foreground=[("disabled", MUTED), ("!disabled", TEXT)],
            indicatorbackground=[
                ("disabled", DISABLED_BG),
                ("selected", ACCENT),
                ("!selected", CARD_BG),
            ],
            indicatorforeground=[("selected", CARD_BG), ("!selected", CARD_BG)],
        )

        # Buttons have no outline (the border is painted in the fill colour, so
        # only the keyboard focus ring shows). Each job has its own colour set:
        #   ImporterPrimary  solid blue       the one main action (Download)
        #   ImporterSmall    light blue       common actions (Choose, Open, Show)
        #   Importer         light grey       Cancel
        #   ImporterLink     text only        All, None, Clear
        def borderless(name, background, foreground, pressed, font, padding, disabled_bg=DISABLED_BG):
            style.configure(
                name,
                font=font,
                padding=padding,
                background=background,
                foreground=foreground,
                anchor="center",
                borderwidth=1,
                relief="flat",
                bordercolor=background,
                lightcolor=background,
                darkcolor=background,
                focuscolor=ACCENT,
            )
            style.map(
                name,
                background=[("disabled", disabled_bg), ("pressed", pressed), ("active", pressed)],
                foreground=[("disabled", MUTED), ("!disabled", foreground)],
                bordercolor=[("disabled", disabled_bg), ("focus", ACCENT), ("!focus", background)],
                lightcolor=[("disabled", disabled_bg), ("focus", ACCENT), ("!focus", background)],
                darkcolor=[("disabled", disabled_bg), ("focus", ACCENT), ("!focus", background)],
            )

        button_padding = (14, 7)
        borderless("Importer.TButton", NEUTRAL_BG, TEXT, NEUTRAL_PRESSED, self.font_body, button_padding)
        borderless(
            "ImporterPrimary.TButton", ACCENT, CARD_BG, ACCENT_HOVER, self.font_body_bold, button_padding
        )
        borderless("ImporterSmall.TButton", ACCENT_SOFT, ACCENT, ACCENT_PRESSED, self.font_body, button_padding)
        borderless(
            "ImporterLink.TButton",
            CARD_BG,
            ACCENT,
            ACCENT_SOFT,
            self.font_small_bold,
            (6, 2),
            disabled_bg=CARD_BG,
        )

        # Text inputs share one font, border and focus ring.
        style.configure(
            "Importer.TEntry",
            font=self.font_body,
            fieldbackground=CARD_BG,
            foreground=TEXT,
            padding=(6, 4),
            borderwidth=1,
            relief="flat",
        )
        style.map(
            "Importer.TEntry",
            fieldbackground=[("disabled", PAGE_BG)],
            foreground=[("disabled", MUTED)],
        )
        outline("Importer.TEntry")
        style.configure(
            "Importer.TSpinbox",
            font=self.font_body,
            fieldbackground=CARD_BG,
            background=CARD_BG,
            foreground=TEXT,
            arrowcolor=MUTED,
            padding=(4, 3),
            borderwidth=1,
            relief="flat",
        )
        style.map(
            "Importer.TSpinbox",
            fieldbackground=[("disabled", PAGE_BG)],
            foreground=[("disabled", MUTED)],
        )
        outline("Importer.TSpinbox")

        style.configure(
            "Importer.TNotebook",
            background=CARD_BG,
            borderwidth=1,
            relief="flat",
            bordercolor=BORDER,
            lightcolor=BORDER,
            darkcolor=BORDER,
        )
        # Tabs keep the same height in both states: the theme's "selected" tab
        # growth is switched off, and only weight and colour change.
        style.configure(
            "Importer.TNotebook.Tab",
            font=self.font_small,
            padding=(14, 6),
            background=PAGE_BG,
            foreground=MUTED,
        )
        style.map(
            "Importer.TNotebook.Tab",
            background=[("selected", CARD_BG), ("active", DIVIDER)],
            foreground=[("selected", TEXT), ("!selected", MUTED)],
            font=[("selected", self.font_small_bold)],
            expand=[("selected", (0, 0, 0, 0)), ("!selected", (0, 0, 0, 0))],
            padding=[("selected", (14, 6)), ("!selected", (14, 6))],
        )
        # Same tab layout as the theme, without its extra growth for the selected tab.
        style.layout(
            "Importer.TNotebook.Tab",
            [
                (
                    "Notebook.tab",
                    {
                        "sticky": "nswe",
                        "children": [
                            (
                                "Notebook.padding",
                                {
                                    "side": "top",
                                    "sticky": "nswe",
                                    "children": [
                                        (
                                            "Notebook.focus",
                                            {
                                                "side": "top",
                                                "sticky": "nswe",
                                                "children": [
                                                    ("Notebook.label", {"side": "top", "sticky": ""})
                                                ],
                                            },
                                        )
                                    ],
                                },
                            )
                        ],
                    },
                )
            ],
        )
        style.configure(
            "Importer.Treeview",
            font=self.font_body,
            rowheight=30,
            background=CARD_BG,
            fieldbackground=CARD_BG,
            foreground=TEXT,
            bordercolor=CARD_BG,
            lightcolor=CARD_BG,
            darkcolor=CARD_BG,
        )
        style.map(
            "Importer.Treeview",
            background=[("selected", ACCENT)],
            foreground=[("selected", CARD_BG)],
        )
        style.configure(
            "Importer.Treeview.Heading",
            font=self.font_small_bold,
            background=SUNKEN_BG,
            foreground=MUTED,
            bordercolor=BORDER,
            lightcolor=BORDER,
            darkcolor=BORDER,
            relief="flat",
            padding=(8, 6),
        )
        style.map("Importer.Treeview.Heading", background=[("active", DIVIDER)])
        style.configure(
            "Importer.Horizontal.TProgressbar",
            background=ACCENT,
            troughcolor=DIVIDER,
            bordercolor=DIVIDER,
            lightcolor=ACCENT,
            darkcolor=ACCENT,
            thickness=8,
        )
        style.configure(
            "Importer.Vertical.TScrollbar",
            background=DIVIDER,
            troughcolor=SUNKEN_BG,
            bordercolor=SUNKEN_BG,
            arrowcolor=MUTED,
            relief="flat",
        )
        style.map("Importer.Vertical.TScrollbar", background=[("active", MUTED)])

    def _card(self, parent: Any) -> Any:
        return tk.Frame(parent, bg=CARD_BG, highlightbackground=BORDER, highlightthickness=1)

    def _link_button(self, parent: Any, text: str, command: Callable[[], None]) -> Any:
        button = ttk.Button(
            parent,
            text=text,
            command=command,
            style="ImporterLink.TButton",
            takefocus=True,
        )
        self._link_buttons.append(button)
        return button

    def _separator(self, parent: Any) -> None:
        tk.Frame(parent, bg=BORDER, height=1).pack(fill="x", pady=12)

    def _build_ui(self) -> None:
        self._shell = tk.Frame(self.root, bg=PAGE_BG)
        self._shell.pack(fill="both", expand=True, padx=22, pady=(16, 18))
        self._shell.grid_rowconfigure(1, weight=1)
        self._shell.grid_columnconfigure(0, weight=0)
        self._shell.grid_columnconfigure(1, weight=1)

        self._build_header()
        self._build_options_card()
        self._build_right_panel()

    def _build_header(self) -> None:
        header = tk.Frame(self._shell, bg=PAGE_BG)
        header.grid(row=0, column=0, columnspan=2, sticky="ew")
        top = tk.Frame(header, bg=PAGE_BG)
        top.pack(fill="x")

        tk.Label(
            top,
            text="Fuji Recipe Importer",
            font=self.font_title,
            fg=TEXT,
            bg=PAGE_BG,
        ).pack(side="left", anchor="w")
        badge = tk.Label(
            top,
            text="FUJI X WEEKLY  →  .frecipe",
            font=self.font_badge,
            fg=ACCENT,
            bg=ACCENT_SOFT,
            padx=10,
            pady=5,
        )
        badge.pack(side="right", anchor="center")

        tk.Label(
            header,
            text="Download FUJI X WEEKLY recipes as ready-to-import Fuji Recipe Studio packages.",
            font=self.font_body,
            fg=MUTED,
            bg=PAGE_BG,
        ).pack(anchor="w", pady=(2, 0))

    def _build_options_card(self) -> None:
        card = self._card(self._shell)
        card.configure(width=LEFT_CARD_WIDTH)
        card.pack_propagate(False)
        card.grid(row=1, column=0, sticky="nsew", padx=(0, 14), pady=(10, 0))
        inner = tk.Frame(card, bg=CARD_BG)
        inner.pack(fill="both", expand=True, padx=CARD_PAD_X, pady=16)

        # Actions are packed first so they stay pinned to the bottom while the
        # settings sections above can grow naturally.
        actions = tk.Frame(inner, bg=CARD_BG)
        actions.pack(side="bottom", fill="x", pady=(12, 0))
        self.download_button = ttk.Button(
            actions,
            text="Download Recipes",
            command=self._start_download,
            style="ImporterPrimary.TButton",
        )
        self.download_button.pack(fill="x")
        self.cancel_button = ttk.Button(
            actions,
            text="Cancel",
            command=self._cancel_download,
            style="Importer.TButton",
            state="disabled",
        )
        self.cancel_button.pack(fill="x", pady=(7, 0))

        self._build_categories(inner)
        self._separator(inner)
        self._build_package_options(inner)
        self._separator(inner)
        self._build_output_options(inner)

    def _build_categories(self, parent: Any) -> None:
        heading = tk.Frame(parent, bg=CARD_BG)
        heading.pack(fill="x")
        tk.Label(
            heading, text="Recipe categories", font=self.font_section, fg=TEXT, bg=CARD_BG
        ).pack(side="left")
        for text, command in (("None", self._select_none), ("All", self._select_all)):
            self._link_button(heading, text, command).pack(side="right", padx=(7, 0))

        grid = tk.Frame(parent, bg=CARD_BG)
        grid.pack(fill="x", pady=(8, 0))
        grid.grid_columnconfigure(0, weight=1, uniform="categories")
        grid.grid_columnconfigure(1, weight=1, uniform="categories")
        for index, (key, variable) in enumerate(self.category_vars.items()):
            check = ttk.Checkbutton(
                grid,
                text=category_label(key),
                variable=variable,
                command=self._on_selection_changed,
                style="Importer.TCheckbutton",
            )
            check.grid(row=index // 2, column=index % 2, sticky="w", padx=(0, 4), pady=1)
            self.category_checkbuttons.append(check)
        if not self.category_vars:
            tk.Label(
                parent,
                text="No categories are configured.",
                font=self.font_small,
                fg=MUTED,
                bg=CARD_BG,
            ).pack(anchor="w", pady=(6, 0))

    def _build_package_options(self, parent: Any) -> None:
        tk.Label(
            parent, text="Download options", font=self.font_section, fg=TEXT, bg=CARD_BG
        ).pack(anchor="w")

        self.photos_check = ttk.Checkbutton(
            parent,
            text="Download sample photos",
            variable=self.download_images_var,
            command=self._on_photos_toggle,
            style="Importer.TCheckbutton",
        )
        self.photos_check.pack(anchor="w", pady=(7, 0))
        self._hint(
            parent,
            "Embed preview images and a cover thumbnail in each package.",
            pady=(1, 0),
        )

        row = tk.Frame(parent, bg=CARD_BG)
        row.pack(fill="x", pady=(8, 0))
        tk.Label(
            row, text="Max photos per recipe", font=self.font_body, fg=TEXT, bg=CARD_BG
        ).pack(side="left")
        self.max_photos_spin = ttk.Spinbox(
            row,
            from_=1,
            to=20,
            width=SETTING_BOX_WIDTH,
            textvariable=self.max_photos_var,
            justify="center",
            font=self.font_body,
            style="Importer.TSpinbox",
        )
        self.max_photos_spin.pack(side="right")

        row = tk.Frame(parent, bg=CARD_BG)
        row.pack(fill="x", pady=(8, 0))
        tk.Label(
            row, text="Max recipes this run", font=self.font_body, fg=TEXT, bg=CARD_BG
        ).pack(side="left")
        self.max_recipes_spin = ttk.Spinbox(
            row,
            from_=1,
            to=9999,
            width=SETTING_BOX_WIDTH,
            textvariable=self.max_recipes_var,
            justify="center",
            font=self.font_body,
            style="Importer.TSpinbox",
        )
        self.max_recipes_spin.pack(side="right")
        self._hint(parent, "Leave blank to download every discovered recipe.", pady=(1, 0))

    def _build_output_options(self, parent: Any) -> None:
        tk.Label(
            parent, text="Output folder", font=self.font_section, fg=TEXT, bg=CARD_BG
        ).pack(anchor="w")
        row = tk.Frame(parent, bg=CARD_BG)
        row.pack(fill="x", pady=(7, 0))
        self.output_entry = ttk.Entry(
            row,
            textvariable=self.output_var,
            font=self.font_body,
            style="Importer.TEntry",
        )
        self.output_entry.pack(side="left", fill="x", expand=True)
        self.output_choose_button = ttk.Button(
            row,
            text="Choose…",
            command=self._choose_output,
            style="ImporterSmall.TButton",
        )
        self.output_choose_button.pack(side="left", padx=(6, 0))
        self._hint(
            parent,
            ".frecipe files are saved here. imported.json and failed.json go in the folder above.",
            pady=(5, 0),
        )

    def _hint(self, parent: Any, text: str, *, pady: tuple[int, int] = (0, 0)) -> Any:
        label = tk.Label(
            parent,
            text=text,
            font=self.font_small,
            fg=MUTED,
            bg=CARD_BG,
            justify="left",
            anchor="w",
            wraplength=HINT_WRAP,
        )
        label.pack(fill="x", pady=pady)
        return label

    def _build_right_panel(self) -> None:
        right = tk.Frame(self._shell, bg=PAGE_BG)
        right.grid(row=1, column=1, sticky="nsew", pady=(10, 0))
        right.grid_columnconfigure(0, weight=1)
        right.grid_rowconfigure(1, weight=4, minsize=210)
        right.grid_rowconfigure(2, weight=2, minsize=150)
        self._build_status_card(right)
        self._build_results(right)
        self._build_log(right)

    def _build_status_card(self, parent: Any) -> None:
        card = self._card(parent)
        card.grid(row=0, column=0, sticky="ew", pady=(0, 10))
        inner = tk.Frame(card, bg=CARD_BG)
        inner.pack(fill="x", padx=16, pady=13)
        top = tk.Frame(inner, bg=CARD_BG)
        top.pack(fill="x")
        tk.Label(
            top,
            textvariable=self.status_title_var,
            font=self.font_status,
            fg=TEXT,
            bg=CARD_BG,
            anchor="w",
        ).pack(side="left")
        tk.Label(
            top,
            textvariable=self.status_counts_var,
            font=self.font_small,
            fg=MUTED,
            bg=CARD_BG,
            anchor="e",
        ).pack(side="right")
        self.progress = ttk.Progressbar(
            inner,
            variable=self.progress_var,
            maximum=100.0,
            mode="determinate",
            style="Importer.Horizontal.TProgressbar",
        )
        self.progress.pack(fill="x", pady=(10, 0))
        self.status_detail_label = tk.Label(
            inner,
            textvariable=self.status_detail_var,
            font=self.font_small,
            fg=MUTED,
            bg=CARD_BG,
            justify="left",
            anchor="w",
        )
        self.status_detail_label.pack(fill="x", pady=(8, 0))
        card.bind(
            "<Configure>",
            lambda event: self.status_detail_label.configure(
                wraplength=max(200, int(event.width) - 34)
            ),
        )

    def _make_tree(
        self,
        parent: Any,
        *,
        kind: str,
        columns: list[tuple[str, str, int, int, bool, str]],
        empty_text: str,
    ) -> Any:
        container = tk.Frame(parent, bg=CARD_BG)
        container.pack(fill="both", expand=True)
        container.grid_rowconfigure(0, weight=1)
        container.grid_columnconfigure(0, weight=1)

        tree = ttk.Treeview(
            container,
            columns=[column[0] for column in columns],
            show="headings",
            selectmode="browse",
            style="Importer.Treeview",
        )
        for key, heading, width, minwidth, stretch, anchor in columns:
            tree.heading(key, text=heading, anchor=anchor)
            tree.column(
                key,
                width=width,
                minwidth=minwidth,
                stretch=stretch,
                anchor=anchor,
            )
        scroll = ttk.Scrollbar(
            container,
            orient="vertical",
            command=tree.yview,
            style="Importer.Vertical.TScrollbar",
        )
        tree.configure(yscrollcommand=scroll.set)
        tree.grid(row=0, column=0, sticky="nsew")
        scroll.grid(row=0, column=1, sticky="ns")

        tree.tag_configure("warning", background=WARN_BG)
        tree.tag_configure("failure", background=ERROR_BG)

        empty = tk.Label(
            container,
            text=empty_text,
            font=self.font_body,
            fg=MUTED,
            bg=CARD_BG,
            justify="center",
        )
        empty.place(relx=0.5, rely=0.46, anchor="center")
        self._empty_labels[kind] = empty
        self._trees[kind] = tree

        tree.bind("<<TreeviewSelect>>", lambda _event: self._update_selection_actions())
        tree.bind("<Double-1>", lambda event, widget=tree: self._on_tree_double_click(event, widget))
        return tree

    def _build_results(self, parent: Any) -> None:
        self._empty_labels: dict[str, Any] = {}
        self._trees: dict[str, Any] = {}
        results = tk.Frame(parent, bg=PAGE_BG)
        results.grid(row=1, column=0, sticky="nsew", pady=(0, 10))
        results.grid_rowconfigure(0, weight=1)
        results.grid_columnconfigure(0, weight=1)

        self.notebook = ttk.Notebook(results, style="Importer.TNotebook")
        self.notebook.grid(row=0, column=0, sticky="nsew")

        self.imported_tab = tk.Frame(self.notebook, bg=CARD_BG)
        self.failed_tab = tk.Frame(self.notebook, bg=CARD_BG)
        self.notebook.add(self.imported_tab, text="Downloaded (0)")
        self.notebook.add(self.failed_tab, text="Failed (0)")

        self.imported_tree = self._make_tree(
            self.imported_tab,
            kind="imported",
            columns=[
                ("name", "Recipe", 200, 150, True, "w"),
                ("camera", "Camera", 80, 72, False, "center"),
                ("film", "Film simulation", 140, 118, False, "center"),
                ("photos", "Photos", 72, 66, False, "center"),
                ("warnings", "Warnings", 90, 84, False, "center"),
            ],
            empty_text="No recipes downloaded yet",
        )
        self.failed_tree = self._make_tree(
            self.failed_tab,
            kind="failed",
            columns=[
                ("name", "Recipe", 160, 110, False, "w"),
                ("category", "Stage", 96, 80, False, "center"),
                ("error", "Error", 330, 220, True, "w"),
            ],
            empty_text="No failures — nice!",
        )
        self.notebook.bind("<<NotebookTabChanged>>", self._on_tab_changed)

        footer = tk.Frame(results, bg=PAGE_BG)
        footer.grid(row=1, column=0, sticky="ew", pady=(8, 0))
        # Buttons are packed before the hint so they keep their width when the
        # window is narrow; the hint is packed last and gives up space first.
        hint = tk.Label(
            footer,
            text="Double-click a row to open its article.",
            font=self.font_small,
            fg=MUTED,
            bg=PAGE_BG,
            anchor="w",
        )
        self.open_package_button = ttk.Button(
            footer,
            text="Show Package",
            command=self._reveal_selected_package,
            style="ImporterSmall.TButton",
            state="disabled",
        )
        self.open_package_button.pack(side="right")
        self.open_source_button = ttk.Button(
            footer,
            text="Open Source",
            command=self._open_selected_source,
            style="ImporterSmall.TButton",
            state="disabled",
        )
        self.open_source_button.pack(side="right", padx=(0, 6))
        self.open_output_button = ttk.Button(
            footer,
            text="Output Folder",
            command=self._open_output_folder,
            style="ImporterSmall.TButton",
        )
        self.open_output_button.pack(side="right", padx=(0, 6))
        hint.pack(side="left", fill="x", expand=True)

    def _build_log(self, parent: Any) -> None:
        card = self._card(parent)
        card.grid(row=2, column=0, sticky="nsew")
        card.grid_rowconfigure(1, weight=1)
        card.grid_columnconfigure(0, weight=1)

        header = tk.Frame(card, bg=CARD_BG)
        header.grid(row=0, column=0, columnspan=2, sticky="ew", padx=14, pady=(9, 4))
        tk.Label(
            header, text="Activity", font=self.font_section, fg=TEXT, bg=CARD_BG
        ).pack(side="left")
        self.clear_log_button = self._link_button(header, "Clear", self._clear_log)
        self.clear_log_button.pack(side="right")

        text_frame = tk.Frame(card, bg=CARD_BG)
        text_frame.grid(row=1, column=0, columnspan=2, sticky="nsew", padx=(10, 6), pady=(0, 10))
        text_frame.grid_rowconfigure(0, weight=1)
        text_frame.grid_columnconfigure(0, weight=1)
        self.log_text = tk.Text(
            text_frame,
            height=6,
            wrap="word",
            bg=SUNKEN_BG,
            fg=TEXT,
            relief="flat",
            borderwidth=0,
            highlightthickness=0,
            font=self.font_log,
            padx=8,
            pady=6,
            spacing1=1,
            spacing3=1,
            insertwidth=0,
            state="disabled",
            cursor="arrow",
        )
        log_scroll = ttk.Scrollbar(
            text_frame,
            orient="vertical",
            command=self.log_text.yview,
            style="Importer.Vertical.TScrollbar",
        )
        self.log_text.configure(yscrollcommand=log_scroll.set)
        self.log_text.grid(row=0, column=0, sticky="nsew")
        log_scroll.grid(row=0, column=1, sticky="ns")
        self.log_text.tag_configure("info", foreground=TEXT)
        self.log_text.tag_configure("debug", foreground=MUTED)
        self.log_text.tag_configure("warning", foreground=WARN)
        self.log_text.tag_configure("error", foreground=ERROR)

    def _finalize_window_geometry(self) -> None:
        screen_width = self.root.winfo_screenwidth()
        screen_height = self.root.winfo_screenheight()
        width = min(1120, max(940, screen_width - 80))
        height = min(800, max(640, screen_height - 120))
        self.root.minsize(min(940, width), min(730, height))
        x = max(20, (screen_width - width) // 2)
        y = max(30, (screen_height - height) // 3)
        self.root.geometry(f"{width}x{height}+{x}+{y}")

    # -- logging and event pumping ------------------------------------------

    def _install_logging(self) -> None:
        logger = logging.getLogger("fuji_recipe_importer")
        self._log_handler = QueueLogHandler(self._events)
        self._saved_log_state = (logger.level, logger.propagate)
        logger.addHandler(self._log_handler)
        if logger.level == logging.NOTSET or logger.level > logging.INFO:
            logger.setLevel(logging.INFO)
        logger.propagate = False

    def _remove_logging(self) -> None:
        if self._log_handler is None:
            return
        logger = logging.getLogger("fuji_recipe_importer")
        logger.removeHandler(self._log_handler)
        self._log_handler.close()
        self._log_handler = None
        if self._saved_log_state is not None:
            level, propagate = self._saved_log_state
            logger.setLevel(level)
            logger.propagate = propagate
            self._saved_log_state = None

    def _poll_events(self) -> None:
        if not self._alive:
            return
        try:
            while True:
                event = self._events.get_nowait()
                self._handle_event(event)
        except queue.Empty:
            pass
        if self._alive:
            self._poll_id = self.root.after(self.POLL_MS, self._poll_events)

    def _handle_event(self, event: tuple[Any, ...]) -> None:
        kind = event[0]
        if kind == "log":
            self._append_log(str(event[1]), str(event[2]))
        elif kind == "phase":
            self._handle_phase(str(event[1]), event[2])
        elif kind == "progress":
            self._handle_progress(event[1], event[2], str(event[3] or ""))
        elif kind == "result":
            self._handle_result(str(event[1]), event[2])
        elif kind == "job_done":
            self._handle_job_done(event[1])
        elif kind == "job_error":
            self._handle_job_error(str(event[1]))

    # -- log pane ------------------------------------------------------------

    def _append_log(self, level: str, message: str) -> None:
        normalized = (level or "INFO").upper()
        if normalized == "WARNING":
            tag, prefix = "warning", "WARNING: "
        elif normalized in ("ERROR", "CRITICAL"):
            tag, prefix = "error", "ERROR: "
        elif normalized == "DEBUG":
            tag, prefix = "debug", ""
        else:
            tag, prefix = "info", ""
        text = f"{prefix}{message}\n"
        widget = self.log_text
        widget.configure(state="normal")
        widget.insert("end", text, (tag,))
        line_count = int(widget.index("end-1c").split(".")[0])
        if line_count > 1500:
            widget.delete("1.0", "300.0")
        widget.see("end")
        widget.configure(state="disabled")

    def _clear_log(self) -> None:
        self.log_text.configure(state="normal")
        self.log_text.delete("1.0", "end")
        self.log_text.configure(state="disabled")

    # -- state transitions ---------------------------------------------------

    def _on_photos_toggle(self) -> None:
        if self._running:
            return
        self.max_photos_spin.configure(
            state="normal" if self.download_images_var.get() else "disabled"
        )

    def _select_all(self) -> None:
        if self._running:
            return
        for variable in self.category_vars.values():
            variable.set(True)
        self._on_selection_changed()

    def _select_none(self) -> None:
        if self._running:
            return
        for variable in self.category_vars.values():
            variable.set(False)
        self._on_selection_changed()

    def _on_selection_changed(self) -> None:
        self._update_action_states()

    def _update_action_states(self) -> None:
        if not hasattr(self, "download_button"):
            return
        selected = any(variable.get() for variable in self.category_vars.values())
        self.download_button.configure(
            state="normal" if selected and not self._running else "disabled"
        )
        self.cancel_button.configure(
            state="normal" if self._running and not self._cancel_requested else "disabled"
        )

    def _set_inputs_enabled(self, enabled: bool) -> None:
        state = "normal" if enabled else "disabled"
        for check in self.category_checkbuttons:
            check.configure(state=state)
        for button in self._link_buttons:
            button.configure(state=state)
        self.photos_check.configure(state=state)
        self.max_recipes_spin.configure(state=state)
        self.output_entry.configure(state=state)
        self.output_choose_button.configure(state=state)
        self.max_photos_spin.configure(
            state="normal" if enabled and self.download_images_var.get() else "disabled"
        )
        self._update_action_states()

    def _choose_output(self) -> None:
        if self._running:
            return
        current = Path(os.path.expanduser(self.output_var.get().strip() or str(DEFAULT_OUTPUT)))
        initial = current
        while not initial.exists() and initial != initial.parent:
            initial = initial.parent
        selected = filedialog.askdirectory(
            parent=self.root,
            title="Choose where to save .frecipe packages",
            initialdir=str(initial if initial.exists() else Path.home()),
            mustexist=False,
        )
        if selected:
            self.output_var.set(selected)

    # -- actions -------------------------------------------------------------

    def _start_download(self) -> None:
        if self._running:
            return
        selected = [key for key, variable in self.category_vars.items() if variable.get()]
        try:
            options = parse_options(
                selected_categories=selected,
                output_text=self.output_var.get(),
                download_images=bool(self.download_images_var.get()),
                max_photos_text=self.max_photos_var.get(),
                max_recipes_text=self.max_recipes_var.get(),
            )
        except OptionsError as exc:
            messagebox.showwarning("Check your settings", str(exc), parent=self.root)
            return

        self._clear_results()
        self._clear_log()
        self._cancel_event = threading.Event()
        self._running = True
        self._cancel_requested = False
        self._job_total = 0
        self._job_done = 0
        self._job_failed = 0
        self._set_inputs_enabled(False)

        self._job_options = options
        self._begin_indeterminate("Starting download…", "Preparing category discovery.")
        self._append_log("INFO", "Starting download job…")
        self._update_action_states()
        worker = threading.Thread(
            target=self._worker_main, args=(options,), name="FujiRecipeImportWorker", daemon=True
        )
        self._worker = worker
        worker.start()

    def _begin_indeterminate(self, title: str, detail: str) -> None:
        self.progress.stop()
        self.progress.configure(mode="indeterminate", maximum=100.0)
        self.progress_var.set(0.0)
        self.progress.start(12)
        self.status_title_var.set(title)
        self.status_detail_var.set(detail)
        self.status_counts_var.set("")

    def _worker_main(self, options: ImportOptions) -> None:
        try:
            result = run_download_job(
                self.config,
                options,
                self._cancel_event,
                self._events.put,
                client_factory=self._client_factory,
                crawler_factory=self._crawler_factory,
                importer=self._importer,
            )
        except Exception as exc:  # noqa: BLE001 - report any worker failure to the UI
            LOGGER.error("%s", exc)
            self._events.put(("job_error", str(exc)))
            return
        self._events.put(("job_done", result))

    def _cancel_download(self) -> None:
        if not self._running or self._cancel_requested:
            return
        self._cancel_requested = True
        self._cancel_event.set()
        self.cancel_button.configure(state="disabled")
        self.status_title_var.set("Cancelling…")
        self.status_detail_var.set("Stopping after the current request finishes.")
        self._append_log("INFO", "Cancellation requested; waiting for the current step to finish.")

    def _handle_phase(self, phase: str, payload: Any) -> None:
        if phase == "discovering":
            self._job_total = 0
            self._job_done = 0
            self._job_failed = 0
            self._begin_indeterminate(
                "Discovering recipes…",
                "Scanning the selected FUJI X WEEKLY category pages for recipe links. This can take a moment.",
            )
            self.status_counts_var.set("Discovering…")
        elif phase == "importing":
            total = int((payload or {}).get("total", 0))
            self._job_total = total
            self._job_done = 0
            self._job_failed = 0
            self.progress.stop()
            self.progress.configure(mode="determinate", maximum=100.0)
            self.progress_var.set(0.0)
            self.status_title_var.set("Downloading recipes…")
            self.status_counts_var.set(f"0 of {total} complete")
            self.status_detail_var.set(
                "Fetching articles, normalizing parameters, and building .frecipe packages."
            )

    def _handle_progress(self, index: Any, total: Any, url: str) -> None:
        if self._cancel_requested:
            return
        try:
            index_number = int(index)
            total_number = int(total)
        except (TypeError, ValueError):
            return
        self._job_total = total_number
        self.status_title_var.set("Downloading recipes…")
        self.status_detail_var.set(
            f"Fetching recipe {index_number} of {total_number} — {_short_url(url)}"
        )

    def _handle_result(self, kind: str, entry: dict[str, Any]) -> None:
        if kind == "imported":
            self._insert_imported(entry)
        elif kind == "failed":
            self._job_failed += 1
            self._insert_failed(entry)
        self._job_done += 1
        if self._job_total > 0:
            self.progress_var.set(min(100.0, 100.0 * self._job_done / self._job_total))
            counts = f"{self._job_done} of {self._job_total} complete"
        else:
            counts = f"{self._job_done} complete"
        if self._job_failed:
            counts += f" • {self._job_failed} failed"
        self.status_counts_var.set(counts)

    def _insert_imported(self, entry: dict[str, Any]) -> None:
        iid = f"imported-{len(self._entries)}"
        self._entries[iid] = ("imported", entry)
        warnings = entry.get("warning_count")
        try:
            warnings_number = int(warnings or 0)
        except (TypeError, ValueError):
            warnings_number = 0
        photos = entry.get("photo_count", 0)
        values = (
            entry.get("name") or "Untitled recipe",
            camera_label(entry.get("camera_model")),
            entry.get("film_simulation") or "—",
            photos,
            warnings_number,
        )
        tags = ("warning",) if warnings_number else ()
        self.imported_tree.insert("", "end", iid=iid, values=values, tags=tags)
        self._set_empty_visible("imported", False)
        self._update_tab_titles()

    def _insert_failed(self, entry: dict[str, Any]) -> None:
        iid = f"failed-{len(self._entries)}"
        self._entries[iid] = ("failed", entry)
        category = str(entry.get("category") or "import").replace("_", " ").title()
        values = (
            entry.get("name") or "Unknown recipe",
            category,
            entry.get("error") or "Unknown error",
        )
        self.failed_tree.insert("", "end", iid=iid, values=values, tags=("failure",))
        self._set_empty_visible("failed", False)
        self._update_tab_titles()

    def _set_empty_visible(self, kind: str, visible: bool) -> None:
        label = self._empty_labels.get(kind)
        if label is None:
            return
        if visible:
            label.place(relx=0.5, rely=0.46, anchor="center")
        else:
            label.place_forget()

    def _update_tab_titles(self) -> None:
        if not hasattr(self, "notebook"):
            return
        self.notebook.tab(0, text=f"Downloaded ({len(self._imported_entries())})")
        self.notebook.tab(1, text=f"Failed ({len(self._failed_entries())})")

    def _imported_entries(self) -> list[dict[str, Any]]:
        return [entry for kind, entry in self._entries.values() if kind == "imported"]

    def _failed_entries(self) -> list[dict[str, Any]]:
        return [entry for kind, entry in self._entries.values() if kind == "failed"]

    def _clear_results(self) -> None:
        for kind, tree in self._trees.items():
            children = tree.get_children()
            if children:
                tree.delete(*children)
            self._set_empty_visible(kind, True)
        self._entries.clear()
        self._job_total = 0
        self._job_done = 0
        self._job_failed = 0
        self._update_tab_titles()
        self._update_selection_actions()

    def _finish_job_state(self) -> None:
        self._running = False
        self._cancel_requested = False
        self._set_inputs_enabled(True)

    def _handle_job_done(self, result: JobResult) -> None:
        self.progress.stop()
        self.progress.configure(mode="determinate", maximum=100.0)
        self._finish_job_state()
        imported = len(result.imported)
        failed = len(result.failed)
        output = result.output or Path(self.output_var.get())

        if result.cancelled:
            completed = imported + failed
            if result.discovered_count > 0:
                self.progress_var.set(min(100.0, 100.0 * completed / result.discovered_count))
            else:
                self.progress_var.set(0.0)
            self.status_title_var.set("Download cancelled")
            if result.discovered_count == 0:
                detail = "Cancelled before recipes could be downloaded."
            elif completed == 0:
                detail = f"Cancelled before downloading any of {result.discovered_count} recipe(s)."
            else:
                detail = (
                    f"Stopped after {completed} of {result.discovered_count} recipe(s). "
                    f"{imported} package(s) were saved to {output}."
                )
            self.status_detail_var.set(detail)
            counts = f"{imported} downloaded" + (f" • {failed} failed" if failed else "")
            self.status_counts_var.set(counts)
            return

        if result.discovered_count == 0:
            self.progress_var.set(0.0)
            self.status_title_var.set("No recipes found")
            self.status_detail_var.set(
                "No article links were found in the selected categories. "
                "Check your network connection and try again."
            )
            self.status_counts_var.set("")
            return

        self.progress_var.set(100.0)
        counts = f"{imported} downloaded" + (f" • {failed} failed" if failed else "")
        self.status_counts_var.set(counts)
        if imported == 0 and failed > 0:
            self.status_title_var.set("No packages were created")
            self.status_detail_var.set(
                f"{failed} recipe(s) failed. Open the Failed tab or Activity log for details."
            )
        elif imported == 0:
            self.status_title_var.set("No recipes were processed")
            self.status_detail_var.set(f"Search finished for {output}.")
        else:
            self.status_title_var.set("Download complete")
            if failed:
                detail = (
                    f"{imported} package(s) saved to {output}. "
                    f"{failed} recipe(s) failed — see the Failed tab."
                )
            else:
                detail = f"{imported} package(s) saved to {output}."
            self.status_detail_var.set(detail)

    def _handle_job_error(self, message: str) -> None:
        self.progress.stop()
        self.progress.configure(mode="determinate", maximum=100.0)
        self.progress_var.set(0.0)
        self._finish_job_state()
        self.status_title_var.set("Download failed")
        self.status_detail_var.set(message or "An unexpected error occurred.")
        self.status_counts_var.set("")
        messagebox.showerror("Download failed", message or "An unexpected error occurred.", parent=self.root)

    # -- results navigation --------------------------------------------------

    def _active_kind(self) -> str:
        try:
            return "failed" if self.notebook.index("current") == 1 else "imported"
        except Exception:
            return "imported"

    def _active_tree(self) -> Any:
        return self.failed_tree if self._active_kind() == "failed" else self.imported_tree

    def _selected_entry(self) -> tuple[str, dict[str, Any]] | None:
        tree = self._active_tree()
        selection = tree.selection()
        if not selection:
            return None
        return self._entries.get(selection[0])

    def _on_tab_changed(self, _event: Any = None) -> None:
        if not self._alive:
            return
        kind = self._active_kind()
        other = self.imported_tree if kind == "failed" else self.failed_tree
        other_selection = other.selection()
        if other_selection:
            other.selection_remove(*other_selection)
        self._update_selection_actions()

    def _update_selection_actions(self) -> None:
        if not hasattr(self, "open_source_button"):
            return
        selected = self._selected_entry()
        can_source = False
        can_package = False
        if selected is not None:
            kind, entry = selected
            url = entry.get("recipe_url") or entry.get("source_url") or entry.get("url")
            can_source = safe_http_url(url) is not None
            can_package = kind == "imported" and bool(entry.get("package"))
        self.open_source_button.configure(state="normal" if can_source else "disabled")
        self.open_package_button.configure(state="normal" if can_package else "disabled")

    def _on_tree_double_click(self, event: Any, tree: Any) -> None:
        row = tree.identify_row(event.y)
        if not row:
            return
        tree.selection_set(row)
        self._open_selected_source()

    def _open_selected_source(self) -> None:
        selected = self._selected_entry()
        if selected is None:
            return
        _kind, entry = selected
        url = safe_http_url(
            entry.get("recipe_url") or entry.get("source_url") or entry.get("url")
        )
        if not url:
            messagebox.showwarning(
                "No source article", "This item has no valid web source URL.", parent=self.root
            )
            return
        try:
            webbrowser.open(url, new=2)
        except Exception as exc:  # pragma: no cover - depends on platform browser
            messagebox.showerror("Could not open browser", str(exc), parent=self.root)

    def _reveal_selected_package(self) -> None:
        selected = self._selected_entry()
        if selected is None:
            return
        kind, entry = selected
        if kind != "imported" or not entry.get("package"):
            return
        package = Path(str(entry["package"]))
        if not package.exists():
            messagebox.showwarning(
                "Package not found",
                f"The package file no longer exists:\n{package}",
                parent=self.root,
            )
            return
        try:
            reveal_path(package)
        except Exception as exc:  # pragma: no cover - depends on platform file manager
            messagebox.showerror("Could not show package", str(exc), parent=self.root)

    def _open_output_folder(self) -> None:
        raw = self.output_var.get().strip()
        if not raw:
            messagebox.showwarning(
                "No output folder", "Choose an output folder first.", parent=self.root
            )
            return
        target = Path(os.path.expandvars(os.path.expanduser(raw)))
        try:
            open_folder(target)
        except Exception as exc:
            messagebox.showerror("Could not open output folder", str(exc), parent=self.root)

    # -- shutdown ------------------------------------------------------------

    def _on_close(self) -> None:
        if self._running:
            if not messagebox.askyesno(
                "Download in progress",
                "Cancel the current download and quit?",
                parent=self.root,
            ):
                return
            self._cancel_event.set()
        self.shutdown()

    def shutdown(self) -> None:
        """Stop UI callbacks, restore logging and close the window."""

        if not self._alive:
            return
        self._alive = False
        if self._poll_id is not None:
            try:
                self.root.after_cancel(self._poll_id)
            except Exception:
                pass
            self._poll_id = None
        self._cancel_event.set()
        self._remove_logging()
        try:
            if self._owns_root:
                self.root.destroy()
            else:
                for child in self.root.winfo_children():
                    child.destroy()
        except Exception:
            pass

    def mainloop(self) -> None:
        self.root.mainloop()


def launch(config_path: Path | str | None = None, output: Path | str | None = None) -> None:
    """Open the standalone importer window (blocking until the user closes it)."""

    if tk is None:
        detail = f" ({_TK_IMPORT_ERROR})" if _TK_IMPORT_ERROR else ""
        raise RuntimeError(
            "Tkinter is not available in this Python installation"
            + detail
            + ". Use a Tk-enabled Python (for example python.org Python or `brew install python-tk`) "
            "and run the importer again."
        )
    path = Path(config_path) if config_path else DEFAULT_CONFIG
    try:
        config = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, ValueError) as exc:
        raise RuntimeError(f"Could not load source configuration {path}: {exc}") from exc
    missing = [key for key in ("base_url", "index_url", "categories") if not config.get(key)]
    if missing:
        raise RuntimeError(
            f"Source configuration {path} is missing required key(s): {', '.join(missing)}."
        )
    try:
        app = RecipeImporterApp(config, output=output)
    except tk.TclError as exc:
        raise RuntimeError(f"Could not open a GUI window: {exc}") from exc
    app.mainloop()


def main() -> None:
    """Console-script entry point for ``fuji-recipe-importer-gui``."""

    try:
        launch()
    except RuntimeError as exc:
        raise SystemExit(f"fuji-recipe-importer-gui: {exc}") from exc


if __name__ == "__main__":  # pragma: no cover - manual launch
    main()
