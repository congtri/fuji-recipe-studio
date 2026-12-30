from __future__ import annotations

import argparse
import io
import json
import logging
import re
import zipfile
from pathlib import Path
from typing import Any, Callable

from .crawler import Crawler
from .errors import (
    ExportError,
    FetchError,
    NormalizationError,
    ParseError,
    RecipeImportError,
    ValidationError,
)
from .http import HttpClient
from .normalization import format_warning, normalize_recipe
from .package_builder import build_frecipe
from .parser import parse_recipe
from .recipe_mapper import build_recipe_json
from .storage import write_json

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_CONFIG = ROOT / "config" / "sources.json"
LOGGER = logging.getLogger("fuji_recipe_importer")


def _existing_package_recipe_id(path: Path) -> str | None:
    try:
        with zipfile.ZipFile(path) as archive:
            data = json.loads(archive.read("recipe.json"))
            return str(data.get("id")) if data.get("id") else None
    except Exception:
        return None


def _unique_destination(output: Path, slug: str, recipe_id: str) -> Path:
    """Pick a package path without overwriting a different recipe."""

    destination = output / f"{slug}.frecipe"
    if not destination.exists():
        return destination
    if _existing_package_recipe_id(destination) == recipe_id:
        # Re-running the importer for the same recipe updates its package.
        return destination

    suffix = re.sub(r"[^A-Za-z0-9]+", "-", recipe_id).strip("-")[:8] or "recipe"
    candidate = output / f"{slug}-{suffix}.frecipe"
    counter = 2
    while candidate.exists() and _existing_package_recipe_id(candidate) != recipe_id:
        candidate = output / f"{slug}-{suffix}-{counter}.frecipe"
        counter += 1
    return candidate


def _image_paths(
    client: Any,
    parsed: dict[str, Any],
    output: Path,
    max_photos: int,
    warnings: list[dict[str, Any]],
) -> list[Path]:
    from PIL import Image

    image_dir = output.parent / ".image-cache"
    image_dir.mkdir(parents=True, exist_ok=True)
    photo_paths: list[Path] = []
    for image_index, image in enumerate(parsed.get("images", [])[:max_photos], 1):
        try:
            image_response = client.get(image["url"])
            if not image_response.headers.get("content-type", "").startswith("image/"):
                raise ValueError("response is not an image")
            # Validate image before writing it to cache.
            with Image.open(io.BytesIO(image_response.content)) as check:
                check.verify()
            cache_path = image_dir / f"{parsed['id']}-{image_index:02d}.img"
            cache_path.write_bytes(image_response.content)
            photo_paths.append(cache_path)
        except Exception as image_error:
            detail = {
                "code": "image_skipped",
                "message": f"Image {image.get('url')} skipped: {str(image_error)[:200]}",
                "url": image.get("url"),
            }
            warnings.append(detail)
            LOGGER.warning(
                "%s: %s", parsed.get("name") or "Recipe", format_warning(detail)
            )
    return photo_paths


