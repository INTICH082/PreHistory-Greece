"""Download and manual-import adapter for real open geographic and historical datasets."""

from __future__ import annotations

import json
import logging
import zipfile
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import requests
import numpy as np

from core.config import GeneratorConfig

logger = logging.getLogger(__name__)

NATURAL_EARTH_BASE = "https://naciscdn.org/naturalearth/10m/physical"
NATURAL_EARTH_FILES = [
    "ne_10m_land.zip",
    "ne_10m_minor_islands.zip",
    "ne_10m_coastline.zip",
    "ne_10m_rivers_lake_centerlines.zip",
    "ne_10m_rivers_europe.zip",
    "ne_10m_lakes.zip",
    "ne_10m_lakes_europe.zip",
]

PLEIADES_PLACES_URL = "https://atlantides.org/downloads/pleiades/dumps/pleiades-places-latest.csv.gz"
ETOPO2022_ERDDAP_BASE = "https://coastwatch.pfeg.noaa.gov/erddap/griddap/ETOPO_2022_v1_15s.nc"
AWMC_CANDIDATES = {
    "ba_roads.geojson": [
        "https://raw.githubusercontent.com/AWMC/geodata/master/Cultural-Data/roads/roads.geojson",
    ],
    "inland_water.geojson": [
        "https://raw.githubusercontent.com/AWMC/geodata/master/Physical%20Data/inland_water/inland-water-OSM.geojson",
    ],
}


def _download_file(url: str, dest: Path, timeout: int = 60) -> tuple[bool, str]:
    """Stream-download a URL to disk atomically."""
    dest.parent.mkdir(parents=True, exist_ok=True)
    tmp_path = dest.with_suffix(dest.suffix + ".part")
    try:
        with requests.get(url, stream=True, timeout=timeout) as resp:
            if resp.status_code == 404:
                return False, "404"
            resp.raise_for_status()
            with tmp_path.open("wb") as fh:
                for chunk in resp.iter_content(chunk_size=65536):
                    if chunk:
                        fh.write(chunk)
        tmp_path.replace(dest)
        return True, "ok"
    except Exception as exc:
        if tmp_path.exists():
            tmp_path.unlink(missing_ok=True)
        return False, str(exc)


def _extract_zip(zip_path: Path, extract_dir: Path) -> None:
    extract_dir.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(zip_path, "r") as zf:
        zf.extractall(extract_dir)


def import_natural_earth(cfg: GeneratorConfig, force: bool = False) -> dict[str, Any]:
    ne_dir = cfg.source_data_dir / "natural_earth"
    ne_dir.mkdir(parents=True, exist_ok=True)
    downloaded: list[str] = []
    missing: list[str] = []

    for filename in NATURAL_EARTH_FILES:
        zip_path = ne_dir / filename
        stem_dir = ne_dir / filename.replace(".zip", "")
        if not force and stem_dir.exists() and any(stem_dir.glob("*.shp")):
            downloaded.append(filename)
            continue
        if force or not zip_path.exists():
            url = f"{NATURAL_EARTH_BASE}/{filename}"
            logger.info("Downloading Natural Earth %s ...", filename)
            ok, msg = _download_file(url, zip_path, timeout=90)
            if not ok:
                logger.warning("Failed to download %s: %s", filename, msg)
                missing.append(filename)
                continue
        _extract_zip(zip_path, stem_dir)
        downloaded.append(filename)

    return {
        "name": "Natural Earth 1:10m Physical Vectors (Land, Minor Islands, Coastline, Rivers, Lakes)",
        "url": "https://www.naturalearthdata.com/downloads/10m-physical-vectors/",
        "version": "5.1.1 / 1:10m",
        "license": "Public Domain (CC0)",
        "status": "available" if len(downloaded) >= 3 else "partial_or_missing",
        "files_present": downloaded,
        "files_missing": missing,
        "downloaded_at": datetime.now(timezone.utc).isoformat(),
    }


