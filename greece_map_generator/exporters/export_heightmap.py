"""Export merged heightmap into .png, .raw (float32), and smoothed 2.5D Godot mesh heightmap."""

from __future__ import annotations

import logging
from pathlib import Path

import numpy as np
import rasterio
from PIL import Image
from scipy.ndimage import gaussian_filter

from core.config import GeneratorConfig

logger = logging.getLogger(__name__)


def export_heightmaps(cfg: GeneratorConfig) -> dict[str, Path]:
    """Export scientific heightmap.png/.raw plus clean smoothed 2.5D heightmap_f32.raw for Godot."""
    hm_tif = cfg.output_dir / "heightmap.tif"
    lm_tif = cfg.intermediate_dir / "land_mask.tif"
    with rasterio.open(hm_tif) as ds:
        elev = ds.read(1).astype(np.float32)
    with rasterio.open(lm_tif) as ds:
        land = ds.read(1) > 0

    # Save raw scientific float32 meters in output/
    raw_out = cfg.output_dir / "heightmap.raw"
    raw_out.write_bytes(elev.astype("<f4").tobytes())

    # For 2.5D Godot mesh: smooth high-frequency 1-pixel DEM noise so zoomed-in terrain stays
    # clean and readable while preserving real mountain ranges vs plains and sea level.
    land_elev = np.where(land, np.maximum(elev, 0.0), 0.0).astype(np.float32)
    smooth_land = gaussian_filter(land_elev, sigma=2.4, mode="nearest")
    # Compress extreme alpine spikes gently so lower hills & valleys remain distinct without towering cliffs
    visual_elev = np.where(land, np.power(np.maximum(smooth_land, 1.0), 0.88) * 1.6, -2.0).astype(np.float32)

    raw_godot = cfg.godot_assets_dir / "heightmap_f32.raw"
    raw_godot.write_bytes(visual_elev.astype("<f4").tobytes())

    # 16-bit grayscale PNG normalized across [min_elev, max_elev] for tools/inspection
    elev_min = float(np.min(elev))
    elev_max = float(np.max(elev))
    span = max(elev_max - elev_min, 1.0)
    norm_u16 = np.clip(((elev - elev_min) / span) * 65535.0, 0, 65535).astype(np.uint16)
    hm_png = cfg.output_dir / "heightmap.png"
    Image.fromarray(norm_u16).save(hm_png)

    lm_src = cfg.output_dir / "land_mask.png"
    if lm_src.exists():
        (cfg.godot_assets_dir / "land_mask.png").write_bytes(lm_src.read_bytes())
    tc_src = cfg.output_dir / "terrain_classification.png"
    if tc_src.exists():
        (cfg.godot_assets_dir / "terrain_classification.png").write_bytes(tc_src.read_bytes())

    logger.info(
        "Heightmap exported: shape=%s, raw=[%.1fm..%.1fm], visual_max=%.1fm",
        elev.shape,
        elev_min,
        elev_max,
        float(np.max(visual_elev)),
    )
    return {
        "heightmap_raw": raw_out,
        "heightmap_godot_raw": raw_godot,
        "heightmap_png": hm_png,
        "elev_min_m": elev_min,
        "elev_max_m": elev_max,
    }