def import_recipes(
    client: Any,
    urls: list[str],
    output: Path,
    *,
    download_images: bool = False,
    max_photos: int = 8,
    should_cancel: Callable[[], bool] | None = None,
    progress_callback: Callable[[int, int, str], None] | None = None,
    result_callback: Callable[[str, dict[str, Any]], None] | None = None,
) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
    """Import a list of article URLs, continuing after per-recipe failures.

    ``should_cancel``, ``progress_callback`` and ``result_callback`` let an
    embedding UI report progress without changing the CLI behaviour. Callback
    failures are ignored so they can never abort an import.
    """

    output.mkdir(parents=True, exist_ok=True)
    imported: list[dict[str, Any]] = []
    failed: list[dict[str, Any]] = []
    total = len(urls)

    for index, url in enumerate(urls, 1):
        if should_cancel and should_cancel():
            LOGGER.info("Import cancelled before item %d of %d", index, total)
            break
        if progress_callback:
            try:
                progress_callback(index, total, url)
            except Exception:
                pass
        context: dict[str, Any] = {"name": None, "recipe_url": None, "parsed": None}
        try:
            try:
                response = client.get(url)
            except Exception as exc:
                raise FetchError(str(exc), url=url) from exc

            final_url = getattr(response, "url", None) or url
            try:
                parsed = parse_recipe(response.text, url, response_url=final_url)
            except RecipeImportError:
                raise
            except Exception as exc:
                raise ParseError(str(exc), url=final_url) from exc
            context["parsed"] = parsed
            context["name"] = parsed.get("name")
            context["recipe_url"] = parsed.get("recipe_url")

            try:
                normalized = normalize_recipe(parsed)
            except RecipeImportError:
                raise
            except Exception as exc:
                raise NormalizationError(
                    str(exc),
                    url=context["recipe_url"] or url,
                    recipe_name=context["name"],
                ) from exc

            try:
                recipe = build_recipe_json(normalized)
            except RecipeImportError:
                raise
            except Exception as exc:
                raise ValidationError(
                    str(exc),
                    url=context["recipe_url"] or url,
                    recipe_name=context["name"],
                ) from exc

            recipe_name = recipe.get("name") or context["name"]
            warnings: list[dict[str, Any]] = list(normalized.get("warnings") or [])
            for item in warnings:
                LOGGER.warning(
                    "[%d/%d] %s (%s): %s",
                    index,
                    total,
                    recipe_name,
                    recipe.get("recipe_url") or url,
                    format_warning(item),
                )

            photo_paths: list[Path] = []
            if download_images:
                photo_paths = _image_paths(
                    client,
                    parsed,
                    output,
                    max_photos,
                    warnings,
                )

            # File names follow the article title; only the recipe name inside the package is shortened.
            slug = re.sub(r"[^A-Za-z0-9]+", "-", parsed.get("name") or recipe_name or parsed["id"]).strip("-") or parsed["id"]
            destination = _unique_destination(output, slug, recipe["id"])
            try:
                build_frecipe(recipe, photo_paths, destination)
            except Exception as exc:
                raise ExportError(
                    str(exc),
                    url=recipe.get("recipe_url") or url,
                    recipe_name=recipe_name,
                ) from exc

            imported.append(
                {
                    "name": recipe_name,
                    "recipe_id": recipe["id"],
                    "recipe_url": recipe.get("recipe_url"),
                    "source_url": url,
                    "final_url": getattr(response, "url", None),
                    "package": str(destination),
                    "photo_count": len(photo_paths),
                    "parameter_count": len(recipe["parameters"]),
                    "camera_model": recipe["cameraModel"],
                    "film_simulation": recipe["filmSimulation"],
                    "source_camera_models": normalized.get("source_camera_models", []),
                    "source_film_simulation": normalized.get("source_film_simulation"),
                    "warnings": [format_warning(item) for item in warnings],
                    "warning_details": warnings,
                    "warning_count": len(warnings),
                    "unmapped_settings": normalized.get("unmapped_settings", []),
                    "shooting_settings": normalized.get("shooting_settings", {}),
                }
            )
            LOGGER.info(
                "[%d/%d] %s -> %s (%d warnings)",
                index,
                total,
                recipe_name,
                destination.name,
                len(warnings),
            )
            if result_callback:
                try:
                    result_callback("imported", imported[-1])
                except Exception:
                    pass
        except Exception as exc:
            if isinstance(exc, RecipeImportError):
                category = exc.category
                error_url = exc.url or context.get("recipe_url") or url
                error_name = exc.recipe_name or context.get("name")
                message = exc.message
            else:
                category = "unexpected"
                error_url = context.get("recipe_url") or url
                error_name = context.get("name")
                message = str(exc)
            failed.append(
                {
                    "url": url,
                    "recipe_url": error_url,
                    "name": error_name,
                    "category": category,
                    "stage": category,
                    "error": message[:500],
                }
            )
            LOGGER.warning(
                "[%d/%d] %s failed [%s] %s%s: %s",
                index,
                total,
                error_name or "Recipe",
                category,
                error_url,
                f" ({url})" if error_url != url else "",
                message[:400],
            )
            if result_callback:
                try:
                    result_callback("failed", failed[-1])
                except Exception:
                    pass

    return imported, failed


def main() -> None:
    p = argparse.ArgumentParser(
        description="Build Fuji Recipe Studio .frecipe packages from public FUJI X WEEKLY recipes."
    )
    p.add_argument("--config", type=Path, default=DEFAULT_CONFIG)
    p.add_argument("--output", type=Path, default=Path("output/recipes"))
    p.add_argument("--categories", nargs="+")
    p.add_argument("--max-pages", type=int, default=500)
    p.add_argument("--max-recipes", type=int)
    p.add_argument("--download-images", action="store_true", help="Download and embed sample images (recommended).")
    p.add_argument("--max-photos", type=int, default=8, help="Maximum photos embedded per recipe.")
    p.add_argument("--dry-run", action="store_true")
    p.add_argument("--verbose", action="store_true")
    p.add_argument("--gui", action="store_true", help="Launch the standalone Tkinter GUI.")
    args = p.parse_args()
    if args.gui:
        from .gui import launch

        try:
            launch(
                config_path=args.config,
                output=args.output if args.output != Path("output/recipes") else None,
            )
        except RuntimeError as exc:
            raise SystemExit(f"fuji-recipe-importer: {exc}") from exc
        return
    logging.basicConfig(
        level=logging.DEBUG if args.verbose else logging.INFO,
        format="%(levelname)s: %(message)s",
    )
    cfg = json.loads(args.config.read_text(encoding="utf-8"))
    req = cfg.get("request", {})
    client = HttpClient(
        req.get("timeout_seconds", 25),
        req.get("delay_seconds", 1.0),
        req.get("user_agent", "FujiRecipeImporter/0.3"),
    )
    crawler = Crawler(
        client, cfg["base_url"], cfg["index_url"], cfg["categories"], args.max_pages
    )
    discovered = crawler.discover(args.categories)
    urls = sorted({url for values in discovered.values() for url in values})
    if args.max_recipes:
        urls = urls[: args.max_recipes]
    logging.info("Discovered %d candidate article URLs", len(urls))
    if args.dry_run:
        args.output.mkdir(parents=True, exist_ok=True)
        write_json(
            args.output.parent / "discovered_urls.json",
            {"categories": discovered, "urls": urls},
        )
        print("\n".join(urls))
        return

    imported, failed = import_recipes(
        client,
        urls,
        args.output,
        download_images=args.download_images,
        max_photos=args.max_photos,
    )
    write_json(args.output.parent / "imported.json", {"count": len(imported), "recipes": imported})
    write_json(args.output.parent / "failed.json", {"count": len(failed), "failed": failed})
    logging.info(
        "Done: %d packages, %d failed. Output: %s",
        len(imported),
        len(failed),
        args.output.resolve(),
    )


if __name__ == "__main__":
    main()
