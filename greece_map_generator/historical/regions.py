"""Canonical 15-province definitions and neighbor graph consistency."""

from __future__ import annotations

import logging
from typing import Any

from core.config import GeneratorConfig

logger = logging.getLogger(__name__)


def get_province_definitions(cfg: GeneratorConfig) -> list[dict[str, Any]]:
    """Return the 15 canonical provinces with both gameplay and geospatial attributes."""
    provinces = cfg.get_merged_provinces()
    if len(provinces) != 15:
        logger.warning("Expected 15 provinces per GDD, found %d.", len(provinces))
    return provinces
