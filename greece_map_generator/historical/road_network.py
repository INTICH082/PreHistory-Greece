"""Build connected Total War-style road & sea-lane network connecting all mini-provinces."""

from __future__ import annotations

import json
import logging
from pathlib import Path
from typing import Any

import geopandas as gpd
import networkx as nx
import numpy as np
import rasterio
from rasterio.features import rasterize
from scipy.ndimage import zoom
from scipy.sparse import csr_matrix
from scipy.sparse.csgraph import dijkstra

from core.config import GeneratorConfig

logger = logging.getLogger(__name__)


def _build_road_routing_graph(cost_land: np.ndarray, land_mask: np.ndarray, pixel_m: float) -> csr_matrix:
    """8-connected sparse graph over land (with high penalty on water so land roads stay on land)."""
    h, w = land_mask.shape
    n = h * w
    idx = np.arange(n, dtype=np.int32).reshape(h, w)
    sqrt2 = np.float32(1.4142135)

    eff_cost = np.where(land_mask, cost_land, 850.0).astype(np.float32)

    rows_l: list[np.ndarray] = []
    cols_l: list[np.ndarray] = []
    wts_l: list[np.ndarray] = []

    for dr, dc, mult in ((0, 1, np.float32(1.0)), (1, 0, np.float32(1.0)), (1, 1, sqrt2), (1, -1, sqrt2)):
        r0, r1 = max(0, -dr), h - max(0, dr)
        c0, c1 = max(0, -dc), w - max(0, dc)
        u = idx[r0:r1, c0:c1].ravel()
        v = idx[r0 + dr : r1 + dr, c0 + dc : c1 + dc].ravel()
        cu = eff_cost[r0:r1, c0:c1].ravel()
        cv = eff_cost[r0 + dr : r1 + dr, c0 + dc : c1 + dc].ravel()
        w_uv = (0.5 * (cu + cv) * mult * (pixel_m / 1000.0)).astype(np.float32)
        rows_l.extend([u, v])
        cols_l.extend([v, u])
        wts_l.extend([w_uv, w_uv])

    return csr_matrix((np.concatenate(wts_l), (np.concatenate(rows_l), np.concatenate(cols_l))), shape=(n, n))


def _reconstruct_path_uv(
    predecessors: np.ndarray,
    start_node: int,
    end_node: int,
    w: int,
    h: int,
    step: int = 3,
) -> list[list[float]]:
    path_nodes: list[int] = []
    cur = end_node
    guard = 0
    while cur != -9999 and cur != start_node and guard < 4000:
        path_nodes.append(cur)
        cur = int(predecessors[cur])
        guard += 1
    path_nodes.append(start_node)
    path_nodes.reverse()

    if len(path_nodes) > 2:
        sampled = path_nodes[::step]
        if sampled[-1] != path_nodes[-1]:
            sampled.append(path_nodes[-1])
        path_nodes = sampled

    pts: list[list[float]] = []
    for nd in path_nodes:
        r = nd // w
        c = nd % w
        pts.append([round((c + 0.5) / float(w), 5), round((r + 0.5) / float(h), 5)])
    return pts


