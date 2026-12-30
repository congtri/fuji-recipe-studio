"""Categorized import errors used for diagnostics and failure reporting."""

from __future__ import annotations


class RecipeImportError(Exception):
    """Base error with a stable category, source URL and optional recipe name."""

    category = "import"

    def __init__(
        self,
        message: str,
        *,
        url: str | None = None,
        recipe_name: str | None = None,
    ) -> None:
        super().__init__(message)
        self.message = message
        self.url = url
        self.recipe_name = recipe_name

    def __str__(self) -> str:
        return self.message


class FetchError(RecipeImportError):
    category = "fetch"


class ParseError(RecipeImportError):
    category = "parse"


class NormalizationError(RecipeImportError):
    category = "normalization"


class ValidationError(RecipeImportError):
    category = "validation"


class ExportError(RecipeImportError):
    category = "export"
