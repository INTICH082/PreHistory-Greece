"""Weighted Cost Voronoi + Multi-Source Dijkstra territory generator for the 15 provinces."""

from __future__ import annotations

import logging
from pathlib import Path
from typing import Any

import numpy as np
import rasterio
from PIL import Image
from scipy.ndimage import distance_transform_edt, label, zoom
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import dijkstra

from core.config import GeneratorConfig

logger = logging.getLogger(__name__)


def _build_grid_graph(cost_grid: np.ndarray, pixel_m: float) -> csr_matrix:
    """Build 8-connected directed/symmetric weighted sparse graph from 2D cost raster."""
    h, w = cost_grid.shape
    n = h * w
    rows_list: list[np.ndarray] = []
    cols_list: list[np.ndarray] = []
    weights_list: list[np.ndarray] = []

    idx = np.arange(n, dtype=np.int32).reshape(h, w)
    sqrt2 = np.float32(1.4142135)

    # 4 cardinal + 4 diagonal neighbor offsets (store symmetric edges cleanly)
    offsets = [
        (0, 1, np.float32(1.0)),
        (1, 0, np.float32(1.0)),
        (1, 1, sqrt2),
        (1, -1, sqrt2),
    ]
    for dr, dc, dist_mult in offsets:
        r0 = max(0, -dr)
        r1 = h - max(0, dr)
        c0 = max(0, -dc)
        c1 = w - max(0, dc)

        u = idx[r0:r1, c0:c1].ravel()
        v = idx[r0 + dr : r1 + dr, c0 + dc : c1 + dc].ravel()
        cu = cost_grid[r0:r1, c0:c1].ravel()
        cv = cost_grid[r0 + dr : r1 + dr, c0 + dc : c1 + dc].ravel()
        w_uv = (0.5 * (cu + cv) * dist_mult * (pixel_m / 1000.0)).astype(np.float32)

        rows_list.extend([u, v])
        cols_list.extend([v, u])
        weights_list.extend([w_uv, w_uv])

    all_rows = np.concatenate(rows_list)
    all_cols = np.concatenate(cols_list)
    all_weights = np.concatenate(weights_list)
    return csr_matrix((all_weights, (all_rows, all_cols)), shape=(n, n))


def _snap_to_nearest_land(row: int, col: int, land_mask: np.ndarray, max_radius: int = 12) -> tuple[int, int]:
    h, w = land_mask.shape
    row = int(np.clip(row, 0, h - 1))
    col = int(np.clip(col, 0, w - 1))
    if land_mask[row, col]:
        return row, col
    best_r, best_c = row, col
    best_d2 = 1e9
    for dr in range(-max_radius, max_radius + 1):
        rr = row + dr
        if rr < 0 or rr >= h:
            continue
        for dc in range(-max_radius, max_radius + 1):
            cc = col + dc
            if cc < 0 or cc >= w:
                continue
            if land_mask[rr, cc]:
                d2 = dr * dr + dc * dc
                if d2 < best_d2:
                    best_d2 = d2
                    best_r, best_c = rr, cc
    return best_r, best_c


