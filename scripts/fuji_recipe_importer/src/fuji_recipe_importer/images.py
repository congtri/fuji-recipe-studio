from pathlib import Path
from urllib.parse import urlparse
import hashlib
import mimetypes

def download_images(client, recipes: list[dict], out_dir: Path, limit: int | None = None):
    image_dir = out_dir / "images"
    image_dir.mkdir(parents=True, exist_ok=True)
    count = 0
    for recipe in recipes:
        for item in recipe.get("images", []):
            if limit is not None and count >= limit:
                return count
            url = item.get("url")
            if not url:
                continue
            digest = hashlib.sha1(url.encode()).hexdigest()[:12]
            suffix = Path(urlparse(url).path).suffix.lower()[:8]
            if suffix not in (".jpg", ".jpeg", ".png", ".webp", ".gif"):
                suffix = ".jpg"
            dest = image_dir / f"{digest}{suffix}"
            if dest.exists():
                item["local_path"] = str(dest.relative_to(out_dir))
                continue
            try:
                response = client.get(url)
                content_type = response.headers.get("content-type", "")
                if not content_type.startswith("image/"):
                    continue
                dest.write_bytes(response.content)
                item["local_path"] = str(dest.relative_to(out_dir))
                count += 1
            except Exception as exc:
                item["download_error"] = str(exc)[:200]
    return count
