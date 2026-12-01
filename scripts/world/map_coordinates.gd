class_name MapCoordinates
extends RefCounted

## Converts between UV [0..1], LAEA meters, pixel indices, and Godot 3D world coordinates.

var grid_width: int = 2048
var grid_height: int = 2048
var laea_xmin: float = -480000.0
var laea_xmax: float = 480000.0
var laea_ymin: float = -480000.0
var laea_ymax: float = 480000.0
var world_scale_m_per_unit: float = 1000.0
var world_width: float = 960.0
var world_height: float = 960.0


func configure(map_config: Dictionary) -> void:
	grid_width = int(map_config.get("grid_width", 2048))
	grid_height = int(map_config.get("grid_height", 2048))
	var bounds: Dictionary = map_config.get("laea_bounds_m", {})
	laea_xmin = float(bounds.get("xmin", -480000.0))
	laea_xmax = float(bounds.get("xmax", 480000.0))
	laea_ymin = float(bounds.get("ymin", -480000.0))
	laea_ymax = float(bounds.get("ymax", 480000.0))
	world_scale_m_per_unit = float(map_config.get("godot_world_scale_m_per_unit", 1000.0))
	world_width = (laea_xmax - laea_xmin) / world_scale_m_per_unit
	world_height = (laea_ymax - laea_ymin) / world_scale_m_per_unit


func uv_to_world_xz(u: float, v: float) -> Vector2:
	var x := (u - 0.5) * world_width
	var z := (v - 0.5) * world_height
	return Vector2(x, z)


func world_xz_to_uv(x: float, z: float) -> Vector2:
	var u := (x / world_width) + 0.5
	var v := (z / world_height) + 0.5
	return Vector2(u, v)


func uv_to_laea(u: float, v: float) -> Vector2:
	var lx := laea_xmin + u * (laea_xmax - laea_xmin)
	var ly := laea_ymax - v * (laea_ymax - laea_ymin)
	return Vector2(lx, ly)


func meters_to_world_y(elev_m: float) -> float:
	# Gentle, readable 2.5D relief scale so mountains stay clear without obscuring zoomed-in gameplay
	return (elev_m / world_scale_m_per_unit) * 4.2