def generate_weighted_voronoi_territories(
    cfg: GeneratorConfig,
    profile: str | None = None,
    dijkstra_size: int = 1024,
) -> dict[str, Any]:
    """Run Weighted Cost Voronoi + Multi-Source Dijkstra across all 15 provinces."""
    tg = cfg.generation_settings["territory_generation"]
    profile = profile or tg.get("default_cost_profile", "foot")

    cost_tif = cfg.intermediate_dir / f"cost_map_{profile}.tif"
    lm_tif = cfg.intermediate_dir / "land_mask.tif"
    dist_sea_tif = cfg.intermediate_dir / "dist_to_sea_m.tif"

    with rasterio.open(cost_tif) as ds:
        cost_full = ds.read(1).astype(np.float32)
    with rasterio.open(lm_tif) as ds:
        land_full = ds.read(1) > 0
    with rasterio.open(dist_sea_tif) as ds:
        dist_sea_full = ds.read(1).astype(np.float32)

    # Downsample cleanly to dijkstra_size x dijkstra_size for fast exact sparse Dijkstra
    scale = dijkstra_size / float(cfg.grid.width)
    cost_ds = zoom(cost_full, scale, order=1)
    land_ds = zoom(land_full.astype(np.float32), scale, order=0) > 0.5
    dist_sea_ds = zoom(dist_sea_full, scale, order=1)
    pixel_m_ds = cfg.grid.pixel_width_m / scale

    logger.info("Building %dx%d sparse cost graph (%.1f m/px) ...", dijkstra_size, dijkstra_size, pixel_m_ds)
    base_graph = _build_grid_graph(cost_ds, pixel_m_ds)

    provinces = cfg.get_merged_provinces()
    num_prov = len(provinces)
    cost_surfaces = np.full((num_prov, dijkstra_size, dijkstra_size), np.inf, dtype=np.float32)

    coastal_buf_m = float(tg.get("landlocked_coastal_buffer_m", 7500.0))

    for idx_p, prov in enumerate(provinces):
        # Build seed indices (capital + regional sub-seeds)
        seed_coords = []
        cap = prov["capital_coords"]
        seed_coords.append((float(cap["lat"]), float(cap["lon"]), 1.0))
        for ss in prov.get("sub_seeds", []):
            seed_coords.append((float(ss["lat"]), float(ss["lon"]), float(ss.get("weight", 0.85))))

        # Group seeds by weight tier or run single multi-source pass per province with weighted offset
        # Here we run csgraph.dijkstra for capital + high-weight subseeds in one pass,
        # and adjust gently for sub-seed weights when there are multiple.
        seed_nodes: list[int] = []
        for lat, lon, _w in seed_coords:
            x, y = cfg.wgs84_to_laea(lon, lat)
            c_full, r_full = cfg.grid.laea_to_pixel(x, y)
            r_ds = int(round(r_full * scale))
            c_ds = int(round(c_full * scale))
            r_ds, c_ds = _snap_to_nearest_land(r_ds, c_ds, land_ds)
            seed_nodes.append(r_ds * dijkstra_size + c_ds)

        dist_flat = dijkstra(
            csgraph=base_graph,
            directed=False,
            indices=seed_nodes,
            min_only=True,
        )
        dist_2d = dist_flat.reshape(dijkstra_size, dijkstra_size).astype(np.float32)

        # Apply importance & expansion weight
        exp_w = max(0.3, float(prov.get("expansion_weight", 1.0)))
        weighted_dist = dist_2d / exp_w

        # Enforce landlocked constraint for Sparta (is_coastal: false in data/provinces.json)
        if tg.get("respect_coastal_flag", True) and prov.get("force_landlocked", False):
            near_sea = dist_sea_ds < coastal_buf_m
            weighted_dist = np.where(near_sea, weighted_dist + 1e6, weighted_dist)

        cost_surfaces[idx_p] = weighted_dist
        logger.debug("Dijkstra completed for %s (%d seeds)", prov["id"], len(seed_nodes))

    # Assign each cell to minimum weighted cost province
    best_idx = np.argmin(cost_surfaces, axis=0)
    numeric_ids = np.array([int(p["numeric_id"]) for p in provinces], dtype=np.uint16)
    owner_ds = np.where(land_ds, numeric_ids[best_idx], np.uint16(0))

    # Build map of canonical city/capital anchors per island so major islands (e.g. Euboea, Crete,
    # Lesbos, Chios, Samos, Corfu, Rhodes) NEVER split across multiple countries!
    seed_points_ds: list[tuple[int, int, int]] = []
    for prov in provinces:
        nid = int(prov["numeric_id"])
        cap = prov["capital_coords"]
        x, y = cfg.wgs84_to_laea(float(cap["lon"]), float(cap["lat"]))
        c_full, r_full = cfg.grid.laea_to_pixel(x, y)
        r_s, c_s = _snap_to_nearest_land(int(round(r_full * scale)), int(round(c_full * scale)), land_ds)
        seed_points_ds.append((r_s, c_s, nid))
        for ss in prov.get("sub_seeds", []):
            sx, sy = cfg.wgs84_to_laea(float(ss["lon"]), float(ss["lat"]))
            sc_f, sr_f = cfg.grid.laea_to_pixel(sx, sy)
            sr_s, sc_s = _snap_to_nearest_land(int(round(sr_f * scale)), int(round(sc_f * scale)), land_ds)
            seed_points_ds.append((sr_s, sc_s, nid))

    # Every connected landmass smaller than 15,000 km^2 (every Greek/Aegean/Ionian island!)
    # must be controlled by exactly ONE country (no island split between 2-3 countries).
    labeled_islands, n_islands = label(land_ds)
    px_area_km2 = (pixel_m_ds / 1000.0) ** 2
    for isl_id in range(1, n_islands + 1):
        mask = labeled_islands == isl_id
        area_km2 = float(np.sum(mask)) * px_area_km2
        if area_km2 < 15000.0:
            # Prefer explicit province seed if present on this island
            anchor_votes: dict[int, int] = {}
            for r_s, c_s, nid in seed_points_ds:
                if labeled_islands[r_s, c_s] == isl_id:
                    anchor_votes[nid] = anchor_votes.get(nid, 0) + 1
            if anchor_votes:
                dom = max(anchor_votes.keys(), key=lambda k: anchor_votes[k])
                owner_ds[mask] = np.uint16(dom)
            else:
                vals, counts = np.unique(owner_ds[mask], return_counts=True)
                nonzero = vals > 0
                if np.any(nonzero):
                    dom = vals[nonzero][np.argmax(counts[nonzero])]
                    owner_ds[mask] = dom

    # Upsample to canonical full grid (2048x2048) and snap strictly to full-res land_mask
    owner_up = zoom(owner_ds.astype(np.int32), 1.0 / scale, order=0).astype(np.uint16)
    if owner_up.shape != land_full.shape:
        owner_up = owner_up[: land_full.shape[0], : land_full.shape[1]]

    # Fill any edge pixels that are land in full-res but sea in coarse grid using nearest assigned land pixel
    missing_land = land_full & (owner_up == 0)
    if np.any(missing_land):
        _, nearest_indices = distance_transform_edt(owner_up == 0, return_indices=True)
        owner_up[missing_land] = owner_up[
            nearest_indices[0][missing_land], nearest_indices[1][missing_land]
        ]

    owner_full = np.where(land_full, owner_up, np.uint16(0))

    raw_id_tif = cfg.intermediate_dir / "territory_id_raw.tif"
    with rasterio.open(
        raw_id_tif,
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
        dst.write(owner_full, 1)

    # Save quick RGB preview of raw territories
    palette = {0: (16, 38, 62)}
    for p in provinces:
        hx = p["color_hex"].lstrip("#")
        palette[int(p["numeric_id"])] = (int(hx[0:2], 16), int(hx[2:4], 16), int(hx[4:6], 16))
    rgb = np.zeros((cfg.grid.height, cfg.grid.width, 3), dtype=np.uint8)
    for nid, col in palette.items():
        rgb[owner_full == nid] = col
    Image.fromarray(rgb, mode="RGB").save(cfg.intermediate_dir / "territories_raw_preview.png")

    counts = {p["id"]: int(np.sum(owner_full == p["numeric_id"])) for p in provinces}
    logger.info("Weighted Cost Dijkstra finished. Province pixel counts: %s", counts)
    return {"raw_id_tif": raw_id_tif, "pixel_counts": counts}
