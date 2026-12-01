"""Export 16-bit Macro & Mini-Province ID Maps, SDF Sharp Borders, and Dynamic Color Palette."""

from __future__ import annotations

import json
import logging
from pathlib import Path

import geopandas as gpd
import numpy as np
import rasterio
from PIL import Image
from rasterio.features import rasterize
from scipy.ndimage import binary_dilation, distance_transform_edt, label as _label

from core.config import GeneratorConfig

logger = logging.getLogger(__name__)


def _save_rgba_id_map(id_arr: np.ndarray, land_border_mask: np.ndarray, out_paths: list[Path]) -> None:
    id_rgba = np.zeros((id_arr.shape[0], id_arr.shape[1], 4), dtype=np.uint8)
    id_rgba[..., 0] = (id_arr & 0xFF).astype(np.uint8)
    id_rgba[..., 1] = ((id_arr >> 8) & 0xFF).astype(np.uint8)
    id_rgba[..., 2] = np.where(land_border_mask, 255, 0).astype(np.uint8)
    id_rgba[..., 3] = np.where(id_arr > 0, 255, 0).astype(np.uint8)
    img = Image.fromarray(id_rgba, mode="RGBA")
    for p in out_paths:
        img.save(p)


def export_territory_id_maps(gdf: gpd.GeoDataFrame, cfg: GeneratorConfig) -> dict[str, Path]:
    """Rasterize cleaned vector territories and mini-provinces with crisp SDF border maps."""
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

    missing = land_mask & (id_arr == 0)
    if np.any(missing):
        _, nearest = distance_transform_edt(id_arr == 0, return_indices=True)
        id_arr[missing] = id_arr[nearest[0][missing], nearest[1][missing]]
    id_arr = np.where(land_mask, id_arr, np.uint16(0))

    # Guarantee every island (< 15,000 km2) has exactly one owning province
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

    # Macro-province border and coastline edges
    up = np.roll(id_arr, -1, axis=0)
    dn = np.roll(id_arr, 1, axis=0)
    lf = np.roll(id_arr, -1, axis=1)
    rt = np.roll(id_arr, 1, axis=1)

    diff_macro_border = (
        (id_arr > 0)
        & (
            ((up != id_arr) & (up > 0))
            | ((dn != id_arr) & (dn > 0))
            | ((lf != id_arr) & (lf > 0))
            | ((rt != id_arr) & (rt > 0))
        )
    )
    diff_coast = (id_arr > 0) & ((up == 0) | (dn == 0) | (lf == 0) | (rt == 0))

    land_border_thick = binary_dilation(diff_macro_border, iterations=1)
    border_img = np.zeros((cfg.grid.height, cfg.grid.width, 3), dtype=np.uint8)
    border_img[land_border_thick, 0] = 255  # R = province-to-province border (for country_select_map)
    border_img[diff_coast, 1] = 255         # G = coastline edge
    border_img[(id_arr > 0), 2] = 255       # B = land mask

    border_out = cfg.output_dir / "territory_borders.png"
    border_godot = cfg.godot_assets_dir / "territory_borders.png"
    Image.fromarray(border_img, mode="RGB").save(border_out)
    Image.fromarray(border_img, mode="RGB").save(border_godot)

    id_png_out = cfg.output_dir / "territory_id_map.png"
    id_png_godot = cfg.godot_assets_dir / "territory_id_map.png"
    _save_rgba_id_map(id_arr, land_border_thick, [id_png_out, id_png_godot])

    # Export mini-province ID map + SDF borders if subprovinces exist
    sub_tif = cfg.intermediate_dir / "subprovince_id_map.tif"
    sub_meta_path = cfg.intermediate_dir / "subprovinces_meta.json"
    sub_id_godot = cfg.godot_assets_dir / "subprovince_id_map.png"
    sub_border_godot = cfg.godot_assets_dir / "subprovince_borders.png"

    palette = np.zeros((1, 256, 4), dtype=np.uint8)
    palette[0, 0] = [0, 0, 0, 0]
    color_by_pid = {}
    for _, row in gdf.iterrows():
        nid = int(row["numeric_id"])
        hx = str(row["color_hex"]).lstrip("#")
        rgba = [int(hx[0:2], 16), int(hx[2:4], 16), int(hx[4:6], 16), 255]
        color_by_pid[row["id"]] = rgba
        if 0 < nid < 256:
            palette[0, nid] = rgba

    if sub_tif.exists() and sub_meta_path.exists():
        with rasterio.open(sub_tif) as sds:
            sub_arr = sds.read(1).astype(np.uint16)
        sub_arr = np.where(land_mask, sub_arr, np.uint16(0))

        # Populate palette for mini-province IDs (1..60) with their parent province colors
        sub_meta = json.loads(sub_meta_path.read_text(encoding="utf-8"))["subprovinces"]
        for m in sub_meta:
            snid = int(m["numeric_id"])
            if 0 < snid < 256:
                palette[0, snid] = color_by_pid.get(m["parent_province_id"], [140, 140, 140, 255])

        sup = np.roll(sub_arr, -1, axis=0)
        sdn = np.roll(sub_arr, 1, axis=0)
        slf = np.roll(sub_arr, -1, axis=1)
        srt = np.roll(sub_arr, 1, axis=1)
        diff_sub_border = (
            (sub_arr > 0)
            & (
                ((sup != sub_arr) & (sup > 0))
                | ((sdn != sub_arr) & (sdn > 0))
                | ((slf != sub_arr) & (slf > 0))
                | ((srt != sub_arr) & (srt > 0))
            )
            & (~diff_macro_border)
        )

        _save_rgba_id_map(sub_arr, diff_sub_border | diff_macro_border, [sub_id_godot])

        # Build crisp Euclidean Distance Field (SDF) normalized across 0..8.0 pixels
        # so terrain.gdshader renders razor-sharp vector-like borders at ANY zoom!
        max_dist_px = 8.0
        d_macro = np.clip(distance_transform_edt(~diff_macro_border) / max_dist_px, 0.0, 1.0)
        d_coast = np.clip(distance_transform_edt(~diff_coast) / max_dist_px, 0.0, 1.0)
        d_mini = np.clip(distance_transform_edt(~diff_sub_border) / max_dist_px, 0.0, 1.0)

        sdf_img = np.stack(
            [
                (d_macro * 255.0).astype(np.uint8),
                (d_coast * 255.0).astype(np.uint8),
                (d_mini * 255.0).astype(np.uint8),
            ],
            axis=-1,
        )
        Image.fromarray(sdf_img, mode="RGB").save(sub_border_godot)
        Image.fromarray(sdf_img, mode="RGB").save(cfg.output_dir / "subprovince_borders_sdf.png")

    pal_out = cfg.output_dir / "territory_palette.png"
    pal_godot = cfg.godot_assets_dir / "territory_palette.png"
    Image.fromarray(palette, mode="RGBA").save(pal_out)
    Image.fromarray(palette, mode="RGBA").save(pal_godot)

    # Visual political preview map
    vis = np.zeros((cfg.grid.height, cfg.grid.width, 3), dtype=np.uint8)
    vis[~land_mask] = [18, 46, 76]
    for _, row in gdf.iterrows():
        nid = int(row["numeric_id"])
        vis[id_arr == nid] = color_by_pid.get(row["id"], [140, 140, 140, 255])[:3]
    vis[land_border_thick] = [30, 24, 20]
    Image.fromarray(vis, mode="RGB").save(cfg.output_dir / "political_preview.png")

    logger.info("Exported 4K ID maps, SDF border fields, and dynamic palette.")
    return {
        "territory_id_tif": id_tif,
        "territory_id_png": id_png_godot,
        "territory_borders_png": border_godot,
        "territory_palette_png": pal_godot,
        "subprovince_id_png": sub_id_godot,
        "subprovince_borders_png": sub_border_godot,
    }