def import_copernicus_dem(
    cfg: GeneratorConfig,
    product: str = "glo90",
    force: bool = False,
    max_workers: int = 6,
) -> dict[str, Any]:
    """Download Copernicus DEM 1x1 deg COG GeoTIFF tiles covering map bounds."""
    dem_dir = cfg.source_data_dir / "copernicus"
    dem_dir.mkdir(parents=True, exist_ok=True)

    # Check if user placed manual Copernicus DEM tiles already
    existing_manual = list(dem_dir.glob("*.tif"))
    if existing_manual and not force and not any("Copernicus_DSM" in p.name for p in existing_manual):
        return {
            "name": "Copernicus DEM (Manual Local GeoTIFFs)",
            "url": "https://dataspace.copernicus.eu/",
            "version": "Manual local tiles",
            "license": "Copernicus DEM License (Free and Open)",
            "status": "available_manual",
            "tile_count": len(existing_manual),
            "downloaded_at": datetime.now(timezone.utc).isoformat(),
        }

    if product == "glo30":
        bucket_url = "https://copernicus-dem-30m.s3.eu-central-1.amazonaws.com"
        arc_tag = "10"
        version_label = "GLO-30 (30m)"
    else:
        bucket_url = "https://copernicus-dem-90m.s3.amazonaws.com"
        arc_tag = "30"
        version_label = "GLO-90 (90m)"

    b = cfg.map_bounds["bounds_wgs84"]
    lat_start = int(np.floor(float(b["lat_min"])))
    lat_end = int(np.floor(float(b["lat_max"])))
    lon_start = int(np.floor(float(b["lon_min"])))
    lon_end = int(np.floor(float(b["lon_max"])))

    tasks: list[tuple[str, Path]] = []
    for lat in range(lat_start, lat_end + 1):
        ns = "N" if lat >= 0 else "S"
        for lon in range(lon_start, lon_end + 1):
            ew = "E" if lon >= 0 else "W"
            tile_id = f"Copernicus_DSM_COG_{arc_tag}_{ns}{abs(lat):02d}_00_{ew}{abs(lon):03d}_00_DEM"
            dest = dem_dir / f"{tile_id}.tif"
            if not force and dest.exists() and dest.stat().st_size > 1000:
                continue
            # Also skip known pure-ocean marker files
            ocean_marker = dem_dir / f"{tile_id}.ocean_tile"
            if not force and ocean_marker.exists():
                continue
            url = f"{bucket_url}/{tile_id}/{tile_id}.tif"
            tasks.append((url, dest))

    downloaded = 0
    ocean_tiles = 0
    errors: list[str] = []

    if tasks:
        logger.info("Fetching %d Copernicus DEM %s tiles ...", len(tasks), version_label)
        with ThreadPoolExecutor(max_workers=max_workers) as pool:
            fut_map = {pool.submit(_download_file, url, dest, 60): (url, dest) for url, dest in tasks}
            for fut in as_completed(fut_map):
                url, dest = fut_map[fut]
                ok, msg = fut.result()
                if ok:
                    downloaded += 1
                elif msg == "404":
                    ocean_tiles += 1
                    dest.with_suffix(".ocean_tile").write_text("sea-only tile (404 on S3)\n", encoding="utf-8")
                else:
                    errors.append(f"{dest.name}: {msg}")

    all_tifs = sorted(dem_dir.glob("*.tif"))
    logger.info(
        "Copernicus DEM ready: %d GeoTIFF tiles on disk (%d newly fetched, %d sea-only skipped).",
        len(all_tifs),
        downloaded,
        ocean_tiles,
    )
    return {
        "name": f"Copernicus DEM {version_label}",
        "url": "https://dataspace.copernicus.eu/explore-data/data-collections/copernicus-contributing-missions/collections-description/COP-DEM",
        "mirror_url": bucket_url,
        "version": version_label,
        "license": "Copernicus DEM License (Free and Open, attribution required)",
        "status": "available" if all_tifs else "missing",
        "tile_count": len(all_tifs),
        "errors": errors[:10],
        "downloaded_at": datetime.now(timezone.utc).isoformat(),
    }


