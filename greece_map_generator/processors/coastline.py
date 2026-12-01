"""Coastline, land polygons, minor islands, and land mask processing."""

from __future__ import annotations

import logging
from pathlib import Path

import geopandas as gpd
import numpy as np
import pandas as pd
import rasterio
from PIL import Image
from rasterio.features import rasterize
from shapely.ops import unary_union

from core.config import GeneratorConfig
from processors.reproject import clip_and_reproject_vector

logger = logging.getLogger(__name__)


def _find_shapefile(base_dir: Path, folder_name: str) -> Path | None:
    folder = base_dir / folder_name
    if not folder.exists():
        return None
    shps = list(folder.glob("*.shp"))
    return shps[0] if shps else None


def build_coastline_and_land_mask(cfg: GeneratorConfig) -> dict[str, Path]:
    """Build unified LAEA land + minor islands mask and coastline GeoJSONs."""
    ne_dir = cfg.source_data_dir / "natural_earth"
    land_shp = _find_shapefile(ne_dir, "ne_10m_land")
    minor_shp = _find_shapefile(ne_dir, "ne_10m_minor_islands")
    coast_shp = _find_shapefile(ne_dir, "ne_10m_coastline")

    if land_shp is None:
        raise FileNotFoundError(
            f"Missing Natural Earth land shapefile in {ne_dir}. Run --stage import first."
        )

    land_gdf = clip_and_reproject_vector(gpd.read_file(land_shp), cfg)
    parts = [land_gdf[["geometry"]]]

    minor_count = 0
    if minor_shp is not None:
        minor_gdf = clip_and_reproject_vector(gpd.read_file(minor_shp), cfg)
        minor_count = len(minor_gdf)
        if not minor_gdf.empty:
            parts.append(minor_gdf[["geometry"]])
    else:
        logger.warning("Minor islands shapefile not found; small Aegean islands may be missing.")

    merged_land = gpd.GeoDataFrame(
        pd.concat(parts, ignore_index=True),
        crs=cfg.target_crs,
    )
    merged_land["geometry"] = merged_land.geometry.buffer(0)
    merged_land = merged_land[~merged_land.geometry.is_empty].copy()

    # Rasterize mainland with all_touched=False so narrow straits (Euripus/Chalcis, Lefkada)
    # stay distinct, while rasterizing minor_islands with all_touched=True so small Aegean islets stay intact.
    land_shapes = [(geom, 1) for geom in land_gdf.geometry if geom is not None and not geom.is_empty]
    land_mask = rasterize(
        shapes=land_shapes,
        out_shape=(cfg.grid.height, cfg.grid.width),
        transform=cfg.grid.transform,
        fill=0,
        all_touched=False,
        dtype=np.uint8,
    )
    if minor_shp is not None and minor_count > 0:
        minor_shapes = [(geom, 1) for geom in minor_gdf.geometry if geom is not None and not geom.is_empty]
        if minor_shapes:
            minor_mask = rasterize(
                shapes=minor_shapes,
                out_shape=(cfg.grid.height, cfg.grid.width),
                transform=cfg.grid.transform,
                fill=0,
                all_touched=True,
                dtype=np.uint8,
            )
            land_mask = np.maximum(land_mask, minor_mask)

    # Ensure Euripus Strait at Chalcis (~38.463N, 23.590E) isn't bridged by 1 diagonal pixel
    # so Euboea is treated as an intact island (~3,655 km2) controlled by a single province.
    ex, ey = cfg.wgs84_to_laea(23.591, 38.463)
    ecol, erow = cfg.grid.laea_to_pixel(ex, ey)
    er, ec = int(round(erow)), int(round(ecol))
    if 1 <= er < cfg.grid.height - 1 and 1 <= ec < cfg.grid.width - 1:
        # Only open a 1-pixel strait if land exists on both Euboea (east) and Boeotia (west) sides
        land_mask[er - 1 : er + 2, ec] = 0

    land_mask_tif = cfg.intermediate_dir / "land_mask.tif"
    with rasterio.open(
        land_mask_tif,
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
        dst.write(land_mask, 1)

    land_mask_png = cfg.output_dir / "land_mask.png"
    Image.fromarray(land_mask * 255, mode="L").save(land_mask_png)

    # Save unified land polygons for territory clipping
    land_union_geom = unary_union(merged_land.geometry.tolist())
    land_poly_gdf = gpd.GeoDataFrame({"id": ["land"], "geometry": [land_union_geom]}, crs=cfg.target_crs)
    land_poly_gpkg = cfg.intermediate_dir / "land_polygons_laea.gpkg"
    land_poly_gdf.to_file(land_poly_gpkg, driver="GPKG")

    # Coastline vector export (LAEA + WGS84)
    if coast_shp is not None:
        coast_laea = clip_and_reproject_vector(gpd.read_file(coast_shp), cfg)
    else:
        coast_laea = gpd.GeoDataFrame(
            {"geometry": [land_union_geom.boundary]}, crs=cfg.target_crs
        )

    # Add minor island boundaries so coastlines include minor islands
    if minor_shp is not None and minor_count > 0:
        minor_bounds = gpd.GeoDataFrame(
            {"geometry": minor_gdf.geometry.boundary}, crs=cfg.target_crs
        )
        coast_laea = gpd.GeoDataFrame(
            pd.concat([coast_laea[["geometry"]], minor_bounds], ignore_index=True),
            crs=cfg.target_crs,
        )

    coast_laea_path = cfg.intermediate_dir / "coastline_laea.geojson"
    coast_laea.to_file(coast_laea_path, driver="GeoJSON")

    coast_wgs84 = coast_laea.to_crs(cfg.source_crs)
    coast_wgs84_path = cfg.output_dir / "coastline.geojson"
    coast_wgs84.to_file(coast_wgs84_path, driver="GeoJSON")

    land_pct = float(np.mean(land_mask) * 100.0)
    logger.info(
        "Coastline & land mask generated: %.2f%% land coverage, %d minor island features.",
        land_pct,
        minor_count,
    )
    return {
        "land_mask_tif": land_mask_tif,
        "land_mask_png": land_mask_png,
        "land_polygons_gpkg": land_poly_gpkg,
        "coastline_laea": coast_laea_path,
        "coastline_wgs84": coast_wgs84_path,
    }
