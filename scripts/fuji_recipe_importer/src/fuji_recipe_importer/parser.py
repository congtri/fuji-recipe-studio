"""Parse Fujifilm X Weekly article HTML into raw, source-shaped data.

This module is deliberately limited to website concerns: finding the article
title, metadata, images and the raw recipe label/value lines. Turning those raw
values into Fuji Recipe Studio's schema is handled by :mod:`normalization`.
"""

from __future__ import annotations

import re
from typing import Any, Iterable
from urllib.parse import urljoin, urlparse

from bs4 import BeautifulSoup, NavigableString, Tag

from .errors import ParseError
from .schema import (
    CATEGORY_SENSOR_LABELS,
    alias_key,
    is_known_film_simulation,
    is_known_label,
    label_key,
)
from .utils import canonical_url, clean_text, stable_id

PARSER_VERSION = "0.3.0"

SENSOR_PATTERNS = [
    (r"x[\s-]?trans\s*vi\b", "X-Trans VI"),
    (r"x[\s-]?trans\s*v\b", "X-Trans V"),
    (r"x[\s-]?trans\s*iv\b", "X-Trans IV"),
    (r"x[\s-]?trans\s*iii\b", "X-Trans III"),
    (r"x[\s-]?trans\s*ii\b", "X-Trans II"),
    (r"x[\s-]?trans\s*i\b", "X-Trans I"),
    (r"\bexr[\s-]?cmos\b", "EXR-CMOS"),
    (r"\bfull[\s-]?spectrum\b", "Full Spectrum"),
    (r"\bbayer\b", "Bayer"),
    (r"\bgfx\b", "GFX"),
]

# One expression covering every camera name used by Fuji X Weekly articles,
# including legacy models that the normalizer maps to the closest supported
# generation. Longer model names come before their prefixes.
_CAMERA_MODEL_RE = re.compile(
    r"(?<![A-Za-z0-9])(?:Fujifilm\s+|Fuji\s+)?"
    r"(?P<model>"
    r"GFX[\s-]?(?:50S[\s-]?II|100S[\s-]?II|100[\s-]?II|100RF|50S|50R|100S|100|ETERNA[\s-]?55)"
    r"|X[\s-]?(?:"
    r"T30[\s-]?(?:III|II)|T30|T200|T100|T20|T10|T[1-6]|"
    r"Pro[1-3]|H[12]S?|E[1-4]S?|S(?:10|20|1)|"
    r"100(?:VI|V|F|T|S)?|M5|F10|F[1-9]|Q[12]|A(?:[1357]|10|20)|70|30|20|10"
    r")"
    r")(?![A-Za-z0-9])",
    re.I,
)

_FILM_LABELS = {"film simulation", "film sim", "simulation"}


def clean(value: str | None) -> str:
    return clean_text(value).strip(" :\t\r\n")


def _valid_http_url(value: str | None) -> str | None:
    if not value:
        return None
    parsed = urlparse(value)
    if parsed.scheme not in ("http", "https") or not parsed.netloc:
        return None
    return value


def _extract_recipe_url(soup: BeautifulSoup, source_url: str, response_url: str | None) -> str:
    """Resolve the canonical article URL from metadata, redirects or source."""

    base = response_url or source_url
    candidates: list[str] = []
    for selector, attribute in (
        ("link[rel~=canonical]", "href"),
        ("meta[property='og:url']", "content"),
        ("meta[name='twitter:url']", "content"),
    ):
        node = soup.select_one(selector)
        if not node:
            continue
        value = clean(str(node.get(attribute) or ""))
        if not value:
            continue
        absolute = urljoin(base, value)
        if _valid_http_url(absolute):
            candidates.append(absolute)

    if response_url and _valid_http_url(response_url):
        candidates.append(response_url)
    if source_url and _valid_http_url(source_url):
        candidates.append(source_url)

    for candidate in candidates:
        return canonical_url(candidate)
    return canonical_url(source_url or "")


def _lines_from_node(node: Tag) -> list[str]:
    """Return logical lines, splitting only on <br> and block boundaries."""

    parts: list[str] = []

    def walk(element: Any) -> None:
        if isinstance(element, NavigableString):
            parts.append(str(element))
            return
        if not isinstance(element, Tag):
            return
        name = (element.name or "").lower()
        if name == "br":
            parts.append("\n")
            return
        if element is not node and name in {"p", "div", "li", "tr"}:
            parts.append("\n")
        for child in element.children:
            walk(child)
        if element is not node and name in {"p", "div", "li", "tr"}:
            parts.append("\n")

    walk(node)
    raw_lines = [clean(part) for part in "".join(parts).split("\n")]
    raw_lines = [line for line in raw_lines if line]

    # Re-join values whose parenthetical annotation was split over several
    # lines by the page markup, e.g. "Shadow: -1 (" / "Medium-Soft" / ")".
    lines: list[str] = []
    buffer = ""
    for line in raw_lines:
        buffer = f"{buffer} {line}".strip() if buffer else line
        if buffer.count("(") <= buffer.count(")"):
            lines.append(clean(buffer))
            buffer = ""
    if buffer:
        lines.append(clean(buffer))
    return [line for line in lines if line]


