"""Export clean stylized biome relief albedo, smooth normal map, biome IDs, and water depth."""

from __future__ import annotations

import json
import logging
from pathlib import Path

import numpy as np
import rasterio
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter, label

from core.config import GeneratorConfig

logger = logging.getLogger(__name__)

# Ordered to match data/biomes.json
BIOME_IDS = [
    "coastal_plain",       # 0
    "fertile_valley",      # 1
    "mediterranean_hills", # 2
    "forested_highlands",  # 3
    "mountain_ridge",      # 4
    "island_archipelago",  # 5
]


def _hex_to_rgb(hex_str: str) -> tuple[int, int, int]:
    h = hex_str.lstrip("#")
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16))


def compute_biome_grid(cfg: GeneratorConfig) -> tuple[np.ndarray, dict[str, tuple[int, int, int]]]:
    """Classify land into 6 readable Ancient Greece gameplay biomes."""
    with rasterio.open(cfg.output_dir / "heightmap.tif") as ds:
        elev = ds.read(1).astype(np.float32)
    with rasterio.open(cfg.intermediate_dir / "land_mask.tif") as ds:
        land = ds.read(1) > 0

    gp = np.load(cfg.intermediate_dir / "gameplay_layers.npz")
    fertility = gaussian_filter(gp["fertility"], sigma=2.5)
    forest = gaussian_filter(gp["forest"], sigma=2.5)

    smooth_elev = gaussian_filter(np.where(land, np.maximum(elev, 0.0), 0.0), sigma=2.4)
    dx = cfg.grid.pixel_width_m
    gy, gx = np.gradient(smooth_elev, dx, dx)
    smooth_slope_deg = np.degrees(np.arctan(np.hypot(gx, gy)))

    dist_sea_km = distance_transform_edt(land) * (dx / 1000.0)

    # Identify islands (< 15,000 km2)
    labeled, n_comp = label(land)
    px_area_km2 = (dx / 1000.0) ** 2
    island_mask = np.zeros_like(land)
    for cid in range(1, n_comp + 1):
        comp = labeled == cid
        if float(np.sum(comp)) * px_area_km2 < 15000.0:
            island_mask |= comp

    biome_idx = np.full(elev.shape, 255, dtype=np.uint8)
    # Default hills
    biome_idx[land] = 2  # mediterranean_hills
    # Fertile valleys (low-to-mid elevation, gentle slope, fertile)
    biome_idx[land & (smooth_elev <= 320.0) & (smooth_slope_deg < 6.5) & (fertility >= 0.34)] = 1
    # Coastal plains (near sea, low elevation)
    biome_idx[land & (dist_sea_km <= 8.5) & (smooth_elev <= 160.0) & (smooth_slope_deg < 7.0)] = 0
    # Forested highlands
    biome_idx[land & (smooth_elev > 300.0) & (smooth_elev <= 1150.0) & (forest >= 0.42)] = 3
    # Mountain ridges (high elevation or steep ridges)
    biome_idx[land & ((smooth_elev > 950.0) | ((smooth_elev > 550.0) & (smooth_slope_deg >= 9.0)))] = 4
    # Island archipelago (non-mountainous areas on islands)
    biome_idx[land & island_mask & (biome_idx != 4)] = 5

    # Load colors from data/biomes.json
    biomes_path = cfg.project_root / "data" / "biomes.json"
    colors: dict[str, tuple[int, int, int]] = {
        "coastal_plain": (169, 196, 122),
        "fertile_valley": (139, 181, 99),
        "mediterranean_hills": (184, 173, 110),
        "forested_highlands": (98, 139, 86),
        "mountain_ridge": (141, 127, 110),
        "island_archipelago": (156, 194, 140),
    }
    if biomes_path.exists():
        bdata = json.loads(biomes_path.read_text(encoding="utf-8"))
        for b in bdata.get("biomes", []):
            colors[b["id"]] = _hex_to_rgb(b["color_hex"])

    np.save(cfg.intermediate_dir / "biome_grid.npy", biome_idx)
    return biome_idx, colors


