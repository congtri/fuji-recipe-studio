from dataclasses import asdict, dataclass, field
from typing import Any


@dataclass
class Recipe:
    """Raw recipe record produced by parsing.

    Normalization adds the app-schema fields (``parameters``,
    ``film_simulation``, canonical ``camera_model``, warnings, etc.).
    """

    id: str
    name: str
    source_url: str
    recipe_url: str | None = None
    source_site: str = "FUJI X WEEKLY"
    author: str | None = None
    published_at: str | None = None
    updated_at: str | None = None
    sensor_generations: list[str] = field(default_factory=list)
    camera_models: list[str] = field(default_factory=list)
    camera_model: str | None = None
    film_simulation: str | None = None
    raw_settings: list[dict[str, str]] = field(default_factory=list)
    parameters: dict[str, Any] = field(default_factory=dict)
    settings: dict[str, Any] = field(default_factory=dict)
    settings_raw: dict[str, str] = field(default_factory=dict)
    description: str | None = None
    images: list[dict[str, Any]] = field(default_factory=list)
    tags: list[str] = field(default_factory=list)
    warnings: list[dict[str, Any]] = field(default_factory=list)
    unmapped_settings: list[dict[str, str]] = field(default_factory=list)
    extraction: dict[str, Any] = field(default_factory=dict)

    def to_dict(self) -> dict[str, Any]:
        return asdict(self)
