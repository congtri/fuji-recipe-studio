#!/bin/bash
# Rebuilds the five bundled default `.frecipe` packages from the recipe
# definitions in scripts/DefaultRecipeGenerator.swift and the sample photos
# saved beside the original recipe pages.
#
# Usage:
#   ./scripts/generate_default_recipes.sh [saved-recipes-folder]
#
# The folder defaults to ~/Downloads/Recipes and must contain the five saved
# `*.html` pages with their `*_files` asset directories. The generator compiles
# the app's real package, compression, thumbnail and ZIP services with swiftc so
# the packages match exactly what the app itself saves.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SOURCE_DIR="${1:-$HOME/Downloads/Recipes}"
OUTPUT_DIR="$ROOT/FujiRecipeStudio/Resources/DefaultRecipes"

if [ ! -d "$SOURCE_DIR" ]; then
    echo "error: source folder not found: $SOURCE_DIR" >&2
    echo "usage: $0 [saved-recipes-folder]" >&2
    exit 1
fi

BUILD_DIR="$(mktemp -d "${TMPDIR:-/tmp}/fuji-default-recipes.XXXXXX")"
trap 'rm -rf "$BUILD_DIR"' EXIT
TOOL="$BUILD_DIR/DefaultRecipeGenerator"

swiftc -O -parse-as-library -swift-version 6 \
    "$ROOT/FujiRecipeStudio/Domain/CameraModel.swift" \
    "$ROOT/FujiRecipeStudio/Domain/ParameterSpec.swift" \
    "$ROOT/FujiRecipeStudio/Domain/SupportRules.swift" \
    "$ROOT/FujiRecipeStudio/Domain/Recipe.swift" \
    "$ROOT/FujiRecipeStudio/Domain/RecipeParameters.swift" \
    "$ROOT/FujiRecipeStudio/Services/RecipePackage/ChecksumService.swift" \
    "$ROOT/FujiRecipeStudio/Services/RecipePackage/ImageCompressionService.swift" \
    "$ROOT/FujiRecipeStudio/Services/RecipePackage/ImageMetadataService.swift" \
    "$ROOT/FujiRecipeStudio/Services/RecipePackage/RecipePackageModels.swift" \
    "$ROOT/FujiRecipeStudio/Services/RecipePackage/RecipePackageService.swift" \
    "$ROOT/FujiRecipeStudio/Services/RecipePackage/RecipeThumbnailService.swift" \
    "$ROOT/FujiRecipeStudio/Services/RecipePackage/ZIPArchiveService.swift" \
    "$ROOT/scripts/DefaultRecipeGenerator.swift" \
    -framework CoreGraphics \
    -framework ImageIO \
    -framework UniformTypeIdentifiers \
    -framework CryptoKit \
    -lz \
    -o "$TOOL"

"$TOOL" "$SOURCE_DIR" "$OUTPUT_DIR"