def build_road_network(cfg: GeneratorConfig, route_grid_size: int = 512) -> dict[str, Any]:
    """Generate shortest-cost road links between all adjacent mini-provinces + maritime routes."""
    meta_path = cfg.intermediate_dir / "subprovinces_meta.json"
    cost_tif = cfg.intermediate_dir / "cost_map_foot.tif"
    lm_tif = cfg.intermediate_dir / "land_mask.tif"
    roads_geojson = cfg.intermediate_dir / "ancient_roads_laea.geojson"

    sub_meta: list[dict[str, Any]] = json.loads(meta_path.read_text(encoding="utf-8"))["subprovinces"]
    by_id = {m["id"]: m for m in sub_meta}

    with rasterio.open(cost_tif) as ds:
        cost_full = ds.read(1).astype(np.float32)
    with rasterio.open(lm_tif) as ds:
        land_full = ds.read(1) > 0

    # Attract roads strongly toward real AWMC historical roads
    awmc_mask_full = np.zeros_like(land_full, dtype=bool)
    if roads_geojson.exists():
        rgdf = gpd.read_file(roads_geojson)
        shapes = [(g, 1) for g in rgdf.geometry if g is not None and not g.is_empty]
        if shapes:
            awmc_mask_full = (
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
    cost_with_awmc = np.where(awmc_mask_full & land_full, np.maximum(0.35, cost_full * 0.40), cost_full)

    scale = route_grid_size / float(cfg.grid.width)
    cost_ds = zoom(cost_with_awmc, scale, order=1)
    land_ds = zoom(land_full.astype(np.float32), scale, order=0) > 0.4
    pixel_m_ds = cfg.grid.pixel_width_m / scale

    logger.info("Building %dx%d road-routing graph ...", route_grid_size, route_grid_size)
    routing_graph = _build_road_routing_graph(cost_ds, land_ds, pixel_m_ds)

    nodes: list[dict[str, Any]] = []
    node_idx_by_sub_id: dict[str, int] = {}
    for m in sub_meta:
        u, v = float(m["center_uv"][0]), float(m["center_uv"][1])
        c_ds = int(np.clip(round(u * route_grid_size), 0, route_grid_size - 1))
        r_ds = int(np.clip(round(v * route_grid_size), 0, route_grid_size - 1))
        # Snap to nearest land in coarse grid if needed
        if not land_ds[r_ds, c_ds]:
            ys, xs = np.where(land_ds)
            d2 = (ys - r_ds) ** 2 + (xs - c_ds) ** 2
            best = int(np.argmin(d2))
            r_ds, c_ds = int(ys[best]), int(xs[best])
        node_idx_by_sub_id[m["id"]] = r_ds * route_grid_size + c_ds
        nodes.append(
            {
                "id": m["id"],
                "name": m["name"],
                "parent_province_id": m["parent_province_id"],
                "is_capital": bool(m["is_capital"]),
                "uv": m["center_uv"],
            }
        )

    # Collect undirected land neighbor edges
    edge_pairs: list[tuple[str, str, bool]] = []
    seen: set[tuple[str, str]] = set()
    for m in sub_meta:
        a = m["id"]
        for b in m["neighbors"]:
            key = (min(a, b), max(a, b))
            if key not in seen:
                seen.add(key)
                edge_pairs.append((key[0], key[1], False))

    # Add maritime crossings between game_neighbors across seas AND connect any disconnected island components
    G_nx = nx.Graph()
    for m in sub_meta:
        G_nx.add_node(m["id"])
    for a, b, _ in edge_pairs:
        G_nx.add_edge(a, b)

    # Explicit strategic maritime lanes matching 15-province sea adjacencies
    cap_sub_by_prov = {m["parent_province_id"]: m["id"] for m in sub_meta if m["is_capital"]}
    provs_by_id = {p["id"]: p for p in cfg.get_merged_provinces()}
    for pid, pdata in provs_by_id.items():
        for nb_pid in pdata.get("neighbors", []):
            sa = cap_sub_by_prov.get(pid)
            sb = cap_sub_by_prov.get(nb_pid)
            if sa and sb and sa != sb:
                key = (min(sa, sb), max(sa, sb))
                if key not in seen and not nx.has_path(G_nx, sa, sb):
                    seen.add(key)
                    edge_pairs.append((key[0], key[1], True))
                    G_nx.add_edge(key[0], key[1])

    # Connect any remaining isolated island mini-provinces to nearest mini-province via sea lane
    comps = list(nx.connected_components(G_nx))
    if len(comps) > 1:
        main_comp = max(comps, key=len)
        for comp in comps:
            if comp is main_comp:
                continue
            best_pair = None
            best_d2 = 1e9
            for a in comp:
                ua, va = by_id[a]["center_uv"]
                for b in main_comp:
                    ub, vb = by_id[b]["center_uv"]
                    d2 = (ua - ub) ** 2 + (va - vb) ** 2
                    if d2 < best_d2:
                        best_d2 = d2
                        best_pair = (a, b)
            if best_pair:
                key = (min(best_pair[0], best_pair[1]), max(best_pair[0], best_pair[1]))
                if key not in seen:
                    seen.add(key)
                    edge_pairs.append((key[0], key[1], True))
                    G_nx.add_edge(key[0], key[1])

    # Group land edges by source node to minimize Dijkstra calls
    land_adj_by_src: dict[str, list[str]] = {}
    sea_edges: list[tuple[str, str]] = []
    for a, b, is_sea in edge_pairs:
        if is_sea:
            sea_edges.append((a, b))
        else:
            land_adj_by_src.setdefault(a, []).append(b)

    edges_out: list[dict[str, Any]] = []
    for src_id, targets in land_adj_by_src.items():
        s_node = node_idx_by_sub_id[src_id]
        dist_arr, preds = dijkstra(
            csgraph=routing_graph,
            directed=False,
            indices=s_node,
            return_predecessors=True,
        )
        for dst_id in targets:
            e_node = node_idx_by_sub_id[dst_id]
            cost_val = float(dist_arr[e_node])
            pts = _reconstruct_path_uv(preds, s_node, e_node, route_grid_size, route_grid_size, step=2)
            # Replace endpoints with exact hub center UVs for clean connections
            pts[0] = by_id[src_id]["center_uv"]
            pts[-1] = by_id[dst_id]["center_uv"]
            # If path had to cross huge water (> 800 cost), mark as sea crossing
            is_water_hop = cost_val > 900.0
            if is_water_hop:
                pts = [by_id[src_id]["center_uv"], by_id[dst_id]["center_uv"]]
                cost_val = float(
                    np.hypot(pts[0][0] - pts[1][0], pts[0][1] - pts[1][1]) * 180.0
                )
            edges_out.append(
                {
                    "from": src_id,
                    "to": dst_id,
                    "cost": round(cost_val, 2),
                    "is_sea_route": is_water_hop,
                    "points_uv": pts,
                }
            )

    for a, b in sea_edges:
        pa = by_id[a]["center_uv"]
        pb = by_id[b]["center_uv"]
        dist_uv = float(np.hypot(pa[0] - pb[0], pa[1] - pb[1]))
        edges_out.append(
            {
                "from": a,
                "to": b,
                "cost": round(dist_uv * 220.0, 2),
                "is_sea_route": True,
                "points_uv": [pa, pb],
            }
        )

    payload = {
        "nodes": nodes,
        "edges": edges_out,
    }
    for out_p in (cfg.output_dir / "road_network.json", cfg.godot_data_dir / "road_network.json"):
        out_p.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")

    logger.info(
        "Road network built: %d nodes, %d edges (connected=%s)",
        len(nodes),
        len(edges_out),
        nx.is_connected(G_nx),
    )
    return payload
