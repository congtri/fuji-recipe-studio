import hashlib
import re
import unicodedata
from urllib.parse import urljoin, urlparse, urlunparse


def clean_text(value: str | None) -> str:
    """Collapse whitespace (including NBSP) and trim invisible characters."""

    if not value:
        return ""
    value = str(value).replace("\xa0", " ").replace("\u200b", "")
    return re.sub(r"\s+", " ", value).strip()


def slugify(value: str) -> str:
    value = unicodedata.normalize("NFKD", value).encode("ascii", "ignore").decode()
    value = re.sub(r"[^a-zA-Z0-9]+", "-", value.lower()).strip("-")
    return value or "recipe"


_TITLE_SEPARATOR = re.compile(r"\s*[—–:|]\s*|\s+-\s+")
# Words that mark the camera / film-simulation part of an article title.
_TITLE_CAMERA_MARKER = re.compile(
    r"Film Simulation|X-Trans|\bX-[A-Z0-9]|\bGFX\b|\bRecipes?\b",
    re.IGNORECASE,
)
_TITLE_NOISE = (
    re.compile(r"^(?:My|A|An|The|Two|Three)\s+", re.IGNORECASE),
    re.compile(r"\b(?:Fujifilm|Fuji)\s+(?:GFX\s+|X-)\S*", re.IGNORECASE),
    re.compile(r"\(X-Trans[^)]*\)", re.IGNORECASE),
    re.compile(r"\bX-Trans\s+[IVX]+\b", re.IGNORECASE),
    re.compile(r"\bFilm Simulation Recipes?\b", re.IGNORECASE),
    re.compile(r"\bFujifilm\b", re.IGNORECASE),
)
_FILENAME_UNSAFE = re.compile(r'[\\/:*?"<>|\x00-\x1f]')


def recipe_file_stem(title: str) -> str:
    """Return the recipe's own name for use as a file name (without ``.frecipe``).

    The article title carries the camera and the film simulation wording as well
    as the recipe name, so only the recipe name is kept:

    * ``Fujifilm X-E4 X-Trans IV Film Simulation Recipe – Grizzly Ride`` -> ``Grizzly Ride``
    * ``Fujifilm Negative — Fujifilm X-T5 (X-Trans V) Film Simulation Recipe`` -> ``Fujifilm Negative``
    * ``Two Fujifilm X-Trans IV Film Simulation Recipes: Kodachrome II`` -> ``Kodachrome II``
    * ``My Fujifilm X-T1 (X-Trans II) Kodachrome 64 Film Simulation Recipe`` -> ``Kodachrome 64``

    When nothing usable can be isolated the whole title is used, so a package is
    never left without a name.
    """

    text = clean_text(title)
    if not text:
        return "Recipe"

    # 1. Title pieces separated by a dash or colon: keep the piece that does not
    #    describe the camera or film simulation.
    pieces = [piece for piece in _TITLE_SEPARATOR.split(text) if piece]
    names = [piece for piece in pieces if not _TITLE_CAMERA_MARKER.search(piece)]
    if names:
        text = names[0]
    else:
        # 2. Single piece: strip the camera wording around the recipe name.
        stripped = text
        for pattern in _TITLE_NOISE:
            stripped = pattern.sub(" ", stripped)
        stripped = clean_text(stripped.strip(" -—–:|,"))
        if stripped:
            text = stripped

    cleaned = clean_text(_FILENAME_UNSAFE.sub(" ", text)).strip(" .")
    if not cleaned:
        cleaned = clean_text(_FILENAME_UNSAFE.sub(" ", title)).strip(" .") or "Recipe"
    return cleaned[:120].rstrip(" .")


def stable_id(url: str) -> str:
    path = urlparse(url).path.strip("/")
    slug = slugify(path.split("/")[-1] if path else url)
    digest = hashlib.sha1(url.encode("utf-8")).hexdigest()[:8]
    return f"{slug}-{digest}"


def canonical_url(url: str) -> str:
    """Normalize an article URL's scheme/host/path while keeping its query.

    Fragments are dropped (they never identify a different article). Query
    parameters are preserved because some sites use them to identify a post.
    Trailing slashes are normalized for extension-less paths only, so asset
    URLs such as ``sample.jpg?v=2`` are not altered.
    """

    url = (url or "").strip()
    if not url:
        return ""
    p = urlparse(url)
    scheme = (p.scheme or "https").lower()
    netloc = p.netloc.lower()
    path = p.path or "/"
    if not path.startswith("/"):
        path = "/" + path
    if path != "/" and not re.search(r"\.[A-Za-z0-9]{1,8}$", path):
        path = path.rstrip("/") + "/"
    return urlunparse((scheme, netloc, path, "", p.query, ""))


def absolute_url(base: str, value: str) -> str:
    return canonical_url(urljoin(base, value))
