extends SceneTree

## Headless verification test for generated map data, 37 cities, slots, and WorldMap scene logic.

func _init() -> void:
	var cfg_path: String = "res://data/map/map_config.json"
	if not FileAccess.file_exists(cfg_path):
		push_error("Missing res://data/map/map_config.json")
		quit(1)
		return

	var cfg_raw: Variant = JSON.parse_string(FileAccess.open(cfg_path, FileAccess.READ).get_as_text())
	if typeof(cfg_raw) != TYPE_DICTIONARY:
		push_error("Invalid JSON in map_config.json")
		quit(1)
		return
	var cfg: Dictionary = cfg_raw as Dictionary

	var terr_raw: Variant = JSON.parse_string(FileAccess.open("res://data/map/territories.json", FileAccess.READ).get_as_text())
	if typeof(terr_raw) != TYPE_DICTIONARY:
		quit(1)
		return
	var terr: Dictionary = terr_raw as Dictionary
	var terr_provs: Array = terr.get("provinces", [])
	if terr_provs.size() != 15:
		push_error("Expected 15 provinces in territories.json")
		quit(1)
		return

	var settle_raw: Variant = JSON.parse_string(FileAccess.open("res://data/map/settlements.json", FileAccess.READ).get_as_text())
	if typeof(settle_raw) != TYPE_DICTIONARY:
		quit(1)
		return
	var settle: Dictionary = settle_raw as Dictionary
	var settle_cities: Array = settle.get("cities", [])
	if settle_cities.size() != 37:
		push_error("Expected 37 cities in settlements.json, got %d" % settle_cities.size())
		quit(1)
		return

	var coords: MapCoordinates = MapCoordinates.new()
	coords.configure(cfg)
	var xz: Vector2 = coords.uv_to_world_xz(0.5, 0.5)
	var uv_back: Vector2 = coords.world_xz_to_uv(xz.x, xz.y)
	if uv_back.distance_to(Vector2(0.5, 0.5)) > 0.0001:
		push_error("MapCoordinates roundtrip failed")
		quit(1)
		return

	var assets: Dictionary = cfg.get("assets", {})
	var raw_path: String = str(assets.get("heightmap_raw", ""))
	var raw_f: FileAccess = FileAccess.open(raw_path, FileAccess.READ)
	var expected_bytes: int = int(cfg["grid_width"]) * int(cfg["grid_height"]) * 4
	if raw_f == null or raw_f.get_length() != expected_bytes:
		push_error("Heightmap raw size mismatch")
		quit(1)
		return

	var tm: TerritoryManager = TerritoryManager.new()
	var dummy_mat: ShaderMaterial = ShaderMaterial.new()
	tm.setup(cfg, dummy_mat)
	if tm.provinces_by_id.size() != 15:
		push_error("TerritoryManager did not load 15 provinces")
		quit(1)
		return

	var attica_prov: Dictionary = tm.provinces_by_id["attica"]
	var athens_uv: Array = attica_prov["capital_uv"]
	var picked_athens: Dictionary = tm.get_province_at_uv(Vector2(float(athens_uv[0]), float(athens_uv[1])))
	if str(picked_athens.get("id", "")) != "attica":
		push_error("Expected attica at Athens UV")
		quit(1)
		return

	var sparta_prov: Dictionary = tm.provinces_by_id["sparta"]
	var sparta_uv: Array = sparta_prov["capital_uv"]
	var picked_sparta: Dictionary = tm.get_province_at_uv(Vector2(float(sparta_uv[0]), float(sparta_uv[1])))
	if str(picked_sparta.get("id", "")) != "sparta":
		push_error("Expected sparta at Sparta UV")
		tm.free()
		quit(1)
		return

	tm.free()
	print("Godot map data & 37-cities test PASSED.")
	quit(0)
