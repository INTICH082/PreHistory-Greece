"""Configuration loader, canonical LAEA grid specification, and logging setup."""

from __future__ import annotations

import json
import logging
from dataclasses import dataclass
from pathlib import Path
from typing import Any

import numpy as np
from pyproj import CRS, Transformer
from rasterio.transform import Affine, from_bounds


def setup_logging(level: int = logging.INFO) -> logging.Logger:
    """Configure root logger for the generator CLI."""
    logging.basicConfig(
        level=level,
        format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
        datefmt="%H:%M:%S",
    )
    return logging.getLogger("greece_map_generator")


@dataclass(frozen=True)
class GridSpec:
    """Canonical projected raster grid shared across all map layers."""

    crs_proj4: str
    width: int
    height: int
    xmin: float
    ymin: float
    xmax: float
    ymax: float
    transform: Affine

    @property
    def pixel_width_m(self) -> float:
        return (self.xmax - self.xmin) / self.width

    @property
    def pixel_height_m(self) -> float:
        return (self.ymax - self.ymin) / self.height

    def laea_to_pixel(self, x: float, y: float) -> tuple[float, float]:
        """Convert projected LAEA (x, y) meters to fractional (col, row)."""
        col, row = ~self.transform * (x, y)
        return float(col), float(row)

    def pixel_to_laea(self, col: float, row: float) -> tuple[float, float]:
        """Convert fractional (col, row) to projected LAEA (x, y) meters."""
        x, y = self.transform * (col, row)
        return float(x), float(y)

    def laea_to_uv(self, x: float, y: float) -> tuple[float, float]:
        """Convert LAEA (x, y) to Godot top-left UV in [0, 1]."""
        u = (x - self.xmin) / (self.xmax - self.xmin)
        v = (self.ymax - y) / (self.ymax - self.ymin)
        return float(u), float(v)


