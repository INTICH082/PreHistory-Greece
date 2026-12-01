"""Copernicus DEM mosaic and reprojection to canonical LAEA grid."""

from __future__ import annotations

import logging
from pathlib import Path

import numpy as np
import rasterio
from rasterio.merge import merge
from rasterio.warp import Resampling, reproject

from core.config import GeneratorConfig

logger = logging.getLogger(__name__)


def build_land_elevation(cfg: GeneratorConfig) -> Path:
    """Mosaic Copernicus DEM GeoTIFF tiles and warp to canonical LAEA grid."""
    dem_dir = cfg.source_data_dir / "copernicus"
    tif_paths = sorted(dem_dir.glob("*.tif"))
    if not tif_paths:
        raise FileNotFoundError(
            f"No Copernicus DEM GeoTIFF tiles found in {dem_dir}. Run --stage import first."
        )

    logger.info("Mosaicking %d Copernicus DEM tiles ...", len(tif_paths))
    datasets = [rasterio.open(p) for p in tif_paths]
    try:
        mosaic_arr, mosaic_transform = merge(datasets, nodata=-32768.0)
        src_crs = datasets[0].crs or cfg.source_crs
    finally:
        for ds in datasets:
            ds.close()

    dem_laea = np.full((cfg.grid.height, cfg.grid.width), -32768.0, dtype=np.float32)
    reproject(
        source=mosaic_arr[0].astype(np.float32),
        destination=dem_laea,
        src_transform=mosaic_transform,
        src_crs=src_crs,
        src_nodata=-32768.0,
        dst_transform=cfg.grid.transform,
        dst_crs=cfg.target_crs,
        dst_nodata=-32768.0,
        resampling=Resampling.bilinear,
    )

    out_tif = cfg.intermediate_dir / "copernicus_dem_laea.tif"
    with rasterio.open(
        out_tif,
        "w",
        driver="GTiff",
        height=cfg.grid.height,
        width=cfg.grid.width,
        count=1,
        dtype=np.float32,
        crs=cfg.target_crs,
        transform=cfg.grid.transform,
        nodata=-32768.0,
        compress="deflate",
    ) as dst:
        dst.write(dem_laea, 1)

    valid = dem_laea[dem_laea > -30000.0]
    logger.info(
        "Copernicus DEM LAEA saved (%s): min=%.1fm, max=%.1fm",
        out_tif.name,
        float(np.min(valid)) if valid.size else 0.0,
        float(np.max(valid)) if valid.size else 0.0,
    )
    return out_tif
