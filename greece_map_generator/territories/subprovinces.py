"""Subdivide each of the 15 macro-provinces into 3-6 mini-provinces based on area."""

from __future__ import annotations

import json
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


def _choose_subprovince_count(area_km2: float, rank_idx: int, total_provinces: int) -> int:
    """Return 3-6 mini-provinces depending on province size (rank_idx=0 is smallest)."""
    # Bottom ~40% (6 provinces) -> 3, middle ~33% (5 provinces) -> 4,
    # large (2 provinces) -> 5, largest (2 provinces) -> 6.
    if total_provinces == 15:
        if rank_idx < 6:
            return 3
        if rank_idx < 11:
            return 4
        if rank_idx < 13:
            return 5
        return 6
    if area_km2 < 8000.0:
        return 3
    if area_km2 < 20000.0:
        return 4
    if area_km2 < 50000.0:
        return 5
    return 6


def _build_local_graph(cost_sub: np.ndarray, mask_sub: np.ndarray, pixel_m: float) -> csr_matrix:
    """Build 8-connected sparse graph strictly inside mask_sub."""
    h, w = mask_sub.shape
    n = h * w
    idx = np.arange(n, dtype=np.int32).reshape(h, w)
    sqrt2 = np.float32(1.4142135)

    rows_l: list[np.ndarray] = []
    cols_l: list[np.ndarray] = []
    wts_l: list[np.ndarray] = []

    for dr, dc, mult in ((0, 1, np.float32(1.0)), (1, 0, np.float32(1.0)), (1, 1, sqrt2), (1, -1, sqrt2)):
        r0, r1 = max(0, -dr), h - max(0, dr)
        c0, c1 = max(0, -dc), w - max(0, dc)
        valid = mask_sub[r0:r1, c0:c1] & mask_sub[r0 + dr : r1 + dr, c0 + dc : c1 + dc]
        if not np.any(valid):
            continue
        u = idx[r0:r1, c0:c1][valid]
        v = idx[r0 + dr : r1 + dr, c0 + dc : c1 + dc][valid]
        cu = cost_sub[r0:r1, c0:c1][valid]
        cv = cost_sub[r0 + dr : r1 + dr, c0 + dc : c1 + dc][valid]
        w_uv = (0.5 * (cu + cv) * mult * (pixel_m / 1000.0)).astype(np.float32)
        rows_l.extend([u, v])
        cols_l.extend([v, u])
        wts_l.extend([w_uv, w_uv])

    if not rows_l:
        return csr_matrix((n, n), dtype=np.float32)
    return csr_matrix((np.concatenate(wts_l), (np.concatenate(rows_l), np.concatenate(cols_l))), shape=(n, n))


def _snap_inside_mask(r: int, c: int, mask: np.ndarray) -> tuple[int, int]:
    r = int(np.clip(r, 0, mask.shape[0] - 1))
    c = int(np.clip(c, 0, mask.shape[1] - 1))
    if mask[r, c]:
        return r, c
    ys, xs = np.where(mask)
    if ys.size == 0:
        return r, c
    d2 = (ys - r) ** 2 + (xs - c) ** 2
    best = int(np.argmin(d2))
    return int(ys[best]), int(xs[best])


