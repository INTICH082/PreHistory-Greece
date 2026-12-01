"""Manual override support (locked_boundary, vertex edits, island reassignments) & adjacency."""

from __future__ import annotations

import logging
from typing import Any

import geopandas as gpd
from shapely.geometry import shape
from shapely.validation import make_valid

from core.config import GeneratorConfig

logger = logging.getLogger(__name__)


def apply_manual_overrides(gdf: gpd.GeoDataFrame, cfg: GeneratorConfig) -> gpd.GeoDataFrame:
    """Apply persistent manual overrides stored in config/manual_overrides.json."""
    overrides = cfg.manual_overrides or {}
    locked_ids = set(overrides.get("locked_boundaries", []))
    vertex_edits: dict[str, Any] = overrides.get("vertex_edits", {})

    if locked_ids:
        gdf["locked_boundary"] = gdf["id"].isin(locked_ids)

    for pid, geojson_geom in vertex_edits.items():
        mask = gdf["id"] == pid
        if mask.any():
            try:
                geom = make_valid(shape(geojson_geom))
                gdf.loc[mask, "geometry"] = geom
                gdf.loc[mask, "boundary_status"] = "manual_override"
                gdf.loc[mask, "confidence"] = 1.0
                logger.info("Applied manual vertex override for province '%s'.", pid)
            except Exception as exc:
                logger.warning("Failed manual override for '%s': %s", pid, exc)

    return gdf


def compute_land_adjacencies(gdf: gpd.GeoDataFrame, buffer_m: float = 1500.0) -> dict[str, list[str]]:
    """Compute land-border neighbor graph from cleaned province polygons."""
    adj: dict[str, list[str]] = {row["id"]: [] for _, row in gdf.iterrows()}
    rows = list(gdf.iterrows())
    for i in range(len(rows)):
        id_a = rows[i][1]["id"]
        geom_a = rows[i][1]["geometry"].buffer(buffer_m)
        for j in range(i + 1, len(rows)):
            id_b = rows[j][1]["id"]
            geom_b = rows[j][1]["geometry"]
            if geom_a.intersects(geom_b):
                adj[id_a].append(id_b)
                adj[id_b].append(id_a)
    return adj
