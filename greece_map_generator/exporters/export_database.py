"""Export map_config.json, territories.json, and settlements.json for Godot 4."""

from __future__ import annotations

import json
import logging
from pathlib import Path
from typing import Any

import geopandas as gpd
import numpy as np
import rasterio

from core.config import GeneratorConfig
from historical.chronology import build_chronology_metadata
from territories.boundaries import compute_land_adjacencies

logger = logging.getLogger(__name__)


def export_godot_databases(gdf: gpd.GeoDataFrame, cfg: GeneratorConfig) -> dict[str, Path]:
    """Compute per-province terrain/gameplay stats and export Godot JSON databases."""
    with rasterio.open(cfg.output_dir / "heightmap.tif") as ds:
        elev = ds.read(1).astype(np.float32)
    with rasterio.open(cfg.output_dir / "territory_id_map.tif") as ds:
        id_map = ds.read(1)
    with rasterio.open(cfg.intermediate_dir / "dist_to_sea_m.tif") as ds:
        dist_sea = ds.read(1).astype(np.float32)
    gp = np.load(cfg.intermediate_dir / "gameplay_layers.npz")
    fertility = gp["fertility"]
    forest = gp["forest"]
    pasture = gp["pasture"]
    passability = gp["passability"]
    water_avail = gp["water_availability"]

    from exporters.export_textures import BIOME_IDS

    biome_path = cfg.intermediate_dir / "biome_grid.npy"
    biome_grid = np.load(biome_path) if biome_path.exists() else np.full(elev.shape, 2, dtype=np.uint8)

    elev_min = float(np.min(elev))
    elev_max = float(np.max(elev))
    px_area_km2 = (cfg.grid.pixel_width_m / 1000.0) * (cfg.grid.pixel_height_m / 1000.0)

    map_config = {
        "region_name": cfg.map_bounds["region_name"],
        "projection": cfg.projection["target_crs"],
        "grid_width": cfg.grid.width,
        "grid_height": cfg.grid.height,
        "laea_bounds_m": {
            "xmin": cfg.grid.xmin,
            "ymin": cfg.grid.ymin,
            "xmax": cfg.grid.xmax,
            "ymax": cfg.grid.ymax,
            "width_m": cfg.grid.xmax - cfg.grid.xmin,
            "height_m": cfg.grid.ymax - cfg.grid.ymin,
        },
        "wgs84_bounds": cfg.map_bounds["bounds_wgs84"],
        "elevation_range_m": {"min": round(elev_min, 2), "max": round(elev_max, 2)},
        "chunk_grid": [
            int(cfg.terrain_settings.get("chunk_grid_x", 8)),
            int(cfg.terrain_settings.get("chunk_grid_y", 8)),
        ],
        "chunk_vertices": int(cfg.terrain_settings.get("chunk_vertices", 257)),
        "godot_world_scale_m_per_unit": float(
            cfg.terrain_settings.get("godot_world_scale_m_per_unit", 1000.0)
        ),
        "visual_elevation_exaggeration": float(
            cfg.terrain_settings.get("visual_elevation_exaggeration", 1.8)
        ),
        "timeline": build_chronology_metadata(cfg),
        "assets": {
            "heightmap_raw": "res://assets/map/heightmap_f32.raw",
            "albedo_relief": "res://assets/map/albedo_relief.png",
            "normal_map": "res://assets/map/normal_map.png",
            "water_depth": "res://assets/map/water_depth.png",
            "land_mask": "res://assets/map/land_mask.png",
            "terrain_classification": "res://assets/map/terrain_classification.png",
            "territory_id_map": "res://assets/map/territory_id_map.png",
            "territory_borders": "res://assets/map/territory_borders.png",
            "territory_palette": "res://assets/map/territory_palette.png",
            "subprovince_id_map": "res://assets/map/subprovince_id_map.png",
            "subprovince_borders": "res://assets/map/subprovince_borders.png",
        },
    }
    map_cfg_path = cfg.godot_data_dir / "map_config.json"
    map_cfg_path.write_text(json.dumps(map_config, ensure_ascii=False, indent=2), encoding="utf-8")

    # Compute actual land adjacencies and per-province stats
    land_adj = compute_land_adjacencies(gdf)
    provinces_by_id = {p["id"]: p for p in cfg.get_merged_provinces()}

    territories_list: list[dict[str, Any]] = []
    for _, row in gdf.iterrows():
        pid = row["id"]
        nid = int(row["numeric_id"])
        mask = id_map == nid
        px_count = int(np.sum(mask))

        # Coastal detection: any pixel within 1.5 pixels of sea
        coastal_px = int(np.sum(mask & (dist_sea <= cfg.grid.pixel_width_m * 1.6)))
        is_coastal_actual = coastal_px > 0

        # Label anchor & HOI4-style country span/orientation from PCA on province pixels
        ys_p, xs_p = np.where(mask)
        if px_count > 10:
            # Find core mainland/largest cluster anchor for label center
            geom = row["geometry"]
            if geom is not None and not geom.is_empty:
                target_g = max(geom.geoms, key=lambda g: g.area) if geom.geom_type == "MultiPolygon" else geom
                rep_pt = target_g.representative_point()
                lu, lv = cfg.grid.laea_to_uv(rep_pt.x, rep_pt.y)
                # PCA on target polygon sampled coordinates for HOI4/EU4 label angle & span
                b_minx, b_miny, b_maxx, b_maxy = target_g.bounds
                span_x = (b_maxx - b_minx) / (cfg.grid.xmax - cfg.grid.xmin)
                span_y = (b_maxy - b_miny) / (cfg.grid.ymax - cfg.grid.ymin)
                # Sample pixel coordinates inside this province near the largest polygon
                cov = np.cov(xs_p.astype(np.float64), ys_p.astype(np.float64))
                eigvals, eigvecs = np.linalg.eigh(cov)
                major_vec = eigvecs[:, int(np.argmax(eigvals))]
                # Keep text upright (left-to-right): flip if pointing left
                if major_vec[0] < 0.0:
                    major_vec = -major_vec
                # In image coords Y points south (+Z in Godot), so screen-flat Y rotation = -atan2(dy, dx)
                raw_angle = float(np.degrees(np.arctan2(-major_vec[1], major_vec[0])))
                label_angle_deg = float(np.clip(raw_angle, -55.0, 55.0))
                # Major-axis span in UV units (~3.4 * sqrt(max eigenvalue))
                label_span_uv = float(np.clip(3.2 * np.sqrt(max(float(np.max(eigvals)), 1.0)) / float(cfg.grid.width), 0.05, 0.34))
                _ = (span_x, span_y)
            else:
                lu, lv, label_angle_deg, label_span_uv = 0.5, 0.5, 0.0, 0.08
        else:
            lu, lv, label_angle_deg, label_span_uv = 0.5, 0.5, 0.0, 0.08

        p_meta = provinces_by_id.get(pid, {})
        cap = p_meta.get("capital_coords", {})
        cx, cy = cfg.wgs84_to_laea(float(cap.get("lon", 24.0)), float(cap.get("lat", 38.5)))
        cu, cv = cfg.grid.laea_to_uv(cx, cy)

        # Sample procedural terrain statistics
        if px_count > 0:
            mean_elev = float(np.mean(elev[mask]))
            max_elev = float(np.max(elev[mask]))
            mean_fert = float(np.mean(fertility[mask]))
            mean_for = float(np.mean(forest[mask]))
            mean_pas = float(np.mean(pasture[mask]))
            mean_pass = float(np.mean(passability[mask]))
            mean_water = float(np.mean(water_avail[mask]))
        else:
            mean_elev = max_elev = mean_fert = mean_for = mean_pas = mean_pass = mean_water = 0.0

        coastal_ratio = coastal_px / max(px_count, 1)
        fishing_potential = round(min(1.0, coastal_ratio * 6.0), 3) if is_coastal_actual else 0.0
        mineral_potential = round(min(1.0, 0.25 + max(0.0, mean_elev / 1200.0) * 0.75), 3)
        trade_potential = round(min(1.0, 0.35 + (0.45 if is_coastal_actual else 0.0) + 0.2 * mean_pass), 3)

        # Compute dominant biome & biome distribution for this province
        biome_shares: dict[str, float] = {}
        dominant_biome = "mediterranean_hills"
        if px_count > 0:
            bvals, bcounts = np.unique(biome_grid[mask], return_counts=True)
            best_cnt = -1
            for bv, bc in zip(bvals, bcounts):
                bi = int(bv)
                if 0 <= bi < len(BIOME_IDS):
                    bname = BIOME_IDS[bi]
                    biome_shares[bname] = round(float(bc) / float(px_count), 3)
                    if int(bc) > best_cnt:
                        best_cnt = int(bc)
                        dominant_biome = bname

        territories_list.append(
            {
                "id": pid,
                "numeric_id": nid,
                "province_name": row["province_name"],
                "country_name": row["country_name"],
                "capital": row["capital"],
                "color_hex": row["color_hex"],
                "is_coastal_expected": bool(row["is_coastal_expected"]),
                "is_coastal_actual": is_coastal_actual,
                "dominant_biome": dominant_biome,
                "biome_shares": biome_shares,
                "land_neighbors_actual": sorted(land_adj.get(pid, [])),
                "game_neighbors": p_meta.get("neighbors", []),
                "area_km2": round(px_count * px_area_km2, 2),
                "capital_uv": [round(cu, 5), round(cv, 5)],
                "label_uv": [round(lu, 5), round(lv, 5)],
                "label_angle_deg": round(label_angle_deg, 2),
                "label_span_uv": round(label_span_uv, 4),
                "valid_from": -800,
                "valid_to": -400,
                "boundary_status": row["boundary_status"],
                "locked_boundary": bool(row["locked_boundary"]),
                "confidence": float(row["confidence"]),
                "terrain_stats": {
                    "mean_elevation_m": round(mean_elev, 1),
                    "max_elevation_m": round(max_elev, 1),
                    "fertility": round(mean_fert, 3),
                    "forest_cover": round(mean_for, 3),
                    "pasture": round(mean_pas, 3),
                    "passability": round(mean_pass, 3),
                    "water_availability": round(mean_water, 3),
                    "fishing_potential": fishing_potential,
                    "mineral_potential": mineral_potential,
                    "trade_potential": trade_potential,
                },
            }
        )

    terr_payload = {
        "total_provinces": len(territories_list),
        "timeline": build_chronology_metadata(cfg),
        "provinces": territories_list,
    }
    terr_path = cfg.godot_data_dir / "territories.json"
    terr_path.write_text(json.dumps(terr_payload, ensure_ascii=False, indent=2), encoding="utf-8")

    # Enrich settlements.json with sampled real elevation & province ID from heightmap
    settle_in = cfg.output_dir / "settlements.json"
    settle_out = cfg.godot_data_dir / "settlements.json"
    if settle_in.exists():
        sdata = json.loads(settle_in.read_text(encoding="utf-8"))
        for entry in sdata.get("cities", []) + sdata.get("capitals", []):
            col, r = cfg.grid.laea_to_pixel(entry["x_laea"], entry["y_laea"])
            ri = int(np.clip(round(r), 0, cfg.grid.height - 1))
            ci = int(np.clip(round(col), 0, cfg.grid.width - 1))
            entry["elevation_m"] = round(float(elev[ri, ci]), 1)
            entry["sampled_territory_numeric_id"] = int(id_map[ri, ci])
        settle_out.write_text(json.dumps(sdata, ensure_ascii=False, indent=2), encoding="utf-8")

    # Export mini-provinces database (subprovinces.json) with biome metadata
    sub_tif = cfg.intermediate_dir / "subprovince_id_map.tif"
    sub_meta_path = cfg.intermediate_dir / "subprovinces_meta.json"
    sub_out_path = cfg.godot_data_dir / "subprovinces.json"
    if sub_tif.exists() and sub_meta_path.exists():
        with rasterio.open(sub_tif) as sds:
            sub_arr = sds.read(1)
        sub_list = json.loads(sub_meta_path.read_text(encoding="utf-8")).get("subprovinces", [])
        for sp in sub_list:
            snid = int(sp["numeric_id"])
            smask = sub_arr == snid
            spx = int(np.sum(smask))
            dom_bio = "mediterranean_hills"
            if spx > 0:
                bv, bc = np.unique(biome_grid[smask], return_counts=True)
                best_i = int(bv[int(np.argmax(bc))])
                if 0 <= best_i < len(BIOME_IDS):
                    dom_bio = BIOME_IDS[best_i]
            sp["dominant_biome"] = dom_bio
        sub_out_path.write_text(
            json.dumps({"total_subprovinces": len(sub_list), "subprovinces": sub_list}, ensure_ascii=False, indent=2),
            encoding="utf-8",
        )

    logger.info("Exported Godot databases: map_config.json, territories.json, subprovinces.json, settlements.json")
    return {
        "map_config": map_cfg_path,
        "territories": terr_path,
        "subprovinces": sub_out_path,
        "settlements": settle_out,
    }
