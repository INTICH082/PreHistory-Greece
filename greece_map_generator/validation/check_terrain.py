"""Validate elevation/bathymetry range, NoData integrity, and land/sea separation."""

from __future__ import annotations

from typing import Any

import numpy as np
import rasterio

from core.config import GeneratorConfig


def run_terrain_checks(cfg: GeneratorConfig) -> dict[str, Any]:
    with rasterio.open(cfg.output_dir / "heightmap.tif") as ds:
        elev = ds.read(1).astype(np.float32)
    with rasterio.open(cfg.intermediate_dir / "land_mask.tif") as ds:
        land = ds.read(1) > 0

    has_nan = bool(np.isnan(elev).any())
    land_vals = elev[land]
    sea_vals = elev[~land]
    land_min = float(np.min(land_vals)) if land_vals.size else 0.0
    land_max = float(np.max(land_vals)) if land_vals.size else 0.0
    sea_min = float(np.min(sea_vals)) if sea_vals.size else 0.0
    sea_max = float(np.max(sea_vals)) if sea_vals.size else 0.0

    # Check Mount Olympus & Mediterranean trench sanity
    passed = (
        not has_nan
        and land_min >= 0.0
        and land_max >= 2400.0
        and sea_max <= 0.0
        and sea_min <= -1000.0
    )
    return {
        "has_nan": has_nan,
        "land_min_m": round(land_min, 2),
        "land_max_m": round(land_max, 2),
        "sea_min_m": round(sea_min, 2),
        "sea_max_m": round(sea_max, 2),
        "passed": passed,
    }
