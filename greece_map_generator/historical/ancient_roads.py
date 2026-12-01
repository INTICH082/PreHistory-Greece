"""Ancient roads processing from AWMC geodata."""

from __future__ import annotations

import logging
from pathlib import Path

import geopandas as gpd

from core.config import GeneratorConfig
from processors.reproject import clip_and_reproject_vector

logger = logging.getLogger(__name__)


def build_ancient_roads(cfg: GeneratorConfig) -> Path:
    """Clip and reproject AWMC ancient roads into LAEA."""
    roads_src = cfg.source_data_dir / "awmc" / "ba_roads.geojson"
    out_path = cfg.intermediate_dir / "ancient_roads_laea.geojson"

    if not roads_src.exists():
        logger.warning("AWMC roads file not found at %s; creating empty roads layer.", roads_src)
        empty = gpd.GeoDataFrame({"name": [], "geometry": []}, crs=cfg.target_crs)
        empty.to_file(out_path, driver="GeoJSON")
        return out_path

    gdf = gpd.read_file(roads_src)
    reproj = clip_and_reproject_vector(gdf, cfg)
    reproj.to_file(out_path, driver="GeoJSON")
    logger.info("Ancient roads processed: %d segments in Greece bounds.", len(reproj))
    return out_path
