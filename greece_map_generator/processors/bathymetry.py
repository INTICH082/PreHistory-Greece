"""Bathymetry processing (GEBCO / ETOPO2022) and land/sea heightmap fusion."""

from __future__ import annotations

import logging
from pathlib import Path

import netCDF4
import numpy as np
import rasterio
from rasterio.transform import from_bounds
from rasterio.warp import Resampling, reproject

from core.config import GeneratorConfig

logger = logging.getLogger(__name__)


def _load_bathymetry_source(cfg: GeneratorConfig) -> tuple[np.ndarray, rasterio.Affine, str]:
    gebco_dir = cfg.source_data_dir / "gebco"
    candidates = sorted(
        [p for p in gebco_dir.glob("*") if p.suffix.lower() in (".nc", ".tif", ".tiff")],
        key=lambda p: (1 if p.name.startswith("etopo2022_") else 0, p.name),
    )
    if not candidates:
        raise FileNotFoundError(
            f"No bathymetry file (.nc or .tif) found in {gebco_dir}. "
            "Run --stage import or place GEBCO 2026 NetCDF/GeoTIFF into source_data/gebco/."
        )

    src_path = candidates[0]
    logger.info("Loading bathymetry source: %s", src_path.name)

    if src_path.suffix.lower() in (".tif", ".tiff"):
        with rasterio.open(src_path) as ds:
            arr = ds.read(1).astype(np.float32)
            nodata = ds.nodata if ds.nodata is not None else -32768.0
            arr[arr == nodata] = -32768.0
            return arr, ds.transform, str(ds.crs or cfg.source_crs)

    # NetCDF (GEBCO or ETOPO2022)
    with netCDF4.Dataset(src_path, "r") as nc:
        var_name = next((v for v in ("elevation", "z", "bathymetry", "Band1") if v in nc.variables), None)
        lon_name = next((v for v in ("lon", "x", "longitude") if v in nc.variables), None)
        lat_name = next((v for v in ("lat", "y", "latitude") if v in nc.variables), None)
        if not (var_name and lon_name and lat_name):
            raise ValueError(f"Unsupported NetCDF schema in {src_path}: vars={list(nc.variables.keys())}")

        lons = np.asarray(nc.variables[lon_name][:], dtype=np.float64)
        lats = np.asarray(nc.variables[lat_name][:], dtype=np.float64)
        z = np.asarray(nc.variables[var_name][:], dtype=np.float32)
        if z.ndim == 3:
            z = z[0]

        # Ensure north-to-south row ordering for GeoTIFF transform
        if lats[0] < lats[-1]:
            lats = lats[::-1]
            z = z[::-1, :]

        dx = abs(float(lons[1] - lons[0])) if len(lons) > 1 else 0.0041666667
        dy = abs(float(lats[1] - lats[0])) if len(lats) > 1 else 0.0041666667
        transform = from_bounds(
            float(lons.min()) - 0.5 * dx,
            float(lats.max()) - len(lats) * dy + 0.5 * dy,
            float(lons.min()) + len(lons) * dx - 0.5 * dx,
            float(lats.max()) + 0.5 * dy,
            len(lons),
            len(lats),
        )
        return z, transform, "EPSG:4326"


def build_bathymetry_and_merged_heightmap(cfg: GeneratorConfig) -> dict[str, Path]:
    """Reproject bathymetry to LAEA and merge land Copernicus DEM + sea bathymetry."""
    land_mask_path = cfg.intermediate_dir / "land_mask.tif"
    dem_path = cfg.intermediate_dir / "copernicus_dem_laea.tif"
    if not land_mask_path.exists() or not dem_path.exists():
        raise FileNotFoundError("Missing land_mask.tif or copernicus_dem_laea.tif. Run earlier stages.")

    with rasterio.open(land_mask_path) as lm_ds:
        land_mask = lm_ds.read(1) > 0
    with rasterio.open(dem_path) as dem_ds:
        dem_land = dem_ds.read(1).astype(np.float32)

    bathy_src, bathy_transform, bathy_crs = _load_bathymetry_source(cfg)
    bathy_laea = np.full((cfg.grid.height, cfg.grid.width), -32768.0, dtype=np.float32)
    reproject(
        source=bathy_src,
        destination=bathy_laea,
        src_transform=bathy_transform,
        src_crs=bathy_crs,
        src_nodata=-32768.0,
        dst_transform=cfg.grid.transform,
        dst_crs=cfg.target_crs,
        dst_nodata=-32768.0,
        resampling=Resampling.bilinear,
    )

    bathy_tif = cfg.output_dir / "bathymetry.tif"
    with rasterio.open(
        bathy_tif,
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
        dst.write(bathy_laea, 1)

    # Merge according to specification:
    # H(x,y) = H_land(x,y) on land, H_sea(x,y) in sea, sea level = 0.
    min_land_m = float(cfg.terrain_settings.get("land_min_elevation_m", 1.0))
    max_sea_m = float(cfg.terrain_settings.get("sea_max_elevation_m", -1.0))

    # Fill any tiny coastal NoData on land with ETOPO/GEBCO or min_land_m
    land_valid = np.where(dem_land > -30000.0, dem_land, np.where(bathy_laea > -30000.0, bathy_laea, min_land_m))
    land_heights = np.maximum(land_valid, min_land_m)

    sea_valid = np.where(bathy_laea > -30000.0, bathy_laea, -50.0)
    sea_depths = np.minimum(sea_valid, max_sea_m)

    merged_heightmap = np.where(land_mask, land_heights, sea_depths).astype(np.float32)

    hm_tif = cfg.output_dir / "heightmap.tif"
    with rasterio.open(
        hm_tif,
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
        dst.write(merged_heightmap, 1)

    logger.info(
        "Merged heightmap created: land max=%.1fm, sea min=%.1fm",
        float(np.max(merged_heightmap[land_mask])) if np.any(land_mask) else 0.0,
        float(np.min(merged_heightmap[~land_mask])) if np.any(~land_mask) else 0.0,
    )
    return {"bathymetry_tif": bathy_tif, "heightmap_tif": hm_tif}