def export_relief_textures(cfg: GeneratorConfig) -> dict[str, Path]:
    """Bake clean stylized biome albedo, smooth normal map, biome map, and water depth."""
    with rasterio.open(cfg.output_dir / "heightmap.tif") as ds:
        elev = ds.read(1).astype(np.float32)
    with rasterio.open(cfg.intermediate_dir / "land_mask.tif") as ds:
        land = ds.read(1) > 0

    biome_idx, biome_colors = compute_biome_grid(cfg)

    # Smooth heightmap for gentle, non-noisy normal map & soft hillshading
    dx = cfg.grid.pixel_width_m
    dy = cfg.grid.pixel_height_m
    smooth_elev = gaussian_filter(np.where(land, np.maximum(elev, 0.0), 0.0), sigma=3.4, mode="nearest")
    gy, gx = np.gradient(smooth_elev * 1.15, dy, dx)

    nx = -gx
    ny = gy
    nz = np.ones_like(nx)
    norm_len = np.sqrt(nx * nx + ny * ny + nz * nz) + 1e-6
    nx /= norm_len
    ny /= norm_len
    nz /= norm_len
    normal_rgb = np.stack(
        [
            np.clip((nx * 0.5 + 0.5) * 255.0, 0, 255),
            np.clip((ny * 0.5 + 0.5) * 255.0, 0, 255),
            np.clip((nz * 0.5 + 0.5) * 255.0, 0, 255),
        ],
        axis=-1,
    ).astype(np.uint8)
    normal_path = cfg.godot_assets_dir / "normal_map.png"
    Image.fromarray(normal_rgb, mode="RGB").save(normal_path)

    # Stylized, clean biome palette with subtle smooth hillshade (easy to read when zoomed in!)
    base_rgb = np.zeros((cfg.grid.height, cfg.grid.width, 3), dtype=np.float32)
    base_rgb[~land] = np.array([28, 72, 110], dtype=np.float32)
    for idx, bid in enumerate(BIOME_IDS):
        base_rgb[biome_idx == idx] = np.array(biome_colors[bid], dtype=np.float32)

    # Smooth RGB transitions slightly across biome boundaries for painterly strategy look
    for ch in range(3):
        channel_land = np.where(land, base_rgb[..., ch], 145.0)
        smoothed_ch = gaussian_filter(channel_land, sigma=1.6, mode="nearest")
        base_rgb[..., ch] = np.where(land, smoothed_ch, base_rgb[..., ch])

    # Gentle hillshade factor [0.86 .. 1.08] so relief stays subtle and clean
    light_dir = np.array([-0.55, 0.55, 0.63], dtype=np.float32)
    light_dir /= np.linalg.norm(light_dir)
    shade = np.clip(nx * light_dir[0] + ny * light_dir[1] + nz * light_dir[2], 0.0, 1.0)
    hillshade = 0.86 + 0.22 * shade
    # Bleed nearest land colors across sea boundary so linear mipmap filtering never leaks dark blue onto coasts
    if np.any(land):
        _, nearest_land_idx = distance_transform_edt(~land, return_indices=True)
        albedo_land = np.where(land[..., None], base_rgb * hillshade[..., None], base_rgb)
        albedo = albedo_land[nearest_land_idx[0], nearest_land_idx[1]]
    else:
        albedo = np.where(land[..., None], base_rgb * hillshade[..., None], base_rgb)

    albedo_path = cfg.godot_assets_dir / "albedo_relief.png"
    Image.fromarray(np.clip(albedo, 0, 255).astype(np.uint8), mode="RGB").save(albedo_path)

    # Export clean biome map preview too
    biome_path = cfg.godot_assets_dir / "biome_map.png"
    Image.fromarray(np.clip(base_rgb, 0, 255).astype(np.uint8), mode="RGB").save(biome_path)

    # Smooth bathymetry depth texture (legacy 8-bit preview + minimap)
    depth_raw = np.where(land, 0.0, np.clip((-elev) / 2800.0, 0.0, 1.0)).astype(np.float32)
    depth_smooth = gaussian_filter(depth_raw, sigma=6.5, mode="nearest")
    depth_smooth = np.where(land, 0.0, depth_smooth)
    depth_path = cfg.godot_assets_dir / "water_depth.png"
    Image.fromarray((np.clip(depth_smooth, 0.0, 1.0) * 255.0).astype(np.uint8), mode="L").save(depth_path)

    # High-precision water_data.png (R: sqrt bathymetry, G: smooth shore distance shelf, B: subpixel coast SDF)
    water_data_path = export_water_and_detail_textures(
        elev=elev,
        land=land,
        godot_assets_dir=cfg.godot_assets_dir,
        textures_dir=cfg.project_root / "assets" / "textures" / "map",
    )

    logger.info("Stylized biome relief & smooth normal textures exported to %s", cfg.godot_assets_dir)
    return {
        "normal_map": normal_path,
        "albedo_relief": albedo_path,
        "biome_map": biome_path,
        "water_depth": depth_path,
        "water_data": water_data_path,
    }


def _periodic_fbm(size: int, base_freqs: list[tuple[int, float]], seed: int) -> np.ndarray:
    """Generate a seamless tileable 2D FBM array in [0, 1] using periodic Fourier synthesis."""
    rng = np.random.default_rng(seed)
    acc = np.zeros((size, size), dtype=np.float32)
    y = np.linspace(0.0, 2.0 * np.pi, size, endpoint=False, dtype=np.float32)[:, None]
    x = np.linspace(0.0, 2.0 * np.pi, size, endpoint=False, dtype=np.float32)[None, :]
    for freq, amp in base_freqs:
        layer = np.zeros((size, size), dtype=np.float32)
        for _ in range(4):
            ang = rng.uniform(0.0, 2.0 * np.pi)
            kx = max(1, int(round(np.cos(ang) * freq)))
            ky = max(1, int(round(np.sin(ang) * freq)))
            if rng.random() < 0.5:
                kx = -kx
            phase = rng.uniform(0.0, 2.0 * np.pi)
            layer += np.sin(kx * x + ky * y + phase)
        acc += (layer / 4.0) * amp
    mn, mx = float(acc.min()), float(acc.max())
    return (acc - mn) / max(mx - mn, 1e-6)