def import_bathymetry(cfg: GeneratorConfig, force: bool = False) -> dict[str, Any]:
    """Check for manual GEBCO 2026 file or fetch open ETOPO 2022 (GEBCO-derived) NetCDF subset."""
    gebco_dir = cfg.source_data_dir / "gebco"
    gebco_dir.mkdir(parents=True, exist_ok=True)

    # Prefer user-supplied GEBCO 2026 NetCDF/GeoTIFF if present
    manual_gebco = [
        p
        for p in sorted(gebco_dir.glob("*"))
        if p.suffix.lower() in (".nc", ".tif", ".tiff")
        and not p.name.startswith("etopo2022_")
    ]
    if manual_gebco:
        return {
            "name": "GEBCO Gridded Bathymetry (Local Import)",
            "url": "https://www.gebco.net/data-products-gridded-bathymetry-data/gebco2026-grid",
            "version": manual_gebco[0].name,
            "license": "GEBCO Open Data (Public Domain / Attribution)",
            "status": "available_manual",
            "files": [p.name for p in manual_gebco],
            "downloaded_at": datetime.now(timezone.utc).isoformat(),
        }

    b = cfg.map_bounds["bounds_wgs84"]
    etopo_nc = gebco_dir / "etopo2022_greece_15s.nc"
    if not force and etopo_nc.exists() and etopo_nc.stat().st_size > 50000:
        return {
            "name": "NOAA ETOPO 2022 15-arcsec Bed Elevation (incorporating GEBCO Bathymetry)",
            "url": "https://www.ncei.noaa.gov/products/etopo-global-relief-model",
            "gebco_reference": "https://www.gebco.net/data-products-gridded-bathymetry-data/gebco2026-grid",
            "version": "ETOPO 2022 v1 15s (bed)",
            "license": "U.S. Government Work / Public Domain (CC0)",
            "status": "available",
            "files": [etopo_nc.name],
            "notes": "Drop GEBCO_2026*.nc or *.tif into source_data/gebco/ to override with GEBCO 2026 directly.",
            "downloaded_at": datetime.now(timezone.utc).isoformat(),
        }

    north = float(b["lat_max"]) + 0.5
    south = float(b["lat_min"]) - 0.5
    west = float(b["lon_min"]) - 0.5
    east = float(b["lon_max"]) + 0.5
    erddap_url = (
        f"{ETOPO2022_ERDDAP_BASE}?z[({south:.2f}):1:({north:.2f})][({west:.2f}):1:({east:.2f})]"
    )
    logger.info("Downloading bathymetry grid (ETOPO 2022 15s / GEBCO-derived via ERDDAP) ...")
    ok, msg = _download_file(erddap_url, etopo_nc, timeout=180)
    if ok and etopo_nc.stat().st_size > 50000:
        return {
            "name": "NOAA ETOPO 2022 15-arcsec Bed Elevation (incorporating GEBCO Bathymetry)",
            "url": "https://www.ncei.noaa.gov/products/etopo-global-relief-model",
            "gebco_reference": "https://www.gebco.net/data-products-gridded-bathymetry-data/gebco2026-grid",
            "version": "ETOPO 2022 v1 15s (bed)",
            "license": "Public Domain",
            "status": "available",
            "files": [etopo_nc.name],
            "downloaded_at": datetime.now(timezone.utc).isoformat(),
        }

    if etopo_nc.exists():
        etopo_nc.unlink(missing_ok=True)
    logger.warning(
        "Automatic bathymetry download failed (%s). Place GEBCO_2026*.nc or *.tif into %s for manual import.",
        msg,
        gebco_dir,
    )
    return {
        "name": "GEBCO Gridded Bathymetry",
        "url": "https://www.gebco.net/data-products-gridded-bathymetry-data/gebco2026-grid",
        "version": "GEBCO 2026",
        "license": "GEBCO Open Data",
        "status": "manual_download_required",
        "manual_target_dir": str(gebco_dir),
        "error": msg,
        "downloaded_at": datetime.now(timezone.utc).isoformat(),
    }


