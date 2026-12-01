"""Chronology helper aligned with PreHistory: Greece (-800 to -400, continuous 200 turns)."""

from __future__ import annotations

from typing import Any

from core.config import GeneratorConfig


def build_chronology_metadata(cfg: GeneratorConfig) -> dict[str, Any]:
    """Build chronology metadata without artificial era splits (per GDD)."""
    tl = cfg.generation_settings["timeline"]
    return {
        "valid_from": int(tl["start_year"]),
        "valid_to": int(tl["end_year"]),
        "total_turns": int(tl["total_turns"]),
        "years_per_turn": int(tl["years_per_turn"]),
        "has_era_splits": bool(tl.get("has_era_splits", False)),
        "periods": [
            {
                "id": "prehistory_greece_continuous",
                "name": "Древняя Греция (800–400 гг. до н.э.)",
                "valid_from": int(tl["start_year"]),
                "valid_to": int(tl["end_year"]),
                "note": "Единая непрерывная кампания из 200 ходов (1 ход = 2 года) без деления на эпохи.",
            }
        ],
    }