def _entry_from_line(line: str) -> dict[str, str]:
    if ":" in line:
        label, value = line.split(":", 1)
        label, value = clean(label), clean(value)
        # A colon in ordinary prose is not a setting label. Keep short,
        # label-like text; the block scorer decides whether it is a recipe.
        if label and len(label) <= 80 and value:
            return {"label": label, "value": value}
    return {"label": "", "value": line}


def _entries_from_table(table: Tag) -> list[dict[str, str]]:
    entries: list[dict[str, str]] = []
    for row in table.select("tr"):
        cells = [clean(cell.get_text(" ", strip=True)) for cell in row.select("th, td")]
        cells = [cell for cell in cells if cell]
        if len(cells) < 2:
            continue
        entries.append({"label": cells[0], "value": " ".join(cells[1:])})
    return entries


def _entries_from_definition_list(dl: Tag) -> list[dict[str, str]]:
    entries: list[dict[str, str]] = []
    for dt in dl.find_all("dt"):
        dd = dt.find_next_sibling("dd")
        if not dd:
            continue
        label = clean(dt.get_text(" ", strip=True))
        value = " ".join(_lines_from_node(dd)) or clean(dd.get_text(" ", strip=True))
        if label and value:
            entries.append({"label": label, "value": value})
    return entries


def _known_label_count(entries: Iterable[dict[str, str]]) -> int:
    count = 0
    for entry in entries:
        label = entry["label"]
        if label and is_known_label(label):
            count += 1
    return count


def _has_film_simulation(entries: Iterable[dict[str, str]]) -> bool:
    for entry in entries:
        label = entry["label"]
        value = entry["value"]
        if label and label_key(label) in _FILM_LABELS:
            return True
        if not label and is_known_film_simulation(value):
            return True
    return False


def _is_recipe_block(entries: list[dict[str, str]]) -> bool:
    known = _known_label_count(entries)
    if known >= 2:
        return True
    return known >= 1 and _has_film_simulation(entries)


def _detect_film_simulation(entries: list[dict[str, str]]) -> str:
    labeled: str | None = None
    unlabeled: str | None = None
    for index, entry in enumerate(entries):
        label, value = entry["label"], entry["value"]
        if not value:
            continue
        if label and label_key(label) in _FILM_LABELS:
            labeled = value  # The explicit label is authoritative.
        elif not label and unlabeled is None:
            # The first unlabeled line is normally the film simulation. A later
            # line in a recipe block without a label is more likely a note, so
            # only take it when it is before the first labeled setting or when
            # it is a recognized film simulation name.
            if index == 0 or is_known_film_simulation(value):
                unlabeled = value
    return labeled or unlabeled or ""


def _extract_blocks(article: Tag) -> list[list[dict[str, str]]]:
    blocks: list[list[dict[str, str]]] = []
    nodes = article.find_all(["table", "dl", "p", "li"], recursive=True)
    for node in nodes:
        if node.name in ("p", "li") and (
            node.find_parent("table") or node.find_parent("dl") or (node.name == "p" and node.find_parent("li"))
        ):
            continue
        if node.name == "table":
            entries = _entries_from_table(node)
        elif node.name == "dl":
            entries = _entries_from_definition_list(node)
        else:
            entries = [_entry_from_line(line) for line in _lines_from_node(node)]
            # A paragraph/list item with a single setting is normally one line
            # of a multi-paragraph recipe. Let the grouping fallback below
            # collect consecutive settings instead of stopping after the first
            # film-simulation line.
            if len(entries) < 2:
                continue
        if _is_recipe_block(entries):
            blocks.append(entries)

    if blocks:
        return blocks

    # Fallback for pages that put every setting in its own paragraph or list
    # item. Group consecutive recipe-like lines and keep groups that qualify.
    run: list[dict[str, str]] = []
    for node in article.find_all(["p", "li"], recursive=True):
        if node.find_parent("table") or node.find_parent("dl"):
            continue
        lines = _lines_from_node(node)
        if not lines:
            continue
        entries = [_entry_from_line(line) for line in lines]
        recipe_like = all(
            (entry["label"] and is_known_label(entry["label"]))
            or (not entry["label"] and is_known_film_simulation(entry["value"]))
            for entry in entries
        )
        if recipe_like:
            run.extend(entries)
        else:
            if _is_recipe_block(run):
                blocks.append(run)
            run = []
    if _is_recipe_block(run):
        blocks.append(run)
    return blocks


