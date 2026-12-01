"""Hydrography (rivers and lakes) processing from Natural Earth & AWMC."""

from __future__ import annotations

import logging
from pathlib import Path

import geopandas as gpd
import numpy as np
import pandas as pd
import rasterio
from rasterio.features import rasterize

from core.config import GeneratorConfig
from processors.reproject import clip_and_reproject_vector

logger = logging.getLogger(__name__)


def build_hydrography(cfg: GeneratorConfig) -> dict[str, Path]:
    """Process Natural Earth and AWMC rivers & lakes in LAEA projection."""
    ne_dir = cfg.source_data_dir / "natural_earth"
    awmc_dir = cfg.source_data_dir / "awmc"

    river_frames: list[gpd.GeoDataFrame] = []
    for folder_name in ("ne_10m_rivers_lake_centerlines", "ne_10m_rivers_europe"):
        folder = ne_dir / folder_name
        shps = list(folder.glob("*.shp")) if folder.exists() else []
        if shps:
            gdf = clip_and_reproject_vector(gpd.read_file(shps[0]), cfg)
            if not gdf.empty:
                keep_cols = [c for c in ("name", "scalerank", "geometry") if c in gdf.columns]
                sub = gdf[keep_cols].copy()
                sub["source"] = folder_name
                river_frames.append(sub)

    awmc_water = awmc_dir / "inland_water.geojson"
    if awmc_water.exists():
        try:
            awmc_gdf = clip_and_reproject_vector(gpd.read_file(awmc_water), cfg)
            lines = awmc_gdf[awmc_gdf.geometry.geom_type.isin(["LineString", "MultiLineString"])].copy()
            if not lines.empty:
                lines["source"] = "awmc"
                river_frames.append(lines[["geometry", "source"]])
        except Exception as exc:
            logger.warning("Could not parse AWMC inland_water.geojson: %s", exc)

    if river_frames:
        rivers_laea = gpd.GeoDataFrame(pd.concat(river_frames, ignore_index=True), crs=cfg.target_crs)
    else:
        rivers_laea = gpd.GeoDataFrame({"name": [], "source": [], "geometry": []}, crs=cfg.target_crs)

    rivers_path = cfg.intermediate_dir / "rivers_laea.geojson"
    rivers_laea.to_file(rivers_path, driver="GeoJSON")

    # Lakes
    lake_frames: list[gpd.GeoDataFrame] = []
    for folder_name in ("ne_10m_lakes", "ne_10m_lakes_europe"):
        folder = ne_dir / folder_name
        shps = list(folder.glob("*.shp")) if folder.exists() else []
        if shps:
            gdf = clip_and_reproject_vector(gpd.read_file(shps[0]), cfg)
            if not gdf.empty:
                keep_cols = [c for c in ("name", "geometry") if c in gdf.columns]
                lake_frames.append(gdf[keep_cols].copy())

    if lake_frames:
        lakes_laea = gpd.GeoDataFrame(pd.concat(lake_frames, ignore_index=True), crs=cfg.target_crs)
    else:
        lakes_laea = gpd.GeoDataFrame({"name": [], "geometry": []}, crs=cfg.target_crs)

    lakes_path = cfg.intermediate_dir / "lakes_laea.geojson"
    lakes_laea.to_file(lakes_path, driver="GeoJSON")

    # Rasterize river mask for cost-map & fertility water proximity calculations
    river_shapes = [(g, 1) for g in rivers_laea.geometry if g is not None and not g.is_empty]
    river_mask = (
        rasterize(
            shapes=river_shapes,
            out_shape=(cfg.grid.height, cfg.grid.width),
            transform=cfg.grid.transform,
            fill=0,
            all_touched=True,
            dtype=np.uint8,
        )
        if river_shapes
        else np.zeros((cfg.grid.height, cfg.grid.width), dtype=np.uint8)
    )
    river_tif = cfg.intermediate_dir / "river_mask.tif"
    with rasterio.open(
        river_tif,
        "w",
        driver="GTiff",
        height=cfg.grid.height,
        width=cfg.grid.width,
        count=1,
        dtype=np.uint8,
        crs=cfg.target_crs,
        transform=cfg.grid.transform,
        compress="deflate",
    ) as dst:
        dst.write(river_mask, 1)

    logger.info("Hydrography processed: %d rivers, %d lakes.", len(rivers_laea), len(lakes_laea))
    return {"rivers_laea": rivers_path, "lakes_laea": lakes_path, "river_mask_tif": river_tif}