def generate_subprovinces(cfg: GeneratorConfig, work_size: int = 1024) -> dict[str, Any]:
    """Partition each of the 15 macro-provinces into 3-6 mini-provinces."""
    macro_tif = cfg.output_dir / "territory_id_map.tif"
    cost_tif = cfg.intermediate_dir / "cost_map_foot.tif"
    if not macro_tif.exists() or not cost_tif.exists():
        raise FileNotFoundError("Missing territory_id_map.tif or cost_map_foot.tif.")

    with rasterio.open(macro_tif) as ds:
        macro_full = ds.read(1).astype(np.uint16)
    with rasterio.open(cost_tif) as ds:
        cost_full = ds.read(1).astype(np.float32)

    scale = work_size / float(cfg.grid.width)
    macro_ds = zoom(macro_full.astype(np.int32), scale, order=0).astype(np.uint16)
    cost_ds = zoom(cost_full, scale, order=1).astype(np.float32)
    pixel_m_ds = cfg.grid.pixel_width_m / scale
    px_area_km2_full = (cfg.grid.pixel_width_m / 1000.0) * (cfg.grid.pixel_height_m / 1000.0)

    provinces = cfg.get_merged_provinces()
    cities_file = cfg.project_root / "data" / "cities.json"
    all_cities: list[dict[str, Any]] = (
        json.loads(cities_file.read_text(encoding="utf-8")).get("cities", [])
        if cities_file.exists()
        else []
    )
    cities_by_prov: dict[str, list[dict[str, Any]]] = {}
    for c in all_cities:
        cities_by_prov.setdefault(c["province_id"], []).append(c)

    # Sort provinces by pixel area so 3..6 allocation strictly reflects relative size
    prov_areas = [
        (p, float(np.sum(macro_full == int(p["numeric_id"]))) * px_area_km2_full)
        for p in provinces
    ]
    prov_areas_sorted = sorted(prov_areas, key=lambda item: item[1])
    k_by_pid = {
        item[0]["id"]: _choose_subprovince_count(item[1], rank_i, len(prov_areas_sorted))
        for rank_i, item in enumerate(prov_areas_sorted)
    }

    sub_full = np.zeros(macro_full.shape, dtype=np.uint16)
    sub_meta: list[dict[str, Any]] = []
    next_sub_nid = 1

    for prov in provinces:
        pid = prov["id"]
        macro_nid = int(prov["numeric_id"])
        k_target = k_by_pid[pid]

        mask_full_p = macro_full == macro_nid
        mask_ds_p = macro_ds == macro_nid
        if not np.any(mask_ds_p):
            continue

        ys_ds, xs_ds = np.where(mask_ds_p)
        r0, r1 = max(0, int(ys_ds.min()) - 2), min(work_size, int(ys_ds.max()) + 3)
        c0, c1 = max(0, int(xs_ds.min()) - 2), min(work_size, int(xs_ds.max()) + 3)

        mask_win = mask_ds_p[r0:r1, c0:c1]
        cost_win = cost_ds[r0:r1, c0:c1]
        graph_win = _build_local_graph(cost_win, mask_win, pixel_m_ds)
        win_h, win_w = mask_win.shape

        # Place seeds: capital first, then secondary cities, then farthest-point interior seeds
        prov_cities = sorted(
            cities_by_prov.get(pid, []),
            key=lambda c: (0 if c.get("is_capital", False) else 1, -int(c.get("slots", 3))),
        )
        seeds: list[dict[str, Any]] = []
        used_rc: list[tuple[int, int]] = []

        for c in prov_cities:
            if len(seeds) >= k_target:
                break
            x, y = cfg.wgs84_to_laea(float(c["lon"]), float(c["lat"]))
            cf, rf = cfg.grid.laea_to_pixel(x, y)
            rl = int(round(rf * scale)) - r0
            cl = int(round(cf * scale)) - c0
            rl, cl = _snap_inside_mask(rl, cl, mask_win)
            # Skip if nearly identical pixel to an existing seed
            if any((rl - ur) ** 2 + (cl - uc) ** 2 < 25 for ur, uc in used_rc):
                continue
            used_rc.append((rl, cl))
            seeds.append(
                {
                    "r": rl,
                    "c": cl,
                    "name": c["name"],
                    "is_capital": bool(c.get("is_capital", False)),
                    "city_id": c["id"],
                }
            )

        # Ensure capital seed exists even if cities.json lacked one
        if not any(s["is_capital"] for s in seeds):
            cap = prov["capital_coords"]
            x, y = cfg.wgs84_to_laea(float(cap["lon"]), float(cap["lat"]))
            cf, rf = cfg.grid.laea_to_pixel(x, y)
            rl, cl = _snap_inside_mask(int(round(rf * scale)) - r0, int(round(cf * scale)) - c0, mask_win)
            used_rc.insert(0, (rl, cl))
            seeds.insert(
                0,
                {
                    "r": rl,
                    "c": cl,
                    "name": prov["capital"],
                    "is_capital": True,
                    "city_id": None,
                },
            )

        # Fill remaining seeds up to k_target using farthest-point sampling inside mask_win
        valid_coords = np.argwhere(mask_win)
        # Prefer interior pixels (away from edges) for prettier region centers
        interior_dist = distance_transform_edt(mask_win)
        while len(seeds) < k_target and len(valid_coords) > 0:
            min_d2 = np.full(len(valid_coords), np.inf, dtype=np.float32)
            for ur, uc in used_rc:
                d2 = (valid_coords[:, 0] - ur) ** 2 + (valid_coords[:, 1] - uc) ** 2
                min_d2 = np.minimum(min_d2, d2)
            # Weight slightly by interior distance so seeds don't hug shorelines awkwardly
            score = min_d2 + 4.0 * interior_dist[valid_coords[:, 0], valid_coords[:, 1]]
            best_idx = int(np.argmax(score))
            nr, nc = int(valid_coords[best_idx, 0]), int(valid_coords[best_idx, 1])
            used_rc.append((nr, nc))
            seeds.append(
                {
                    "r": nr,
                    "c": nc,
                    "name": f"{prov['province_name']} ({len(seeds) + 1})",
                    "is_capital": False,
                    "city_id": None,
                }
            )

        # Run cost Dijkstra from each seed inside the macro-province mask
        dist_stack = np.full((len(seeds), win_h, win_w), np.inf, dtype=np.float32)
        for s_idx, s in enumerate(seeds):
            node = s["r"] * win_w + s["c"]
            d_flat = dijkstra(csgraph=graph_win, directed=False, indices=[node], min_only=True)
            d_2d = d_flat.reshape(win_h, win_w).astype(np.float32)
            # Fallback Euclidean for any disconnected island components inside the same province
            if np.any(mask_win & np.isinf(d_2d)):
                yy, xx = np.ogrid[:win_h, :win_w]
                euc = np.hypot(yy - s["r"], xx - s["c"]).astype(np.float32) * 18.0 + 500.0
                d_2d = np.where(np.isinf(d_2d), euc, d_2d)
            dist_stack[s_idx] = d_2d

        local_assign = np.argmin(dist_stack, axis=0)
        # Unify small islands (< 1,500 km2) inside a macro-province to a single mini-province
        comp_lbl, n_comp = label(mask_win)
        px_area_ds = (pixel_m_ds / 1000.0) ** 2
        for cid_comp in range(1, n_comp + 1):
            cmask = comp_lbl == cid_comp
            if float(np.sum(cmask)) * px_area_ds < 1500.0:
                vals, counts = np.unique(local_assign[cmask], return_counts=True)
                local_assign[cmask] = vals[int(np.argmax(counts))]

        # Map local indices 0..k-1 to global mini-province numeric IDs and upsample only over province bbox
        rr_start = int(round(r0 / scale))
        cc_start = int(round(c0 / scale))
        up_full = zoom(
            np.where(mask_win, local_assign + 1, 0).astype(np.int32),
            1.0 / scale,
            order=0,
        )
        rr_end = min(cfg.grid.height, rr_start + up_full.shape[0])
        cc_end = min(cfg.grid.width, cc_start + up_full.shape[1])

        macro_crop = macro_full[rr_start:rr_end, cc_start:cc_end] == macro_nid
        crop_assign = up_full[: rr_end - rr_start, : cc_end - cc_start].copy()

        missing = macro_crop & (crop_assign == 0)
        if np.any(missing):
            _, nearest = distance_transform_edt(crop_assign == 0, return_indices=True)
            crop_assign[missing] = crop_assign[nearest[0][missing], nearest[1][missing]]

        sub_crop = sub_full[rr_start:rr_end, cc_start:cc_end]
        for s_idx, s in enumerate(seeds):
            sub_nid = next_sub_nid + s_idx
            local_crop_mask = macro_crop & (crop_assign == (s_idx + 1))
            sub_crop[local_crop_mask] = np.uint16(sub_nid)

            px_cnt = int(np.sum(local_crop_mask))
            ds_mask_s = mask_win & (local_assign == s_idx)
            if np.any(ds_mask_s):
                dt_ds = distance_transform_edt(ds_mask_s)
                mr_ds, mc_ds = np.unravel_index(int(np.argmax(dt_ds)), dt_ds.shape)
                center_u = (float(c0 + mc_ds) + 0.5) / float(work_size)
                center_v = (float(r0 + mr_ds) + 0.5) / float(work_size)
            else:
                center_u = (float(c0 + s["c"]) + 0.5) / float(work_size)
                center_v = (float(r0 + s["r"]) + 0.5) / float(work_size)

            # If linked to a real city, prefer city coordinates as the road hub center!
            hub_u, hub_v = center_u, center_v
            if s["city_id"]:
                city_obj = next((c for c in prov_cities if c["id"] == s["city_id"]), None)
                if city_obj:
                    cx, cy = cfg.wgs84_to_laea(float(city_obj["lon"]), float(city_obj["lat"]))
                    hub_u, hub_v = cfg.grid.laea_to_uv(cx, cy)

            sub_meta.append(
                {
                    "id": f"{pid}_{s_idx + 1}",
                    "numeric_id": sub_nid,
                    "parent_province_id": pid,
                    "name": s["name"],
                    "is_capital": bool(s["is_capital"]),
                    "capture_turns_required": 3 if s["is_capital"] else 1,
                    "city_id": s["city_id"],
                    "center_uv": [round(hub_u, 5), round(hub_v, 5)],
                    "label_uv": [round(center_u, 5), round(center_v, 5)],
                    "area_km2": round(px_cnt * px_area_km2_full, 2),
                    "neighbors": [],
                }
            )

        next_sub_nid += len(seeds)

    unassigned = (macro_full > 0) & (sub_full == 0)
    if np.any(unassigned):
        _, nearest_u = distance_transform_edt(sub_full == 0, return_indices=True)
        sub_full[unassigned] = sub_full[nearest_u[0][unassigned], nearest_u[1][unassigned]]

    # Compute actual land adjacencies across all mini-provinces using 2-pixel dilation shifts
    nid_to_id = {m["numeric_id"]: m["id"] for m in sub_meta}
    adj_sets: dict[int, set[int]] = {m["numeric_id"]: set() for m in sub_meta}
    for dr, dc in ((0, 2), (2, 0), (2, 2), (2, -2)):
        a = sub_full[2:-2, 2:-2]
        b = sub_full[2 + dr : sub_full.shape[0] - 2 + dr, 2 + dc : sub_full.shape[1] - 2 + dc]
        diff = (a > 0) & (b > 0) & (a != b)
        if np.any(diff):
            pairs = np.unique(np.stack([a[diff], b[diff]], axis=1), axis=0)
            for u_nid, v_nid in pairs:
                adj_sets[int(u_nid)].add(int(v_nid))
                adj_sets[int(v_nid)].add(int(u_nid))

    for m in sub_meta:
        nid = m["numeric_id"]
        m["neighbors"] = sorted(nid_to_id[nb] for nb in adj_sets.get(nid, set()) if nb in nid_to_id)

    sub_tif = cfg.intermediate_dir / "subprovince_id_map.tif"
    with rasterio.open(
        sub_tif,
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
        dst.write(sub_full, 1)

    meta_path = cfg.intermediate_dir / "subprovinces_meta.json"
    meta_path.write_text(json.dumps({"subprovinces": sub_meta}, ensure_ascii=False, indent=2), encoding="utf-8")

    # Quick preview
    rng = np.random.default_rng(cfg.generation_settings.get("seed", 800))
    pal = rng.integers(55, 235, size=(next_sub_nid + 1, 3), dtype=np.uint8)
    pal[0] = [18, 46, 76]
    Image.fromarray(pal[sub_full], mode="RGB").save(cfg.intermediate_dir / "subprovinces_preview.png")

    logger.info("Generated %d mini-provinces across %d macro-provinces.", len(sub_meta), len(provinces))
    return {"subprovince_id_tif": sub_tif, "subprovinces_meta": meta_path, "count": len(sub_meta)}
