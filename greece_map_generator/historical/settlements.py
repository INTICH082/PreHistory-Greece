"""Pleiades gazetteer filtering and canonical 15-capital settlement extraction."""

from __future__ import annotations

import csv
import gzip
import json
import logging
from pathlib import Path
from typing import Any

import geopandas as gpd
from shapely.geometry import Point

from core.config import GeneratorConfig

logger = logging.getLogger(__name__)


def _parse_int_or_none(raw: str | None) -> int | None:
    if not raw:
        return None
    try:
        return int(float(raw))
    except ValueError:
        return None


def _parse_float_or_none(raw: str | None) -> float | None:
    if not raw:
        return None
    try:
        return float(raw)
    except ValueError:
        return None


def extract_pleiades_places(cfg: GeneratorConfig) -> list[dict[str, Any]]:
    """Filter Pleiades places dump to Greece bounds and classical/archaic window."""
    dump_path = cfg.source_data_dir / "pleiades" / "pleiades-places-latest.csv.gz"
    if not dump_path.exists():
        logger.warning("Pleiades dump not found at %s; skipping Pleiades enrichment.", dump_path)
        return []

    b = cfg.map_bounds["bounds_wgs84"]
    lon_min, lon_max = float(b["lon_min"]), float(b["lon_max"])
    lat_min, lat_max = float(b["lat_min"]), float(b["lat_max"])
    t_start = int(cfg.generation_settings["timeline"]["start_year"])
    t_end = int(cfg.generation_settings["timeline"]["end_year"])

    places: list[dict[str, Any]] = []
    with gzip.open(dump_path, "rt", encoding="utf-8", errors="replace") as fh:
        reader = csv.DictReader(fh)
        for row in reader:
            lat = _parse_float_or_none(row.get("reprLat"))
            lon = _parse_float_or_none(row.get("reprLong"))
            if lat is None or lon is None:
                continue
            if not (lat_min <= lat <= lat_max and lon_min <= lon <= lon_max):
                continue

            min_date = _parse_int_or_none(row.get("minDate"))
            max_date = _parse_int_or_none(row.get("maxDate"))
            # Keep undated or overlapping 800 BC - 400 BC (with generous antiquity window)
            if min_date is not None and max_date is not None:
                if max_date < t_start - 400 or min_date > t_end + 200:
                    continue

            feature_types = row.get("featureTypes", "")
            if not any(
                ft in feature_types
                for ft in ("settlement", "port", "fort", "sanctuary", "temple", "mountain", "pass")
            ):
                continue

            x, y = cfg.wgs84_to_laea(lon, lat)
            u, v = cfg.grid.laea_to_uv(x, y)
            places.append(
                {
                    "pleiades_id": row.get("id", ""),
                    "title": row.get("title", ""),
                    "feature_types": [s.strip() for s in feature_types.split(",") if s.strip()],
                    "lat": lat,
                    "lon": lon,
                    "x_laea": x,
                    "y_laea": y,
                    "u": u,
                    "v": v,
                    "min_date": min_date,
                    "max_date": max_date,
                    "uri": row.get("uri", ""),
                }
            )

    logger.info("Extracted %d relevant Pleiades sites in bounds.", len(places))
    return places


