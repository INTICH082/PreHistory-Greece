"""Unit and integration smoke tests for config, projection, and 15-province consistency."""

from __future__ import annotations

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from core.config import GeneratorConfig


def test_15_provinces_alignment() -> None:
    cfg = GeneratorConfig()
    merged = cfg.get_merged_provinces()
    assert len(merged) == 15, f"Expected 15 provinces, got {len(merged)}"

    ids = {p["id"] for p in merged}
    expected_ids = {
        "attica",
        "sparta",
        "laconia",
        "epirus",
        "macedonia",
        "crete",
        "thessaly",
        "argolis",
        "corinthia",
        "boeotia",
        "messenia",
        "ionia",
        "rhodes",
        "phocis",
        "chalcidice_thrace",
    }
    assert ids == expected_ids, f"Mismatch in province IDs: {ids ^ expected_ids}"

    sparta = next(p for p in merged if p["id"] == "sparta")
    assert sparta["is_coastal"] is False, "Sparta must remain non-coastal per data/provinces.json"
    assert sparta["force_landlocked"] is True

    # Check LAEA roundtrip accuracy at Athens
    x, y = cfg.wgs84_to_laea(23.7257, 37.9715)
    lon2, lat2 = cfg.laea_to_wgs84(x, y)
    assert abs(lon2 - 23.7257) < 1e-6
    assert abs(lat2 - 37.9715) < 1e-6

    # Check control points fall inside grid bounds
    for cp in cfg.generation_settings["control_points"]:
        cx, cy = cfg.wgs84_to_laea(float(cp["lon"]), float(cp["lat"]))
        col, row = cfg.grid.laea_to_pixel(cx, cy)
        assert 0 <= col < cfg.grid.width, f"Control point {cp['name']} X out of grid"
        assert 0 <= row < cfg.grid.height, f"Control point {cp['name']} Y out of grid"

    print("test_15_provinces_alignment PASSED")


if __name__ == "__main__":
    test_15_provinces_alignment()