def import_awmc(cfg: GeneratorConfig, force: bool = False) -> dict[str, Any]:
    awmc_dir = cfg.source_data_dir / "awmc"
    awmc_dir.mkdir(parents=True, exist_ok=True)
    fetched: list[str] = []
    missing: list[str] = []

    for filename, urls in AWMC_CANDIDATES.items():
        dest = awmc_dir / filename
        if not force and dest.exists() and dest.stat().st_size > 500:
            fetched.append(filename)
            continue
        ok_any = False
        for url in urls:
            logger.info("Fetching AWMC %s from %s ...", filename, url)
            ok, _ = _download_file(url, dest, timeout=60)
            if ok:
                ok_any = True
                break
        if ok_any:
            fetched.append(filename)
        else:
            missing.append(filename)

    return {
        "name": "Ancient World Mapping Center (AWMC) Geodata",
        "url": "https://github.com/AWMC/geodata",
        "version": "master",
        "license": "ODbL / CC-BY-NC 4.0 (check AWMC repository)",
        "status": "available" if fetched else "manual_or_unavailable",
        "files_present": fetched,
        "files_missing": missing,
        "downloaded_at": datetime.now(timezone.utc).isoformat(),
    }


def import_pleiades(cfg: GeneratorConfig, force: bool = False) -> dict[str, Any]:
    pleiades_dir = cfg.source_data_dir / "pleiades"
    pleiades_dir.mkdir(parents=True, exist_ok=True)
    dest = pleiades_dir / "pleiades-places-latest.csv.gz"
    if not force and dest.exists() and dest.stat().st_size > 100000:
        return {
            "name": "Pleiades Gazetteer of Ancient Places",
            "url": "https://pleiades.stoa.org/downloads",
            "version": "latest",
            "license": "CC-BY 3.0",
            "status": "available",
            "files": [dest.name],
            "downloaded_at": datetime.now(timezone.utc).isoformat(),
        }

    logger.info("Downloading Pleiades gazetteer dump ...")
    ok, msg = _download_file(PLEIADES_PLACES_URL, dest, timeout=120)
    return {
        "name": "Pleiades Gazetteer of Ancient Places",
        "url": "https://pleiades.stoa.org/downloads",
        "version": "latest",
        "license": "CC-BY 3.0",
        "status": "available" if ok else "manual_download_required",
        "error": None if ok else msg,
        "manual_target_dir": str(pleiades_dir),
        "downloaded_at": datetime.now(timezone.utc).isoformat(),
    }


def run_import(
    cfg: GeneratorConfig,
    dem_product: str = "glo90",
    force: bool = False,
) -> dict[str, Any]:
    """Run all data source imports and write attribution.json."""
    sources = {
        "natural_earth": import_natural_earth(cfg, force=force),
        "copernicus_dem": import_copernicus_dem(cfg, product=dem_product, force=force),
        "bathymetry": import_bathymetry(cfg, force=force),
        "awmc": import_awmc(cfg, force=force),
        "pleiades": import_pleiades(cfg, force=force),
    }

    attribution = {
        "project": "PreHistory: Greece",
        "generated_at_utc": datetime.now(timezone.utc).isoformat(),
        "coordinate_reference_systems": {
            "source": cfg.projection["source_crs"],
            "target": cfg.projection["target_crs"],
        },
        "sources": sources,
    }

    for out_path in (cfg.output_dir / "attribution.json", cfg.godot_data_dir / "attribution.json"):
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(json.dumps(attribution, ensure_ascii=False, indent=2), encoding="utf-8")

    return attribution
