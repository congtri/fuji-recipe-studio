import hashlib, io, json, zipfile
from pathlib import Path
from PIL import Image, ImageOps

FIXED_ZIP_TIME = (2020, 1, 1, 0, 0, 0)
PHOTO_MAX_DIMENSION = 1920
PHOTO_QUALITY_START = 85
PHOTO_QUALITY_FLOOR = 65
THUMB_MAX_SIZE = (640, 480)
THUMB_QUALITY = 80
COMBINED_PHOTO_TARGET = 1_000_000

def sha256(data: bytes) -> str:
    return "sha256:" + hashlib.sha256(data).hexdigest()

def json_bytes(value) -> bytes:
    return (json.dumps(value, ensure_ascii=False, indent=2, sort_keys=True) + "\n").encode("utf-8")

def _jpeg_bytes(image: Image.Image, quality: int) -> bytes:
    buf = io.BytesIO()
    image.save(buf, format="JPEG", quality=quality, optimize=True, progressive=False)
    return buf.getvalue()

def _open_oriented(path: Path):
    with Image.open(path) as src:
        image = ImageOps.exif_transpose(src).convert("RGB")
        original = {"width": image.width, "height": image.height}
        image.thumbnail((PHOTO_MAX_DIMENSION, PHOTO_MAX_DIMENSION), Image.Resampling.LANCZOS)
        return image.copy(), original

def _compress_photo(image: Image.Image, target_bytes: int):
    quality = PHOTO_QUALITY_START
    data = _jpeg_bytes(image, quality)
    while len(data) > target_bytes and quality > PHOTO_QUALITY_FLOOR:
        quality = max(PHOTO_QUALITY_FLOOR, quality - 5)
        data = _jpeg_bytes(image, quality)
    return data, quality

def _thumbnail(image: Image.Image):
    thumb = image.copy()
    thumb.thumbnail(THUMB_MAX_SIZE, Image.Resampling.LANCZOS)
    data = _jpeg_bytes(thumb, THUMB_QUALITY)
    return data, thumb.width, thumb.height

def _zip_write(zf, name: str, data: bytes, compression: int):
    info = zipfile.ZipInfo(name, FIXED_ZIP_TIME)
    info.compress_type = compression
    info.create_system = 3
    info.external_attr = 0o100644 << 16
    zf.writestr(info, data)

def build_frecipe(recipe: dict, image_paths: list[Path], output_path: Path, application_version="1.0"):
    output_path.parent.mkdir(parents=True, exist_ok=True)
    recipe = dict(recipe)
    photos, photo_bytes, source_images = [], {}, []
    # The combined target is approximate. Allocate proportional equal budgets,
    # then reduce quality no lower than the app's documented floor.
    budget_each = max(100_000, COMBINED_PHOTO_TARGET // max(1, len(image_paths)))
    for index, path in enumerate(image_paths, 1):
        image, original = _open_oriented(Path(path))
        photo_id = f"sample_{index:02d}"
        data, quality = _compress_photo(image, budget_each)
        stored = {"width": image.width, "height": image.height}
        entry_path = f"photos/{photo_id}.jpg"
        source_data = Path(path).read_bytes()
        photos.append({
            "id": photo_id, "path": entry_path, "format": "jpeg",
            "compression": {"is_compressed": True, "algorithm": "jpeg", "version": 1, "quality": round(quality / 100, 2)},
            "original": original, "stored": stored,
            "checksum": sha256(data), "source_checksum": sha256(source_data),
        })
        photo_bytes[entry_path] = data
        source_images.append((photo_id, image, data))

    if source_images:
        cover_id, cover_image, _ = source_images[0]
        thumb_data, tw, th = _thumbnail(cover_image)
        thumbnail = {
            "path": "thumbnail.jpg", "format": "jpeg",
            "compression": {"algorithm": "jpeg", "version": 1, "quality": THUMB_QUALITY / 100},
            "original": photos[0]["original"], "stored": {"width": tw, "height": th},
            "checksum": sha256(thumb_data), "source_photo_id": cover_id,
            "source_checksum": photos[0]["checksum"],
        }
        recipe["cover_photo_id"] = cover_id
    else:
        thumb_data, thumbnail = None, None
        recipe["cover_photo_id"] = None

    recipe.setdefault("isFavorite", False)
    manifest = {
        "application_version": application_version,
        "format": "frecipe",
        "photos": photos,
        "recipe_id": recipe["id"],
        "schema_version": 1,
    }
    if thumbnail:
        manifest["thumbnail"] = thumbnail

    with zipfile.ZipFile(output_path, "w", allowZip64=False) as zf:
        _zip_write(zf, "manifest.json", json_bytes(manifest), zipfile.ZIP_DEFLATED)
        _zip_write(zf, "recipe.json", json_bytes(recipe), zipfile.ZIP_DEFLATED)
        if thumb_data:
            _zip_write(zf, "thumbnail.jpg", thumb_data, zipfile.ZIP_STORED)
        for name, data in photo_bytes.items():
            _zip_write(zf, name, data, zipfile.ZIP_STORED)
    return manifest