def build_settlements(cfg: GeneratorConfig) -> dict[str, Any]:
    """Build all canonical cities (capitals + regional poleis) and Pleiades sites in LAEA & UV."""
    pleiades_sites = extract_pleiades_places(cfg)
    provinces = cfg.get_merged_provinces()
    prov_by_id = {p["id"]: p for p in provinces}

    cities_file = (cfg.project_root / "data" / "cities.json").resolve()
    raw_cities: list[dict[str, Any]] = []
    if cities_file.exists():
        raw_cities = json.loads(cities_file.read_text(encoding="utf-8")).get("cities", [])

    cities: list[dict[str, Any]] = []
    capitals: list[dict[str, Any]] = []

    if raw_cities:
        for c in raw_cities:
            pid = c["province_id"]
            p = prov_by_id.get(pid, {})
            lat = float(c["lat"])
            lon = float(c["lon"])
            x, y = cfg.wgs84_to_laea(lon, lat)
            u, v = cfg.grid.laea_to_uv(x, y)

            best_match = None
            best_dist = 12000.0
            for site in pleiades_sites:
                d = ((site["x_laea"] - x) ** 2 + (site["y_laea"] - y) ** 2) ** 0.5
                if d < best_dist:
                    best_dist = d
                    best_match = site

            entry = {
                "id": c["id"],
                "province_id": pid,
                "province_numeric_id": int(p.get("numeric_id", 0)),
                "name": c["name"],
                "name_en": c.get("name_en", c["name"]),
                "country_name": p.get("country_name", pid),
                "is_capital": bool(c.get("is_capital", False)),
                "kind": "capital" if c.get("is_capital", False) else "city",
                "is_coastal": bool(c.get("is_coastal", False)),
                "slots": int(c.get("slots", 3)),
                "lat": lat,
                "lon": lon,
                "x_laea": x,
                "y_laea": y,
                "u": u,
                "v": v,
                "valid_from": -800,
                "valid_to": -400,
                "pleiades_uri": best_match["uri"] if best_match else None,
                "pleiades_match_distance_m": round(best_dist, 1) if best_match else None,
            }
            cities.append(entry)
            if entry["is_capital"]:
                capitals.append(entry)
    else:
        for p in provinces:
            coords = p["capital_coords"]
            lat = float(coords["lat"])
            lon = float(coords["lon"])
            x, y = cfg.wgs84_to_laea(lon, lat)
            u, v = cfg.grid.laea_to_uv(x, y)
            capitals.append(
                {
                    "id": f"capital_{p['id']}",
                    "province_id": p["id"],
                    "province_numeric_id": p["numeric_id"],
                    "name": p["capital"],
                    "name_en": p["capital_name_en"],
                    "country_name": p["country_name"],
                    "is_capital": True,
                    "kind": "capital",
                    "is_coastal": bool(p.get("is_coastal", True)),
                    "slots": 5,
                    "lat": lat,
                    "lon": lon,
                    "x_laea": x,
                    "y_laea": y,
                    "u": u,
                    "v": v,
                    "valid_from": -800,
                    "valid_to": -400,
                    "pleiades_uri": None,
                    "pleiades_match_distance_m": None,
                }
            )
        cities = list(capitals)

    # Export GeoJSON of cities & historical settlements
    cap_gdf = gpd.GeoDataFrame(
        cities,
        geometry=[Point(c["x_laea"], c["y_laea"]) for c in cities],
        crs=cfg.target_crs,
    )
    cap_geojson = cfg.intermediate_dir / "capitals_laea.geojson"
    cap_gdf.to_file(cap_geojson, driver="GeoJSON")

    if pleiades_sites:
        filtered_sites = [
            s
            for s in pleiades_sites
            if any(k in s["feature_types"] for k in ("settlement", "port", "sanctuary", "temple", "fort"))
        ][:1200]
        sites_gdf = gpd.GeoDataFrame(
            filtered_sites,
            geometry=[Point(s["x_laea"], s["y_laea"]) for s in filtered_sites],
            crs=cfg.target_crs,
        )
        sites_gdf.to_file(cfg.intermediate_dir / "pleiades_sites_laea.geojson", driver="GeoJSON")

    payload = {
        "timeline": cfg.generation_settings["timeline"],
        "cities": cities,
        "capitals": capitals,
        "historical_sites_count": len(pleiades_sites),
        "historical_sites_sample": pleiades_sites[:250],
    }
    out_json = cfg.output_dir / "settlements.json"
    out_json.write_text(json.dumps(payload, ensure_ascii=False, indent=2), encoding="utf-8")
    return payload