def _unique_models(text: str) -> list[str]:
    found: list[str] = []
    seen: set[str] = set()
    for match in _CAMERA_MODEL_RE.finditer(text or ""):
        raw = clean(match.group("model"))
        # Keep the matched product name, not the "Fujifilm"/"Fuji" prefix.
        key = re.sub(r"[^a-z0-9]+", "", raw.lower())
        if key and key not in seen:
            seen.add(key)
            found.append(raw)
    return found


def _extract_camera_models(title: str, article_text: str) -> list[str]:
    models: list[str] = []
    seen: set[str] = set()
    # Title first: when an article lists several compatible cameras, the one
    # named in the title is the primary model. The opening text then catches
    # models named in the first paragraph, and finally the rest of the page.
    sources = [title, article_text[:1500], article_text]
    for source in sources:
        for model in _unique_models(source):
            key = re.sub(r"[^a-z0-9]+", "", model.lower())
            if key not in seen:
                seen.add(key)
                models.append(model)
    return models


def _extract_sensors(title: str, article_text: str, category_hint: str | None) -> list[str]:
    def find(text: str) -> list[str]:
        return [label for pattern, label in SENSOR_PATTERNS if re.search(pattern, text, re.I)]

    sensors = find(title)
    if not sensors and category_hint:
        sensors = [CATEGORY_SENSOR_LABELS.get(category_hint.lower(), category_hint)]
    if not sensors:
        sensors = find(article_text[:1500])
    if not sensors:
        sensors = find(article_text)
    # Keep the canonical generation order (newest first) and remove duplicates.
    order = {label: index for index, (_, label) in enumerate(SENSOR_PATTERNS)}
    return sorted(set(sensors), key=lambda label: order.get(label, 999))


def parse_recipe(
    html: str,
    url: str,
    category_hint: str | None = None,
    *,
    response_url: str | None = None,
) -> dict[str, Any]:
    """Parse an article page into raw metadata and raw recipe settings.

    ``url`` is the URL that was requested and ``response_url`` is the final URL
    after redirects (when available). The canonical link in the page wins,
    followed by ``og:url``, the final response URL, and finally the requested
    URL. No source URL is ever derived from the recipe name.
    """

    soup = BeautifulSoup(html or "", "html.parser")
    for node in soup.select("script, style, nav, footer, .site-header, #masthead, .comments-area, #comments"):
        node.decompose()

    recipe_url = _extract_recipe_url(soup, url, response_url)
    article = soup.select_one("article") or soup.select_one("main") or soup.body or soup
    title_node = article.select_one("h1.entry-title, h1, .entry-title")
    name = clean(title_node.get_text(" ", strip=True)) if title_node else ""
    if not name:
        raise ParseError("Recipe title not found", url=recipe_url or url)

    article_text = clean(article.get_text(" ", strip=True))
    sensors = _extract_sensors(name, article_text, category_hint)
    camera_models = _extract_camera_models(name, article_text)

    blocks = _extract_blocks(article)
    entries = blocks[0] if blocks else []
    film_simulation = _detect_film_simulation(entries) if entries else ""

    author_node = soup.select_one(".author a, .author-name, .byline a[rel=author], a[rel=author]")
    date_node = soup.select_one("time[datetime]")
    updated_node = soup.select_one("time.updated[datetime], time.modified[datetime]")

    images: list[dict[str, str]] = []
    seen_images: set[str] = set()
    for img in article.select("img"):
        src = img.get("data-src") or img.get("data-lazy-src") or img.get("src")
        if not src:
            continue
        src = urljoin(recipe_url or url, str(src))
        if src not in seen_images and src.startswith(("http://", "https://")):
            seen_images.add(src)
            images.append({"url": src, "alt": clean(img.get("alt"))})

    description = next(
        (
            clean(p.get_text(" ", strip=True))[:700]
            for p in article.select("p")
            if len(clean(p.get_text(" ", strip=True))) > 80
        ),
        None,
    )

    recipe_id = stable_id(recipe_url or url)
    return {
        "id": recipe_id,
        "name": name,
        "source_url": canonical_url(url) if url else recipe_url,
        "recipe_url": recipe_url,
        "final_url": canonical_url(response_url) if response_url else None,
        "author": clean(author_node.get_text(" ", strip=True)) if author_node else None,
        "published_at": date_node.get("datetime") if date_node else None,
        "updated_at": updated_node.get("datetime") if updated_node else None,
        "sensor_generations": sensors,
        "camera_models": camera_models,
        "camera_model": camera_models[0] if camera_models else None,
        "film_simulation": film_simulation,
        "raw_settings": entries,
        "parameters": {},
        "images": images,
        "description": description,
        "warnings": [],
        "extraction": {
            "settings_count": len(entries),
            "recipe_blocks_found": len(blocks),
            "parser_version": PARSER_VERSION,
        },
    }
