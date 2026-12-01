"""Slope, terrain roughness, terrain classification, and procedural gameplay attributes."""

from __future__ import annotations

import logging
from pathlib import Path
from typing import Any

import numpy as np
import rasterio
from PIL import Image
from scipy.ndimage import distance_transform_edt, uniform_filter

from core.config import GeneratorConfig

logger = logging.getLogger(__name__)

# Terrain class IDs and RGB preview colors
TERRAIN_CLASSES = {
    0: ("deep_sea", (14, 42, 71)),
    1: ("shallow_sea", (34, 96, 145)),
    2: ("coastal_plain", (169, 196, 122)),
    3: ("plain", (134, 174, 96)),
    4: ("hills", (171, 152, 98)),
    5: ("mountains", (130, 107, 83)),
    6: ("high_peaks", (215, 212, 206)),
}


def compute_terrain_analysis(cfg: GeneratorConfig) -> dict[str, Any]:
    """Compute slope, ruggedness, terrain classification, and gameplay suitability rasters."""
    hm_path = cfg.output_dir / "heightmap.tif"
    lm_path = cfg.intermediate_dir / "land_mask.tif"
    rm_path = cfg.intermediate_dir / "river_mask.tif"
    with rasterio.open(hm_path) as ds:
        elev = ds.read(1).astype(np.float32)
    with rasterio.open(lm_path) as ds:
        land = ds.read(1) > 0
    river_mask = np.zeros_like(land)
    if rm_path.exists():
        with rasterio.open(rm_path) as ds:
            river_mask = ds.read(1) > 0

    dx = cfg.grid.pixel_width_m
    dy = cfg.grid.pixel_height_m
    grad_y, grad_x = np.gradient(elev, dy, dx)
    slope_tan = np.hypot(grad_x, grad_y)
    slope_deg = np.degrees(np.arctan(slope_tan)).astype(np.float32)

    # Terrain Ruggedness Index / local elevation std-dev over 5x5 window
    mean_local = uniform_filter(elev, size=5, mode="nearest")
    sq_local = uniform_filter(elev * elev, size=5, mode="nearest")
    roughness_m = np.sqrt(np.maximum(sq_local - mean_local * mean_local, 0.0)).astype(np.float32)

    tc = cfg.terrain_settings["terrain_classification"]
    classes = np.zeros(elev.shape, dtype=np.uint8)
    classes[~land & (elev <= float(tc["deep_sea_max_m"]))] = 0
    classes[~land & (elev > float(tc["deep_sea_max_m"]))] = 1

    classes[land & (elev <= float(tc["coastal_plain_max_m"]))] = 2
    classes[
        land & (elev > float(tc["coastal_plain_max_m"])) & (elev <= float(tc["plain_max_m"]))
    ] = 3
    classes[
        land
        & ((elev > float(tc["plain_max_m"])) | (slope_deg >= float(tc["slope_hills_deg"])))
        & (elev <= float(tc["hills_max_m"]))
    ] = 4
    classes[
        land
        & ((elev > float(tc["hills_max_m"])) | (slope_deg >= float(tc["slope_mountains_deg"])))
        & (elev <= float(tc["mountains_max_m"]))
    ] = 5
    classes[land & (elev > float(tc["mountains_max_m"]))] = 6

    # Save classification RGB preview & GeoTIFF
    class_tif = cfg.intermediate_dir / "terrain_class.tif"
    slope_tif = cfg.intermediate_dir / "slope_deg.tif"
    rough_tif = cfg.intermediate_dir / "roughness_m.tif"
    for path, arr, dtype in (
        (class_tif, classes, np.uint8),
        (slope_tif, slope_deg, np.float32),
        (rough_tif, roughness_m, np.float32),
    ):
        with rasterio.open(
            path,
            "w",
            driver="GTiff",
            height=cfg.grid.height,
            width=cfg.grid.width,
            count=1,
            dtype=dtype,
            crs=cfg.target_crs,
            transform=cfg.grid.transform,
            compress="deflate",
        ) as dst:
            dst.write(arr, 1)

    rgb = np.zeros((cfg.grid.height, cfg.grid.width, 3), dtype=np.uint8)
    for cid, (_, col) in TERRAIN_CLASSES.items():
        rgb[classes == cid] = col
    class_png = cfg.output_dir / "terrain_classification.png"
    Image.fromarray(rgb, mode="RGB").save(class_png)

    # Procedural gameplay layers (F = w1*S + w2*W + w3*T - w4*L)
    gw = cfg.terrain_settings["gameplay_weights"]
    fw = gw["fertility"]

    dist_river_px = distance_transform_edt(~river_mask)
    dist_river_km = dist_river_px * (dx / 1000.0)
    dist_sea_px = distance_transform_edt(land)
    dist_sea_km = dist_sea_px * (dx / 1000.0)

    water_avail = np.clip(np.exp(-dist_river_km / 18.0) + 0.35 * np.exp(-dist_sea_km / 10.0), 0.0, 1.0)
    soil_quality = np.clip(1.0 - (elev / 1200.0) - 0.5 * (roughness_m / 180.0), 0.05, 1.0)
    climate_suit = np.clip(1.0 - np.maximum(elev - 350.0, 0.0) / 1800.0, 0.1, 1.0)
    slope_limit = np.clip(slope_deg / 25.0, 0.0, 1.0)

    fertility = np.clip(
        float(fw["w_soil"]) * soil_quality
        + float(fw["w_water"]) * water_avail
        + float(fw["w_climate"]) * climate_suit
        - float(fw["w_slope_penalty"]) * slope_limit,
        0.0,
        1.0,
    ) * land

    opt_f = float(gw["forest"]["optimal_elevation_m"])
    sig_f = float(gw["forest"]["elevation_sigma_m"])
    forest = (
        np.exp(-0.5 * ((elev - opt_f) / sig_f) ** 2)
        * (0.7 + float(gw["forest"]["water_bonus"]) * water_avail)
        * land
    )
    forest = np.clip(forest, 0.0, 1.0)

    pasture = np.clip(
        (1.0 - np.abs(elev - float(gw["pasture"]["optimal_elevation_m"])) / 900.0)
        * (1.0 - slope_deg / float(gw["pasture"]["slope_tolerance_deg"])),
        0.0,
        1.0,
    ) * land

    passability = np.clip(
        1.0 - float(gw["passability"]["slope_weight"]) * slope_deg - float(gw["passability"]["elevation_weight"]) * np.maximum(elev, 0.0),
        0.05,
        1.0,
    ) * land

    gameplay_npz = cfg.intermediate_dir / "gameplay_layers.npz"
    np.savez_compressed(
        gameplay_npz,
        fertility=fertility.astype(np.float32),
        forest=forest.astype(np.float32),
        pasture=pasture.astype(np.float32),
        passability=passability.astype(np.float32),
        water_availability=water_avail.astype(np.float32),
    )

    logger.info(
        "Terrain analysis done: max slope=%.1f deg, mean land fertility=%.2f",
        float(np.max(slope_deg[land])) if np.any(land) else 0.0,
        float(np.mean(fertility[land])) if np.any(land) else 0.0,
    )
    return {
        "terrain_class_tif": class_tif,
        "terrain_classification_png": class_png,
        "slope_tif": slope_tif,
        "roughness_tif": rough_tif,
        "gameplay_npz": gameplay_npz,
    }
