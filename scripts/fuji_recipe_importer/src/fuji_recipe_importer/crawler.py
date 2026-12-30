from collections import deque
from urllib.parse import urlparse
from bs4 import BeautifulSoup
from .utils import absolute_url, canonical_url

RECIPE_HINTS = ("recipe", "film-simulation", "fujifilm")
EXCLUDE_HINTS = ("/category/", "/tag/", "/author/", "/page/", "/feed/", "/comments/", "/recipes/")

class Crawler:
    def __init__(self, client, base_url: str, index_url: str, categories: dict[str, list[str]], max_pages: int = 500):
        self.client, self.base_url, self.index_url = client, base_url, index_url
        self.categories, self.max_pages = categories, max_pages

    def discover(self, selected: list[str] | None = None, should_cancel=None) -> dict[str, list[str]]:
        def cancelled() -> bool:
            return bool(should_cancel and should_cancel())

        found: dict[str, set[str]] = {}
        keys = selected or list(self.categories)
        for key in keys:
            if cancelled():
                break
            seeds = self.categories.get(key, [])
            found[key] = set()
            for seed in seeds:
                if cancelled():
                    break
                self._crawl_archive(
                    absolute_url(self.base_url, seed), key, found[key], should_cancel=should_cancel
                )
        # The index page is used to discover category URLs that may have changed.
        if not cancelled():
            try:
                soup = self.client.get_soup(self.index_url)
                for a in soup.select("a[href]"):
                    if cancelled():
                        break
                    href = absolute_url(self.base_url, a.get("href", ""))
                    text = a.get_text(" ", strip=True).lower()
                    for key in keys:
                        token = key.replace("-", " ")
                        if token in text or key in href:
                            self._crawl_archive(
                                href, key, found[key], should_cancel=should_cancel
                            )
            except Exception:
                pass
        return {k: sorted(v) for k, v in found.items()}

    def _crawl_archive(self, start_url: str, category: str, output: set[str], should_cancel=None):
        def cancelled() -> bool:
            return bool(should_cancel and should_cancel())

        queue, visited = deque([start_url]), set()
        pages = 0
        while queue and pages < self.max_pages:
            if cancelled():
                break
            url = queue.popleft()
            if url in visited:
                continue
            visited.add(url)
            try:
                soup = self.client.get_soup(url)
            except Exception:
                continue
            pages += 1
            self._extract_recipe_links(soup, output)
            for a in soup.select("a[href]"):
                href = absolute_url(self.base_url, a.get("href", ""))
                path = urlparse(href).path.lower()
                text = a.get_text(" ", strip=True).lower()
                if "/page/" in path and href not in visited and urlparse(href).netloc.endswith("fujixweekly.com"):
                    queue.append(href)
                elif any(x in text for x in ("older posts", "next page", "next »")) and href not in visited:
                    queue.append(href)

    def _extract_recipe_links(self, soup: BeautifulSoup, output: set[str]):
        # WordPress archive cards and ordinary links are both covered.
        selectors = ["article h2 a[href]", "article h3 a[href]", ".entry-title a[href]", ".post-title a[href]", "main a[href]"]
        links = []
        for selector in selectors:
            links.extend(soup.select(selector))
        for a in links:
            href = absolute_url(self.base_url, a.get("href", ""))
            path = urlparse(href).path.lower()
            if urlparse(href).netloc.endswith("fujixweekly.com") and path not in ("/",) and not any(x in path for x in EXCLUDE_HINTS):
                if len(path.strip("/").split("/")) >= 2 and any(h in path for h in RECIPE_HINTS):
                    output.add(href)
