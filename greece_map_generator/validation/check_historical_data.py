"""Validate control points (Athens, Sparta, Olympus, etc.) and historical timeline (-800..-400)."""

from __future__ import annotations

import json
from typing import Any

import numpy as np
import rasterio

from core.config import GeneratorConfig


def run_historical_checks(cfg: GeneratorConfig) -> dict[str, Any]:
    with rasterio.open(cfg.output_dir / "heightmap.tif") as ds:
        elev = ds.read(1).astype(np.float32)
    with rasterio.open(cfg.intermediate_dir / "land_mask.tif") as ds:
        land = ds.read(1) > 0
    with rasterio.open(cfg.output_dir / "territory_id_map.tif") as ds:
        id_map = ds.read(1)

    nid_to_id = {int(p["numeric_id"]): p["id"] for p in cfg.get_merged_provinces()}
    results = []
    all_ok = True

    for cp in cfg.generation_settings.get("control_points", []):
        x, y = cfg.wgs84_to_laea(float(cp["lon"]), float(cp["lat"]))
        col, row = cfg.grid.laea_to_pixel(x, y)
        ri = int(np.clip(round(row), 0, cfg.grid.height - 1))
        ci = int(np.clip(round(col), 0, cfg.grid.width - 1))

        is_land = bool(land[ri, ci])
        sampled_elev = float(elev[ri, ci])
        nid = int(id_map[ri, ci])
        actual_prov = nid_to_id.get(nid, "sea")

        # Note: Mount Olympus peak pixel might sit 1-2 px away from exact point due to 450m grid
        if "min_elevation_m" in cp:
            r0, r1 = max(0, ri - 3), min(cfg.grid.height, ri + 4)
            c0, c1 = max(0, ci - 3), min(cfg.grid.width, ci + 4)
            peak_elev = float(np.max(elev[r0:r1, c0:c1]))
        else:
            peak_elev = sampled_elev

        ok = True
        if cp.get("expect_land", True) and not is_land:
            ok = False
        if "expected_province" in cp and actual_prov != cp["expected_province"]:
            ok = False
        if "min_elevation_m" in cp and peak_elev < float(cp["min_elevation_m"]):
            ok = False

        if not ok:
            all_ok = False
        results.append(
            {
                "name": cp["name"],
                "name_ru": cp.get("name_ru", cp["name"]),
                "lat": cp["lat"],
                "lon": cp["lon"],
                "is_land": is_land,
                "elevation_m": round(peak_elev, 1),
                "expected_province": cp.get("expected_province"),
                "actual_province": actual_prov,
                "passed": ok,
            }
        )

    # Also check all canonical cities from settlements.json
    city_mismatches = []
    settle_path = cfg.godot_data_dir / "settlements.json"
    if settle_path.exists():
        sdata = json.loads(settle_path.read_text(encoding="utf-8"))
        for c in sdata.get("cities", []):
            actual_p = nid_to_id.get(int(c.get("sampled_territory_numeric_id", 0)), "sea")
            if actual_p != c["province_id"]:
                city_mismatches.append({
                    "city": c["name"],
                    "expected": c["province_id"],
                    "actual": actual_p,
                })
                all_ok = False

    return {
        "control_points": results,
        "city_mismatches": city_mismatches,
        "timeline": cfg.generation_settings["timeline"],
        "passed": all_ok,
    }


def write_validation_report(cfg: GeneratorConfig) -> dict[str, Any]:
    from validation.check_coastline import run_coastline_checks
    from validation.check_terrain import run_terrain_checks
    from validation.check_topology import run_topology_checks

    report = {
        "coastline": run_coastline_checks(cfg),
        "terrain": run_terrain_checks(cfg),
        "topology": run_topology_checks(cfg),
        "historical": run_historical_checks(cfg),
    }
    report["all_passed"] = all(section.get("passed", False) for section in report.values())

    for out_path in (cfg.output_dir / "validation_report.json", cfg.godot_data_dir / "validation_report.json"):
        out_path.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    return report
