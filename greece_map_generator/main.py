"""CLI entrypoint for the PreHistory: Greece procedural map generator."""

from __future__ import annotations

import argparse
import logging
import os
import sys
from pathlib import Path

# Prevent external PostGIS/OSGeo PROJ_LIB from conflicting with pyproj/rasterio's proj.db
try:
    import pyproj as _pyproj

    _proj_dir = _pyproj.datadir.get_data_dir()
    os.environ["PROJ_DATA"] = _proj_dir
    os.environ["PROJ_LIB"] = _proj_dir
except Exception:
    pass

# Ensure package root is importable when invoked as `python main.py`
sys.path.insert(0, str(Path(__file__).resolve().parent))

from core.config import GeneratorConfig, setup_logging
from exporters.export_database import export_godot_databases
from exporters.export_geometry import export_vector_layers
from exporters.export_heightmap import export_heightmaps
from exporters.export_id_map import export_territory_id_maps
from exporters.export_textures import export_relief_textures
from historical.ancient_roads import build_ancient_roads
from historical.regions import get_province_definitions
from historical.road_network import build_road_network
from historical.settlements import build_settlements
from processors.bathymetry import build_bathymetry_and_merged_heightmap
from processors.coastline import build_coastline_and_land_mask
from processors.elevation import build_land_elevation
from processors.import_data import run_import
from processors.rivers import build_hydrography
from processors.terrain_analysis import compute_terrain_analysis
from territories.boundaries import apply_manual_overrides
from territories.cost_map import build_cost_maps
from territories.polygon_tools import vectorize_and_clean_territories
from territories.subprovinces import generate_subprovinces
from territories.weighted_voronoi import generate_weighted_voronoi_territories
from validation.check_historical_data import write_validation_report

logger = logging.getLogger("greece_map_generator.cli")


def run_stage(stage: str, cfg: GeneratorConfig, dem_product: str, force_import: bool, dijkstra_size: int) -> None:
    if stage in ("import", "all"):
        logger.info("=== STAGE: import ===")
        run_import(cfg, dem_product=dem_product, force=force_import)

    if stage in ("geography", "all"):
        logger.info("=== STAGE: geography ===")
        build_coastline_and_land_mask(cfg)
        build_hydrography(cfg)

    if stage in ("terrain", "all"):
        logger.info("=== STAGE: terrain ===")
        build_land_elevation(cfg)
        build_bathymetry_and_merged_heightmap(cfg)
        compute_terrain_analysis(cfg)

    if stage in ("historical", "all"):
        logger.info("=== STAGE: historical ===")
        get_province_definitions(cfg)
        build_settlements(cfg)
        build_ancient_roads(cfg)

    gdf = None
    if stage in ("territories", "all"):
        logger.info("=== STAGE: territories ===")
        build_cost_maps(cfg)
        generate_weighted_voronoi_territories(cfg, dijkstra_size=dijkstra_size)
        gdf = vectorize_and_clean_territories(cfg)
        gdf = apply_manual_overrides(gdf, cfg)
        # Save intermediate cleaned territories so --stage export can run independently
        gdf.to_file(cfg.intermediate_dir / "territories_cleaned_laea.gpkg", driver="GPKG")

    if stage in ("export", "all"):
        logger.info("=== STAGE: export ===")
        if gdf is None:
            import geopandas as gpd

            cleaned_path = cfg.intermediate_dir / "territories_cleaned_laea.gpkg"
            if not cleaned_path.exists():
                raise FileNotFoundError("Cleaned territories missing. Run --stage territories first.")
            gdf = gpd.read_file(cleaned_path)

        export_heightmaps(cfg)
        export_relief_textures(cfg)
        export_territory_id_maps(gdf, cfg)
        generate_subprovinces(cfg)
        export_territory_id_maps(gdf, cfg)
        build_road_network(cfg)
        export_vector_layers(gdf, cfg)
        export_godot_databases(gdf, cfg)
        report = write_validation_report(cfg)
        logger.info("Validation report written (all_passed=%s).", report["all_passed"])


def main() -> int:
    setup_logging()
    parser = argparse.ArgumentParser(description="PreHistory: Greece Procedural Map Generator")
    parser.add_argument(
        "--stage",
        choices=["import", "geography", "terrain", "historical", "territories", "export", "all"],
        default="all",
        help="Pipeline stage to execute.",
    )
    parser.add_argument(
        "--dem-product",
        choices=["glo90", "glo30"],
        default="glo90",
        help="Copernicus DEM product resolution (glo90=90m fast, glo30=30m ultra-high-res).",
    )
    parser.add_argument("--force-import", action="store_true", help="Re-download existing source files.")
    parser.add_argument("--dijkstra-size", type=int, default=1024, help="Dijkstra solver grid size.")
    args = parser.parse_args()

    cfg = GeneratorConfig()
    logger.info(
        "Initialized config: grid=%dx%d, pixel=%.1fm, CRS=%s",
        cfg.grid.width,
        cfg.grid.height,
        cfg.grid.pixel_width_m,
        cfg.projection["target_crs"],
    )
    run_stage(args.stage, cfg, args.dem_product, args.force_import, args.dijkstra_size)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