class GeneratorConfig:
    """Centralized access to generator configurations and shared transformers."""

    def __init__(self, base_dir: Path | None = None) -> None:
        self.base_dir = (base_dir or Path(__file__).resolve().parents[1]).resolve()
        self.project_root = self.base_dir.parent
        self.config_dir = self.base_dir / "config"
        self.source_data_dir = self.base_dir / "source_data"
        self.intermediate_dir = self.base_dir / "intermediate"
        self.output_dir = self.base_dir / "output"
        self.godot_data_dir = self.project_root / "data" / "map"
        self.godot_assets_dir = self.project_root / "assets" / "map"

        for d in (
            self.source_data_dir,
            self.intermediate_dir,
            self.output_dir,
            self.godot_data_dir,
            self.godot_assets_dir,
        ):
            d.mkdir(parents=True, exist_ok=True)

        self.map_bounds = self._load_json(self.config_dir / "map_bounds.json")
        self.projection = self._load_json(self.config_dir / "projection.json")
        self.terrain_settings = self._load_json(self.config_dir / "terrain_settings.json")
        self.generation_settings = self._load_json(self.config_dir / "generation_settings.json")
        self.provinces_geo = self._load_json(self.config_dir / "provinces_15_geo.json")

        prov_rel = self.map_bounds.get("provinces_source_file", "../data/provinces.json")
        self.game_provinces_path = (self.base_dir / prov_rel).resolve()
        self.game_provinces = self._load_json(self.game_provinces_path)

        overrides_rel = self.generation_settings.get(
            "manual_overrides_file", "config/manual_overrides.json"
        )
        self.manual_overrides_path = (self.base_dir / overrides_rel).resolve()
        self.manual_overrides = (
            self._load_json(self.manual_overrides_path)
            if self.manual_overrides_path.exists()
            else {"locked_boundaries": [], "vertex_edits": {}, "island_reassignments": {}}
        )

        self.source_crs = CRS.from_user_input(self.projection["source_crs"])
        self.target_crs = CRS.from_user_input(self.projection["target_crs"])
        self.to_laea = Transformer.from_crs(self.source_crs, self.target_crs, always_xy=True)
        self.to_wgs84 = Transformer.from_crs(self.target_crs, self.source_crs, always_xy=True)

        self.grid = self._build_grid_spec()

    @staticmethod
    def _load_json(path: Path) -> dict[str, Any]:
        with path.open("r", encoding="utf-8") as fh:
            return json.load(fh)

    def _build_grid_spec(self) -> GridSpec:
        b = self.map_bounds["bounds_wgs84"]
        lon_min, lon_max = float(b["lon_min"]), float(b["lon_max"])
        lat_min, lat_max = float(b["lat_min"]), float(b["lat_max"])

        # Sample perimeter densely so LAEA curvature is fully enclosed.
        n_samples = 64
        lons = np.concatenate(
            [
                np.linspace(lon_min, lon_max, n_samples),
                np.full(n_samples, lon_max),
                np.linspace(lon_max, lon_min, n_samples),
                np.full(n_samples, lon_min),
            ]
        )
        lats = np.concatenate(
            [
                np.full(n_samples, lat_min),
                np.linspace(lat_min, lat_max, n_samples),
                np.full(n_samples, lat_max),
                np.linspace(lat_max, lat_min, n_samples),
            ]
        )
        xs, ys = self.to_laea.transform(lons, lats)
        pad = float(self.projection.get("pad_meters", 15000.0))
        xmin = float(np.min(xs)) - pad
        xmax = float(np.max(xs)) + pad
        ymin = float(np.min(ys)) - pad
        ymax = float(np.max(ys)) + pad

        if self.projection.get("force_square_extent", True):
            cx = 0.5 * (xmin + xmax)
            cy = 0.5 * (ymin + ymax)
            half_span = 0.5 * max(xmax - xmin, ymax - ymin)
            xmin, xmax = cx - half_span, cx + half_span
            ymin, ymax = cy - half_span, cy + half_span

        width = int(self.terrain_settings.get("grid_width", 2048))
        height = int(self.terrain_settings.get("grid_height", 2048))
        transform = from_bounds(xmin, ymin, xmax, ymax, width, height)

        return GridSpec(
            crs_proj4=self.projection["target_crs"],
            width=width,
            height=height,
            xmin=xmin,
            ymin=ymin,
            xmax=xmax,
            ymax=ymax,
            transform=transform,
        )

    def wgs84_to_laea(self, lon: float, lat: float) -> tuple[float, float]:
        x, y = self.to_laea.transform(lon, lat)
        return float(x), float(y)

    def laea_to_wgs84(self, x: float, y: float) -> tuple[float, float]:
        lon, lat = self.to_wgs84.transform(x, y)
        return float(lon), float(lat)

    def get_merged_provinces(self) -> list[dict[str, Any]]:
        """Merge canonical 15 game provinces from data/provinces.json with geo anchors."""
        geo_by_id = {p["id"]: p for p in self.provinces_geo.get("provinces", [])}
        merged: list[dict[str, Any]] = []
        for idx, gp in enumerate(self.game_provinces.get("provinces", []), start=1):
            pid = gp["id"]
            geo = geo_by_id.get(pid, {})
            entry = dict(gp)
            entry["numeric_id"] = int(geo.get("numeric_id", idx))
            entry["color_hex"] = geo.get("color_hex", "#888888")
            entry["capital_coords"] = geo.get("capital_coords", {})
            entry["capital_name_en"] = geo.get("capital_name_en", gp.get("capital", pid))
            entry["importance"] = int(geo.get("importance", 80))
            entry["expansion_weight"] = float(geo.get("expansion_weight", 1.0))
            entry["max_land_radius_km"] = float(geo.get("max_land_radius_km", 120.0))
            entry["force_landlocked"] = bool(
                geo.get("force_landlocked", not gp.get("is_coastal", True))
            )
            entry["sub_seeds"] = geo.get("sub_seeds", [])
            merged.append(entry)
        return merged
