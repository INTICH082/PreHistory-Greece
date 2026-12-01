"""Movement cost raster builder (foot, trade, military) respecting relief and sea barriers."""

from __future__ import annotations

import logging
from pathlib import Path

import geopandas as gpd
import numpy as np
import rasterio
from rasterio.features import rasterize
from scipy.ndimage import distance_transform_edt

from core.config import GeneratorConfig

logger = logging.getLogger(__name__)


def build_cost_maps(cfg: GeneratorConfig) -> dict[str, Path]:
    """Generate foot, trade, and military movement cost rasters plus sea-distance raster."""
    hm_path = cfg.output_dir / "heightmap.tif"
    lm_path = cfg.intermediate_dir / "land_mask.tif"
    slope_path = cfg.intermediate_dir / "slope_deg.tif"
    rough_path = cfg.intermediate_dir / "roughness_m.tif"
    river_path = cfg.intermediate_dir / "river_mask.tif"
    roads_path = cfg.intermediate_dir / "ancient_roads_laea.geojson"

    with rasterio.open(hm_path) as ds:
        elev = ds.read(1).astype(np.float32)
    with rasterio.open(lm_path) as ds:
        land = ds.read(1) > 0
    with rasterio.open(slope_path) as ds:
        slope_deg = ds.read(1).astype(np.float32)
    with rasterio.open(rough_path) as ds:
        rough_m = ds.read(1).astype(np.float32)
    with rasterio.open(river_path) as ds:
        river_mask = ds.read(1) > 0

    road_mask = np.zeros_like(land, dtype=bool)
    if roads_path.exists():
        roads_gdf = gpd.read_file(roads_path)
        if not roads_gdf.empty:
            shapes = [(g, 1) for g in roads_gdf.geometry if g is not None and not g.is_empty]
            if shapes:
                road_mask = (
                    rasterize(
                        shapes=shapes,
                        out_shape=(cfg.grid.height, cfg.grid.width),
                        transform=cfg.grid.transform,
                        fill=0,
                        all_touched=True,
                        dtype=np.uint8,
                    )
                    > 0
                )

    dist_to_sea_m = (distance_transform_edt(land) * cfg.grid.pixel_width_m).astype(np.float32)
    dist_sea_tif = cfg.intermediate_dir / "dist_to_sea_m.tif"
    with rasterio.open(
        dist_sea_tif,
        "w",
        driver="GTiff",
        height=cfg.grid.height,
        width=cfg.grid.width,
        count=1,
        dtype=np.float32,
        crs=cfg.target_crs,
        transform=cfg.grid.transform,
        compress="deflate",
    ) as dst:
        dst.write(dist_to_sea_m, 1)

    tg = cfg.generation_settings["territory_generation"]
    shallow_mult = float(tg.get("shallow_strait_cost_multiplier", 2.8))
    deep_mult = float(tg.get("sea_crossing_cost_multiplier", 6.5))

    s_norm = np.clip(slope_deg / 12.0, 0.0, 6.0)
    r_norm = np.clip(rough_m / 90.0, 0.0, 6.0)
    shallow_sea = (~land) & (elev > -200.0)
    deep_sea = (~land) & (elev <= -200.0)

    outputs: dict[str, Path] = {"dist_to_sea_m": dist_sea_tif}
    for profile_name, params in cfg.generation_settings["cost_profiles"].items():
        a = float(params["a_slope"])
        b = float(params["b_roughness"])
        c = float(params["c_barrier"])
        m_thresh = float(params["mountain_threshold_m"])
        m_pen = float(params["mountain_penalty"])
        riv_pen = float(params["river_cross_penalty"])

        mountain_barrier = np.clip((elev - m_thresh) / 500.0, 0.0, 3.0) * (m_pen / max(c, 1.0))
        barrier = mountain_barrier + np.where(river_mask & land, riv_pen / max(c, 1.0), 0.0)

        # C(x,y) = 1 + a*S(x,y) + b*R(x,y) + c*B(x,y)
        land_cost = 1.0 + a * s_norm + b * r_norm + c * barrier
        # Ancient roads give a gentle passability discount on land
        land_cost = np.where(road_mask & land, np.maximum(0.65, land_cost * 0.72), land_cost)

        # Separate maritime layer cost
        cost = np.where(land, land_cost, np.where(shallow_sea, shallow_mult, deep_mult)).astype(np.float32)

        out_tif = cfg.intermediate_dir / f"cost_map_{profile_name}.tif"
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
            compress="deflate",
        ) as dst:
            dst.write(cost, 1)
        outputs[profile_name] = out_tif
        logger.info(
            "Cost map '%s' built: land median=%.2f, max=%.2f",
            profile_name,
            float(np.median(cost[land])) if np.any(land) else 0.0,
            float(np.max(cost[land])) if np.any(land) else 0.0,
        )

    return outputs
