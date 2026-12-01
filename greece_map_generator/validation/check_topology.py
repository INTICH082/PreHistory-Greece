"""Validate polygon topology, ID-map consistency, and 15-province GDD alignment."""

from __future__ import annotations

import json
from typing import Any

import geopandas as gpd
import numpy as np
import rasterio

from core.config import GeneratorConfig
from territories.validation import validate_territory_topology


def run_topology_checks(cfg: GeneratorConfig) -> dict[str, Any]:
    gpkg = cfg.output_dir / "territories_laea.gpkg"
    id_tif = cfg.output_dir / "territory_id_map.tif"
    terr_json = cfg.godot_data_dir / "territories.json"

    gdf = gpd.read_file(gpkg)
    topo = validate_territory_topology(gdf)

    with rasterio.open(id_tif) as ds:
        id_map = ds.read(1)
    with rasterio.open(cfg.intermediate_dir / "land_mask.tif") as ds:
        land = ds.read(1) > 0

    unassigned_land_px = int(np.sum(land & (id_map == 0)))
    unique_ids = sorted(int(v) for v in np.unique(id_map) if v > 0)

    # Check that no Greek/Aegean/Ionian island (< 15,000 km2) is split across multiple countries
    from scipy.ndimage import label as _label

    labeled_islands, n_islands = _label(land)
    px_area_km2 = (cfg.grid.pixel_width_m / 1000.0) * (cfg.grid.pixel_height_m / 1000.0)
    split_islands = []
    for isl_id in range(1, n_islands + 1):
        mask = labeled_islands == isl_id
        area_km2 = float(np.sum(mask)) * px_area_km2
        if area_km2 < 15000.0:
            owners = [int(v) for v in np.unique(id_map[mask]) if v > 0]
            if len(owners) > 1:
                split_islands.append({"area_km2": round(area_km2, 1), "owner_ids": owners})

    tdata = json.loads(terr_json.read_text(encoding="utf-8"))
    coastal_mismatches = []
    for p in tdata.get("provinces", []):
        if bool(p["is_coastal_expected"]) != bool(p["is_coastal_actual"]):
            coastal_mismatches.append(
                {
                    "id": p["id"],
                    "expected": p["is_coastal_expected"],
                    "actual": p["is_coastal_actual"],
                }
            )

    passed = (
        topo["passed"]
        and unassigned_land_px == 0
        and len(unique_ids) == 15
        and len(coastal_mismatches) == 0
        and len(split_islands) == 0
    )
    return {
        "topology": topo,
        "unassigned_land_pixels": unassigned_land_px,
        "unique_raster_ids": unique_ids,
        "split_islands": split_islands,
        "coastal_mismatches": coastal_mismatches,
        "passed": passed,
    }
