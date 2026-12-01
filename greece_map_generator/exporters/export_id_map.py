"""Export authoritative 16-bit Territory ID Map, Border Mask, and Dynamic Color Palette."""

from __future__ import annotations

import logging
from pathlib import Path

import geopandas as gpd
import numpy as np
import rasterio
from PIL import Image
from rasterio.features import rasterize
from scipy.ndimage import binary_dilation

from core.config import GeneratorConfig

logger = logging.getLogger(__name__)


def export_territory_id_maps(gdf: gpd.GeoDataFrame, cfg: GeneratorConfig) -> dict[str, Path]:
    """Rasterize cleaned vector territories to 16-bit Territory ID Map, borders, and palette."""
    with rasterio.open(cfg.intermediate_dir / "land_mask.tif") as ds:
        land_mask = ds.read(1) > 0

    shapes = [
        (row["geometry"], int(row["numeric_id"]))
        for _, row in gdf.iterrows()
        if row["geometry"] is not None and not row["geometry"].is_empty
    ]
    id_arr = rasterize(
        shapes=shapes,
        out_shape=(cfg.grid.height, cfg.grid.width),
        transform=cfg.grid.transform,
        fill=0,
        all_touched=False,
        dtype=np.uint16,
    )

    # Ensure every land pixel gets the nearest polygon's ID if rasterize missed thin coastal edge
    missing = land_mask & (id_arr == 0)
    if np.any(missing):
        from scipy.ndimage import distance_transform_edt

        _, nearest = distance_transform_edt(id_arr == 0, return_indices=True)
        id_arr[missing] = id_arr[nearest[0][missing], nearest[1][missing]]
    id_arr = np.where(land_mask, id_arr, np.uint16(0))

    # Guarantee every island (< 15,000 km2) has exactly one owning province in the final ID map
    from scipy.ndimage import label as _label

    labeled_islands, n_islands = _label(land_mask)
    px_area_km2 = (cfg.grid.pixel_width_m / 1000.0) * (cfg.grid.pixel_height_m / 1000.0)
    for isl_id in range(1, n_islands + 1):
        mask = labeled_islands == isl_id
        if float(np.sum(mask)) * px_area_km2 < 15000.0:
            vals, counts = np.unique(id_arr[mask], return_counts=True)
            nonzero = vals > 0
            if np.any(nonzero):
                dom = vals[nonzero][np.argmax(counts[nonzero])]
                id_arr[mask] = dom

    # Save authoritative GeoTIFF ID map
    id_tif = cfg.output_dir / "territory_id_map.tif"
    with rasterio.open(
        id_tif,
        "w",
        driver="GTiff",
        height=cfg.grid.height,
        width=cfg.grid.width,
        count=1,
        dtype=np.uint16,
        crs=cfg.target_crs,
        transform=cfg.grid.transform,
        compress="deflate",
    ) as dst:
        dst.write(id_arr, 1)

    # Compute crisp internal province borders + coastal edges
    up = np.roll(id_arr, -1, axis=0)
    dn = np.roll(id_arr, 1, axis=0)
    lf = np.roll(id_arr, -1, axis=1)
    rt = np.roll(id_arr, 1, axis=1)

    diff_land_border = (
        (id_arr > 0)
        & (
            ((up != id_arr) & (up > 0))
            | ((dn != id_arr) & (dn > 0))
            | ((lf != id_arr) & (lf > 0))
            | ((rt != id_arr) & (rt > 0))
        )
    )
    diff_coast = (id_arr > 0) & ((up == 0) | (dn == 0) | (lf == 0) | (rt == 0))

    land_border_thick = binary_dilation(diff_land_border, iterations=1)
    border_img = np.zeros((cfg.grid.height, cfg.grid.width, 3), dtype=np.uint8)
    border_img[land_border_thick, 0] = 255  # R = province-to-province border
    border_img[diff_coast, 1] = 255        # G = coastline edge
    border_img[(id_arr > 0), 2] = 255      # B = land mask

    border_out = cfg.output_dir / "territory_borders.png"
    border_godot = cfg.godot_assets_dir / "territory_borders.png"
    Image.fromarray(border_img, mode="RGB").save(border_out)
    Image.fromarray(border_img, mode="RGB").save(border_godot)

    # Encode 16-bit ID in RGBA PNG: R = low byte, G = high byte, B = internal border, A = 255 if land
    id_rgba = np.zeros((cfg.grid.height, cfg.grid.width, 4), dtype=np.uint8)
    id_rgba[..., 0] = (id_arr & 0xFF).astype(np.uint8)
    id_rgba[..., 1] = ((id_arr >> 8) & 0xFF).astype(np.uint8)
    id_rgba[..., 2] = np.where(land_border_thick, 255, 0).astype(np.uint8)
    id_rgba[..., 3] = np.where(id_arr > 0, 255, 0).astype(np.uint8)

    id_png_out = cfg.output_dir / "territory_id_map.png"
    id_png_godot = cfg.godot_assets_dir / "territory_id_map.png"
    Image.fromarray(id_rgba, mode="RGBA").save(id_png_out)
    Image.fromarray(id_rgba, mode="RGBA").save(id_png_godot)

    # 256x1 RGBA Territory Color Palette lookup texture
    palette = np.zeros((1, 256, 4), dtype=np.uint8)
    palette[0, 0] = [0, 0, 0, 0]
    for _, row in gdf.iterrows():
        nid = int(row["numeric_id"])
        hx = str(row["color_hex"]).lstrip("#")
        if 0 < nid < 256:
            palette[0, nid] = [int(hx[0:2], 16), int(hx[2:4], 16), int(hx[4:6], 16), 255]

    pal_out = cfg.output_dir / "territory_palette.png"
    pal_godot = cfg.godot_assets_dir / "territory_palette.png"
    Image.fromarray(palette, mode="RGBA").save(pal_out)
    Image.fromarray(palette, mode="RGBA").save(pal_godot)

    # Visual political preview map
    vis = np.zeros((cfg.grid.height, cfg.grid.width, 3), dtype=np.uint8)
    vis[~land_mask] = [18, 46, 76]
    for _, row in gdf.iterrows():
        nid = int(row["numeric_id"])
        vis[id_arr == nid] = palette[0, nid, :3]
    vis[land_border_thick] = [30, 24, 20]
    Image.fromarray(vis, mode="RGB").save(cfg.output_dir / "political_preview.png")

    logger.info("Exported 16-bit Territory ID Map, borders, and dynamic palette.")
    return {
        "territory_id_tif": id_tif,
        "territory_id_png": id_png_godot,
        "territory_borders_png": border_godot,
        "territory_palette_png": pal_godot,
    }
