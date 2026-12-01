"""Topology validation for the 15 generated province polygons."""

from __future__ import annotations

import logging
from typing import Any

import geopandas as gpd

logger = logging.getLogger(__name__)


def validate_territory_topology(gdf: gpd.GeoDataFrame) -> dict[str, Any]:
    """Verify 15 valid, non-overlapping polygons with expected geometry properties."""
    issues: list[str] = []
    invalid_ids: list[str] = []

    for _, row in gdf.iterrows():
        pid = row["id"]
        geom = row["geometry"]
        if geom is None or geom.is_empty:
            issues.append(f"Province '{pid}' has empty geometry.")
            invalid_ids.append(pid)
        elif not geom.is_valid:
            issues.append(f"Province '{pid}' has invalid polygon topology.")
            invalid_ids.append(pid)

    # Check pairwise overlaps (> 0.05 km^2 tolerance)
    overlaps: list[tuple[str, str, float]] = []
    rows = list(gdf.iterrows())
    for i in range(len(rows)):
        for j in range(i + 1, len(rows)):
            ga = rows[i][1]["geometry"]
            gb = rows[j][1]["geometry"]
            if ga.intersects(gb):
                area_km2 = float(ga.intersection(gb).area / 1_000_000.0)
                if area_km2 > 0.05:
                    overlaps.append((rows[i][1]["id"], rows[j][1]["id"], round(area_km2, 3)))
                    issues.append(f"Overlap between {rows[i][1]['id']} and {rows[j][1]['id']}: {area_km2:.3f} km2")

    return {
        "province_count": len(gdf),
        "expected_province_count": 15,
        "invalid_ids": invalid_ids,
        "overlaps": overlaps,
        "passed": len(gdf) == 15 and len(issues) == 0,
        "issues": issues,
    }
