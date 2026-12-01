"""Reprojection utilities ensuring all vector and raster layers align to the canonical LAEA grid."""

from __future__ import annotations

import logging
from pathlib import Path

import geopandas as gpd
import numpy as np
import rasterio
from rasterio.warp import Resampling, reproject
from shapely.geometry import box

from core.config import GeneratorConfig

logger = logging.getLogger(__name__)


def clip_and_reproject_vector(
    gdf: gpd.GeoDataFrame,
    cfg: GeneratorConfig,
    clip_pad_deg: float = 2.0,
) -> gpd.GeoDataFrame:
    """Clip a WGS84 vector GeoDataFrame to padded Greece bounds and reproject to LAEA."""
    if gdf.empty:
        return gpd.GeoDataFrame(gdf, crs=cfg.target_crs)

    if gdf.crs is None:
        gdf = gdf.set_crs(cfg.source_crs)
    elif gdf.crs != cfg.source_crs:
        gdf = gdf.to_crs(cfg.source_crs)

    b = cfg.map_bounds["bounds_wgs84"]
    west_clip = float(b["lon_min"]) - clip_pad_deg
    # Keep Italian heel (~18.4E) out when running the Greece-only bounds preset
    if float(b["lon_min"]) >= 18.75:
        west_clip = max(west_clip, 18.95)
    clip_geom = box(
        west_clip,
        float(b["lat_min"]) - clip_pad_deg,
        float(b["lon_max"]) + clip_pad_deg,
        float(b["lat_max"]) + clip_pad_deg,
    )
    clipped = gpd.clip(gdf, clip_geom)
    if clipped.empty:
        return gpd.GeoDataFrame(clipped, crs=cfg.target_crs)

    projected = clipped.to_crs(cfg.target_crs)
    laea_clip = box(cfg.grid.xmin, cfg.grid.ymin, cfg.grid.xmax, cfg.grid.ymax)
    projected = gpd.clip(projected, laea_clip)
    projected = projected[~projected.geometry.is_empty & projected.geometry.notnull()].copy()
    return projected


def reproject_raster_to_grid(
    src_path: Path,
    cfg: GeneratorConfig,
    resampling: Resampling = Resampling.bilinear,
    dst_dtype: np.dtype = np.float32,
    nodata_val: float = -32768.0,
) -> np.ndarray:
    """Reproject a source GeoTIFF onto the exact canonical LAEA GridSpec."""
    dst = np.full((cfg.grid.height, cfg.grid.width), nodata_val, dtype=dst_dtype)
    with rasterio.open(src_path) as src:
        src_nodata = src.nodata if src.nodata is not None else nodata_val
        reproject(
            source=rasterio.band(src, 1),
            destination=dst,
            src_transform=src.transform,
            src_crs=src.crs or cfg.source_crs,
            src_nodata=src_nodata,
            dst_transform=cfg.grid.transform,
            dst_crs=cfg.target_crs,
            dst_nodata=nodata_val,
            resampling=resampling,
        )
    return dst
