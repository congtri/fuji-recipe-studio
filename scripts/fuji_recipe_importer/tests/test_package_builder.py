\
import json, zipfile
from pathlib import Path
from PIL import Image
from fuji_recipe_importer.package_builder import build_frecipe

def test_build_package_without_photos(tmp_path):
    recipe = {"cameraModel":"xt4", "cover_photo_id":None, "createdAt":"2026-01-01T00:00:00Z", "filmSimulation":"Classic Chrome", "id":"A1000000-0000-4000-8000-000000000001", "isFavorite":False, "name":"Test", "parameters":{"highlight":-2}, "previewMode":"reference", "updatedAt":"2026-01-01T00:00:00Z"}
    out = tmp_path / "Test.frecipe"
    build_frecipe(recipe, [], out)
    with zipfile.ZipFile(out) as z:
        assert set(z.namelist()) == {"manifest.json", "recipe.json"}
        manifest = json.loads(z.read("manifest.json"))
        assert manifest["format"] == "frecipe" and manifest["schema_version"] == 1
        assert "thumbnail" not in manifest

def test_build_package_with_photo(tmp_path):
    source = tmp_path / "sample.png"
    Image.new("RGB", (2400, 1600), "white").save(source)
    recipe = {"cameraModel":"xt4", "createdAt":"2026-01-01T00:00:00Z", "filmSimulation":"Classic Chrome", "id":"A1000000-0000-4000-8000-000000000001", "name":"Test", "parameters":{}, "previewMode":"reference", "updatedAt":"2026-01-01T00:00:00Z"}
    out = tmp_path / "Test.frecipe"
    build_frecipe(recipe, [source], out)
    with zipfile.ZipFile(out) as z:
        assert {"manifest.json", "recipe.json", "thumbnail.jpg", "photos/sample_01.jpg"} == set(z.namelist())
        manifest = json.loads(z.read("manifest.json"))
        assert manifest["photos"][0]["stored"]["width"] == 1920
        assert manifest["thumbnail"]["stored"]["width"] <= 640