def _height_to_normal_rgb(h: np.ndarray, strength: float = 3.5) -> np.ndarray:
    """Convert tileable heightfield [0,1] into tangent-space normal RGB uint8."""
    gx = (np.roll(h, -1, axis=1) - np.roll(h, 1, axis=1)) * 0.5 * strength
    gy = (np.roll(h, -1, axis=0) - np.roll(h, 1, axis=0)) * 0.5 * strength
    nx = -gx
    ny = -gy
    nz = np.ones_like(nx)
    inv_len = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz + 1e-6)
    return np.stack([
        np.clip((nx * inv_len * 0.5 + 0.5) * 255.0, 0, 255),
        np.clip((ny * inv_len * 0.5 + 0.5) * 255.0, 0, 255),
        np.clip((nz * inv_len * 0.5 + 0.5) * 255.0, 0, 255),
    ], axis=-1).astype(np.uint8)


def export_water_and_detail_textures(
    elev: np.ndarray,
    land: np.ndarray,
    godot_assets_dir: Path,
    textures_dir: Path,
) -> Path:
    """Build smooth water_data.png (4K) and seamless tileable water/terrain/fog textures."""
    textures_dir.mkdir(parents=True, exist_ok=True)

    dist_sea = distance_transform_edt(~land).astype(np.float32)
    dist_land = distance_transform_edt(land).astype(np.float32)
    signed_dist = np.where(
        land,
        np.maximum(dist_land - 0.5, 0.25),
        -np.maximum(dist_sea - 0.5, 0.25),
    )
    signed_smooth = gaussian_filter(signed_dist, sigma=0.75, mode="nearest")
    coast_sdf = np.clip(0.5 + signed_smooth / 48.0, 0.0, 1.0)

    depth_raw = np.where(land, 0.0, np.clip((-elev) / 3200.0, 0.0, 1.0)).astype(np.float32)
    depth_smooth = gaussian_filter(depth_raw, sigma=8.5, mode="nearest")
    depth_smooth = np.where(land, 0.0, depth_smooth)
    depth_sqrt = np.sqrt(np.clip(depth_smooth, 0.0, 1.0))

    shore_shelf = np.where(land, 0.0, 1.0 - np.exp(-dist_sea / 32.0))
    shore_shelf = gaussian_filter(shore_shelf, sigma=2.0, mode="nearest")

    water_data = np.stack([
        np.clip(depth_sqrt * 255.0, 0, 255),
        np.clip(shore_shelf * 255.0, 0, 255),
        np.clip(coast_sdf * 255.0, 0, 255),
        np.full_like(coast_sdf, 255.0),
    ], axis=-1).astype(np.uint8)
    water_data_path = godot_assets_dir / "water_data.png"
    Image.fromarray(water_data, mode="RGBA").save(water_data_path)

    # Seamless 512x512 water normal maps (faster generation, ultra-smooth when tiled + bilinear filtered)
    h_a = _periodic_fbm(512, [(2, 0.45), (4, 0.30), (8, 0.16), (16, 0.09)], seed=101)
    h_b = _periodic_fbm(512, [(3, 0.42), (6, 0.30), (11, 0.18), (21, 0.10)], seed=202)
    Image.fromarray(_height_to_normal_rgb(h_a, strength=4.2), mode="RGB").save(textures_dir / "water_normal_a.png")
    Image.fromarray(_height_to_normal_rgb(h_b, strength=3.6), mode="RGB").save(textures_dir / "water_normal_b.png")

    foam = _periodic_fbm(512, [(3, 0.35), (7, 0.32), (14, 0.21), (26, 0.12)], seed=303)
    foam = np.clip((foam - 0.30) / 0.55, 0.0, 1.0)
    Image.fromarray((foam * 255.0).astype(np.uint8), mode="L").save(textures_dir / "water_foam.png")

    det = _periodic_fbm(512, [(4, 0.34), (9, 0.28), (19, 0.22), (38, 0.16)], seed=404)
    det_n = _height_to_normal_rgb(det, strength=2.6)
    det_rgba = np.dstack([det_n[..., 0], det_n[..., 1], det_n[..., 2], (det * 255.0).astype(np.uint8)])
    Image.fromarray(det_rgba, mode="RGBA").save(textures_dir / "terrain_detail.png")

    fog_r = _periodic_fbm(512, [(1, 0.46), (2, 0.28), (4, 0.16), (8, 0.10)], seed=505)
    fog_g = _periodic_fbm(512, [(2, 0.44), (3, 0.28), (6, 0.18), (11, 0.10)], seed=606)
    fog_b = _periodic_fbm(512, [(1, 0.40), (3, 0.30), (7, 0.18), (13, 0.12)], seed=707)
    fog_rgb = np.stack([
        np.clip(fog_r * 255.0, 0, 255),
        np.clip(fog_g * 255.0, 0, 255),
        np.clip(fog_b * 255.0, 0, 255),
    ], axis=-1).astype(np.uint8)
    Image.fromarray(fog_rgb, mode="RGB").save(textures_dir / "fog_clouds.png")

    return water_data_path
