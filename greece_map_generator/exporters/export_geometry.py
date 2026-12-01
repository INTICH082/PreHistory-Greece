"""Export clean vector geometries (territories, coastlines, rivers, ancient roads) for Godot & GIS."""

from __future__ import annotations

import json
import logging
from pathlib import Path
from typing import Any

import geopandas as gpd

from core.config import GeneratorConfig

logger = logging.getLogger(__name__)


def _lines_to_uv_json(gdf: gpd.GeoDataFrame, cfg: GeneratorConfig, simplify_m: float = 800.0) -> list[dict[str, Any]]:
    features: list[dict[str, Any]] = []
    if gdf.empty:
        return features
    for _, row in gdf.iterrows():
        geom = row.geometry
        if geom is None or geom.is_empty:
            continue
        geom = geom.simplify(simplify_m, preserve_topology=True)
        lines = list(geom.geoms) if geom.geom_type == "MultiLineString" else [geom]
        for line in lines:
            if line.geom_type != "LineString" or len(line.coords) < 2:
                continue
            pts_uv = []
            for x, y in line.coords:
                u, v = cfg.grid.laea_to_uv(x, y)
                pts_uv.append([round(u, 5), round(v, 5)])
            features.append(
                {
                    "name": str(row.get("name") or ""),
                    "points_uv": pts_uv,
                }
            )
    return features


def export_vector_layers(gdf: gpd.GeoDataFrame, cfg: GeneratorConfig) -> dict[str, Path]:
    """Save GPKG/GeoJSON territories and lightweight UV vector overlays for Godot."""
    gpkg_out = cfg.output_dir / "territories_laea.gpkg"
    gdf.to_file(gpkg_out, driver="GPKG")

    wgs_gdf = gdf.to_crs(cfg.source_crs)
    geojson_out = cfg.output_dir / "territories_wgs84.geojson"
    wgs_gdf.to_file(geojson_out, driver="GeoJSON")

    coast_wgs = cfg.output_dir / "coastline.geojson"
    if coast_wgs.exists():
        (cfg.godot_data_dir / "coastline.geojson").write_bytes(coast_wgs.read_bytes())

    rivers_laea = cfg.intermediate_dir / "rivers_laea.geojson"
    rivers_json_path = cfg.godot_data_dir / "rivers.json"
    if rivers_laea.exists():
        rgdf = gpd.read_file(rivers_laea)
        rivers_json_path.write_text(
            json.dumps({"rivers": _lines_to_uv_json(rgdf, cfg)}, ensure_ascii=False, indent=2),
            encoding="utf-8",
        )

    roads_laea = cfg.intermediate_dir / "ancient_roads_laea.geojson"
    roads_json_path = cfg.godot_data_dir / "roads.json"
    if roads_laea.exists():
        agdf = gpd.read_file(roads_laea)
        roads_json_path.write_text(
            json.dumps({"roads": _lines_to_uv_json(agdf, cfg)}, ensure_ascii=False, indent=2),
            encoding="utf-8",
        )

    logger.info("Vector geometry exported: GPKG, GeoJSON, rivers.json, roads.json")
    return {
        "territories_gpkg": gpkg_out,
        "territories_geojson": geojson_out,
        "rivers_json": rivers_json_path,
        "roads_json": roads_json_path,
    }
