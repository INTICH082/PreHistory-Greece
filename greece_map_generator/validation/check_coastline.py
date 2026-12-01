"""Validate coastline continuity, land coverage, and minor islands preservation."""

from __future__ import annotations

from typing import Any

import numpy as np
import rasterio
from scipy.ndimage import label

from core.config import GeneratorConfig


def run_coastline_checks(cfg: GeneratorConfig) -> dict[str, Any]:
    with rasterio.open(cfg.intermediate_dir / "land_mask.tif") as ds:
        land = ds.read(1) > 0

    labeled, num_components = label(land)
    land_pct = float(np.mean(land) * 100.0)
    return {
        "land_coverage_percent": round(land_pct, 2),
        "land_components_count": int(num_components),
        "coastline_geojson_exists": (cfg.output_dir / "coastline.geojson").exists(),
        "passed": (10.0 <= land_pct <= 85.0) and num_components >= 15,
    }
