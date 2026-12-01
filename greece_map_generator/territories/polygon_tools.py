"""Polygon vectorization, Chaikin/Douglas-Peucker smoothing, topology repair, and coastline clipping."""

from __future__ import annotations

import logging
from typing import Iterable

import geopandas as gpd
import numpy as np
import rasterio
from rasterio.features import shapes
from shapely.geometry import MultiPolygon, Polygon, shape
from shapely.ops import unary_union
from shapely.validation import make_valid

from core.config import GeneratorConfig

logger = logging.getLogger(__name__)


def chaikin_smooth_ring(coords: list[tuple[float, float]], iterations: int = 2) -> list[tuple[float, float]]:
    """Apply Chaikin corner-cutting smoothing to a closed ring."""
    pts = list(coords)
    if len(pts) < 4 or iterations <= 0:
        return pts
    closed = pts[0] == pts[-1]
    ring = pts[:-1] if closed else pts
    for _ in range(iterations):
        new_ring: list[tuple[float, float]] = []
        n = len(ring)
        for i in range(n):
            p0 = ring[i]
            p1 = ring[(i + 1) % n]
            q = (0.75 * p0[0] + 0.25 * p1[0], 0.75 * p0[1] + 0.25 * p1[1])
            r = (0.25 * p0[0] + 0.75 * p1[0], 0.25 * p0[1] + 0.75 * p1[1])
            new_ring.extend([q, r])
        ring = new_ring
    ring.append(ring[0])
    return ring


def _smooth_polygon_geometry(geom, chaikin_iters: int, dp_tol: float):
    if geom.is_empty:
        return geom
    if geom.geom_type == "Polygon":
        ext = chaikin_smooth_ring(list(geom.exterior.coords), iterations=chaikin_iters)
        holes = [chaikin_smooth_ring(list(r.coords), iterations=chaikin_iters) for r in geom.interiors]
        poly = Polygon(ext, holes).simplify(dp_tol, preserve_topology=True)
        return make_valid(poly)
    if geom.geom_type == "MultiPolygon":
        parts = [_smooth_polygon_geometry(p, chaikin_iters, dp_tol) for p in geom.geoms]
        return make_valid(unary_union(parts))
    return make_valid(geom)


def vectorize_and_clean_territories(cfg: GeneratorConfig) -> gpd.GeoDataFrame:
    """Vectorize raw Dijkstra raster, repair topology, smooth internal borders, and clip to coastline."""
    raw_tif = cfg.intermediate_dir / "territory_id_raw.tif"
    land_gpkg = cfg.intermediate_dir / "land_polygons_laea.gpkg"

    with rasterio.open(raw_tif) as ds:
        arr = ds.read(1)
        transform = ds.transform

    land_gdf = gpd.read_file(land_gpkg)
    land_union = make_valid(unary_union(land_gdf.geometry.tolist()))

    provinces = cfg.get_merged_provinces()
    by_nid = {int(p["numeric_id"]): p for p in provinces}

    geoms_by_nid: dict[int, list] = {nid: [] for nid in by_nid}
    for geom_dict, val in shapes(arr.astype(np.int32), mask=(arr > 0), transform=transform):
        nid = int(val)
        if nid in geoms_by_nid:
            geoms_by_nid[nid].append(make_valid(shape(geom_dict)))

    tg = cfg.generation_settings["territory_generation"]
    chaikin_iters = int(tg.get("chaikin_iterations", 2))
    dp_tol = float(tg.get("douglas_peucker_tolerance_m", 600.0))

    records = []
    # Smooth each province polygon slightly then clip strictly to exact Natural Earth coastline!
    # Also resolve tiny overlaps deterministically in favor of higher-importance / lower ID so there are no overlaps,
    # and assign any remaining unowned land slivers to the touching neighbor with largest shared boundary.
    claimed_union = None
    cleaned_geoms: dict[int, object] = {}

    for p in sorted(provinces, key=lambda item: (-int(item.get("importance", 80)), int(item["numeric_id"]))):
        nid = int(p["numeric_id"])
        parts = geoms_by_nid.get(nid, [])
        if not parts:
            continue
        raw_geom = make_valid(unary_union(parts))
        smoothed = _smooth_polygon_geometry(raw_geom, chaikin_iters=chaikin_iters, dp_tol=dp_tol)
        # Preserve exact Natural Earth coastline by intersecting with land_union!
        clipped = make_valid(smoothed.intersection(land_union))
        if claimed_union is not None:
            clipped = make_valid(clipped.difference(claimed_union))
        clipped = _keep_areal_geometries(clipped)
        cleaned_geoms[nid] = clipped
        claimed_union = clipped if claimed_union is None else make_valid(claimed_union.union(clipped))

    # Fill any tiny sliver gaps on land left between smoothed polygons
    if claimed_union is not None:
        leftover = make_valid(land_union.difference(claimed_union))
        leftover = _keep_areal_geometries(leftover)
        if not leftover.is_empty:
            slivers = list(leftover.geoms) if leftover.geom_type == "MultiPolygon" else [leftover]
            for sliver in slivers:
                if sliver.area < 1.0:
                    continue
                best_nid = None
                best_score = -1.0
                for nid, geom in cleaned_geoms.items():
                    if geom.is_empty:
                        continue
                    shared = geom.buffer(250.0).intersection(sliver).area
                    if shared > best_score:
                        best_score = shared
                        best_nid = nid
                if best_nid is None:
                    # Fallback nearest province
                    best_nid = min(
                        cleaned_geoms.keys(),
                        key=lambda k: cleaned_geoms[k].distance(sliver) if not cleaned_geoms[k].is_empty else 1e12,
                    )
                cleaned_geoms[best_nid] = make_valid(cleaned_geoms[best_nid].union(sliver))

    for p in provinces:
        nid = int(p["numeric_id"])
        geom = _keep_areal_geometries(cleaned_geoms.get(nid, MultiPolygon()))
        area_km2 = float(geom.area / 1_000_000.0) if not geom.is_empty else 0.0
        records.append(
            {
                "id": p["id"],
                "numeric_id": nid,
                "province_name": p["province_name"],
                "country_name": p["country_name"],
                "capital": p["capital"],
                "color_hex": p["color_hex"],
                "is_coastal_expected": bool(p.get("is_coastal", True)),
                "valid_from": -800,
                "valid_to": -400,
                "boundary_status": "procedural_reconstruction",
                "locked_boundary": False,
                "confidence": 0.72,
                "area_km2": round(area_km2, 2),
                "geometry": geom,
            }
        )

    gdf = gpd.GeoDataFrame(records, crs=cfg.target_crs)
    logger.info("Vectorized and cleaned %d province polygons.", len(gdf))
    return gdf


def _keep_areal_geometries(geom):
    if geom is None or geom.is_empty:
        return MultiPolygon()
    if geom.geom_type in ("Polygon", "MultiPolygon"):
        return geom
    if geom.geom_type == "GeometryCollection":
        polys = [g for g in geom.geoms if g.geom_type in ("Polygon", "MultiPolygon") and not g.is_empty]
        if not polys:
            return MultiPolygon()
        return make_valid(unary_union(polys))
    return MultiPolygon()
