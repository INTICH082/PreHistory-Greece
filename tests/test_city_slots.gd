extends Node

## End-to-end test running inside SceneTree with autoloads GameData & GameState.

func _ready() -> void:
	if GameData.provinces.size() != 15 or GameData.cities.size() != 37:
		push_error("Expected 15 provinces and 37 cities, got %d / %d" % [GameData.provinces.size(), GameData.cities.size()])
		get_tree().quit(1)
		return

	if GameData.get_province_cities("sparta").size() != 1 or GameData.get_province_cities("phocis").size() != 1:
		push_error("Sparta and Phocis should have 1 city")
		get_tree().quit(1)
		return
	if GameData.get_province_cities("ionia").size() != 4:
		push_error("Ionia should have 4 cities")
		get_tree().quit(1)
		return

	GameState.start_new_game("attica")
	if GameState.get_city_max_slots("athens") != 6 or GameState.get_city_free_slots("athens") != 6:
		push_error("Unexpected Athens slot count")
		get_tree().quit(1)
		return

	var res: Dictionary = GameState.start_construction_in_city("attica", "athens", "farm")
	if not bool(res.get("ok", false)):
		push_error("Failed to start farm construction in Athens: %s" % str(res))
		get_tree().quit(1)
		return

	if GameState.get_city_used_slots("athens") != 1 or GameState.get_city_free_slots("athens") != 5:
		push_error("Athens slot should be reserved during construction")
		get_tree().quit(1)
		return

	GameState.end_player_turn()
	if GameState.get_city_building_level("athens", "farm") != 1:
		push_error("Farm level should be 1 after 1 turn")
		get_tree().quit(1)
		return

	# Give extra production for upgrade test and verify upgrade reuses the occupied slot
	GameState.countries["attica"]["resources"]["production"] = 100
	var upg: Dictionary = GameState.start_construction_in_city("attica", "athens", "farm")
	if not bool(upg.get("ok", false)) or GameState.get_city_used_slots("athens") != 1:
		push_error("Upgrade should reuse existing slot: %s" % str(upg))
		get_tree().quit(1)
		return

	var map_scene: PackedScene = load("res://scenes/map/world_map.tscn")
	var map_inst: Node = map_scene.instantiate()
	get_tree().root.add_child.call_deferred(map_inst)
	await get_tree().process_frame
	await get_tree().process_frame

	# Verify biomes and all 7 map modes switch cleanly without errors
	if GameData.biomes.size() != 6:
		push_error("Expected 6 biomes in GameData")
		get_tree().quit(1)
		return
	var mtn_fx: Dictionary = GameState.get_biome_modifiers("mountain_ridge")
	if float(mtn_fx.get("defender_mod", 0.0)) <= 0.0 or float(mtn_fx.get("attacker_mod", 0.0)) >= 0.0:
		push_error("Mountain ridge biome modifiers missing")
		get_tree().quit(1)
		return

	var tm: TerritoryManager = map_inst.get_node("MapLayers/TerritoryManager") as TerritoryManager
	for mode_id in ["political", "diplomacy", "empire", "resources", "army", "government", "biomes"]:
		tm.set_map_mode(mode_id)
		if tm.get_map_mode_legend(mode_id).is_empty():
			push_error("Empty legend for map mode %s" % mode_id)
			get_tree().quit(1)
			return

	print("E2E test PASSED: 15 provinces, 37 cities, 6 biomes, 7 map modes & world_map.tscn ok.")
	get_tree().quit(0)
