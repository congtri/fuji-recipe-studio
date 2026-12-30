import json, os, re, hashlib
from pathlib import Path
from datetime import datetime, timezone
from .utils import slugify

def load_existing(path: Path) -> dict:
    if not path.exists():
        return {}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        return {r["source_url"]: r for r in data.get("recipes", [])}
    except (OSError, ValueError, KeyError):
        return {}

def write_json(path: Path, payload):
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(path.suffix + ".tmp")
    tmp.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
    tmp.replace(path)

def save_recipes(out_dir: Path, recipes: list[dict], existing: dict, manifest: dict):
    out_dir.mkdir(parents=True, exist_ok=True)
    recipes_dir = out_dir / "recipes"
    recipes_dir.mkdir(exist_ok=True)
    merged = dict(existing)
    for recipe in recipes:
        merged[recipe["source_url"]] = recipe
        write_json(recipes_dir / f'{recipe["id"]}.json', recipe)
    ordered = sorted(merged.values(), key=lambda x: x.get("name", "").casefold())
    payload = {"schema_version": "1.0.0", "source": "FUJI X WEEKLY", "generated_at": datetime.now(timezone.utc).isoformat(), "recipe_count": len(ordered), "recipes": ordered}
    write_json(out_dir / "recipes.json", payload)
    write_json(out_dir / "manifest.json", manifest)
    return len(ordered)
