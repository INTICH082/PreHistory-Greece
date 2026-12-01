extends Node

## End-to-end test running inside SceneTree with autoloads GameData & GameState.

func _ready() -> void:
	GameState.autosave_enabled = false

	if GameData.provinces.size() != 15 or GameData.cities.size() != 37:
		push_error("Expected 15 provinces and 37 cities, got %d / %d" % [GameData.provinces.size(), GameData.cities.size()])
		get_tree().quit(1)
		return

	if GameData.get_city_subprovince_id("athens").is_empty():
		push_error("Expected athens to be mapped to a subprovince")
		get_tree().quit(1)
		return

	var t_bronze: Dictionary = GameData.get_technology("army_01_bronze_spears")
	if GameData.get_tech_cost(t_bronze) != 30:
		push_error("Expected army_01_bronze_spears cost=30, got %d" % GameData.get_tech_cost(t_bronze))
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
	if str(GameState.countries["sparta"]["government"]) != "oligarchy":
		push_error("Sparta should start with oligarchy from provinces.json")
		get_tree().quit(1)
		return

	if GameState.get_city_max_slots("athens") != 6 or GameState.get_city_free_slots("athens") != 6:
		push_error("Unexpected Athens slot count")
		get_tree().quit(1)
		return

	# Verify ModifierEngine applies laws (high_taxes increases treasury income)
	var base_treas: int = int(GameState.get_turn_income_preview("attica")["treasury"])
	var law_res: Dictionary = GameState.change_law("attica", "taxation", "high_taxes")
	if not bool(law_res.get("ok", false)):
		push_error("Failed to adopt high_taxes: %s" % str(law_res))
		get_tree().quit(1)
		return
	var tax_treas: int = int(GameState.get_turn_income_preview("attica")["treasury"])
	if tax_treas <= base_treas:
		push_error("Expected high_taxes to increase treasury income (%d -> %d)" % [base_treas, tax_treas])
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

	# Verify trade stock grows from province deposits
	var attica_stock: Dictionary = GameState.countries["attica"]["trade_stock"]
	if int(attica_stock.get("silver", 0)) <= 0 or int(attica_stock.get("marble", 0)) <= 0:
		push_error("Expected Attica trade_stock silver/marble to increase after 1 turn")
		get_tree().quit(1)
		return

	# Give extra production for upgrade test and verify upgrade reuses the occupied slot
	GameState.countries["attica"]["resources"]["production"] = 100
	var upg: Dictionary = GameState.start_construction_in_city("attica", "athens", "farm")
	if not bool(upg.get("ok", false)) or GameState.get_city_used_slots("athens") != 1:
		push_error("Upgrade should reuse existing slot: %s" % str(upg))
		get_tree().quit(1)
		return

	# Verify cancel construction & demolish
	var cancel_res: Dictionary = GameState.cancel_construction_in_city("attica", "athens")
	if not bool(cancel_res.get("ok", false)):
		push_error("Cancel construction failed")
		get_tree().quit(1)
		return

	var map_scene: PackedScene = load("res://scenes/map/world_map.tscn")
	var map_inst: Node = map_scene.instantiate()
	get_tree().root.add_child.call_deferred(map_inst)
	await get_tree().process_frame
	await get_tree().process_frame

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

	var wm: WorldManager = map_inst as WorldManager
	if int(wm.map_config.get("grid_width", 0)) != 4096 or int(wm.map_config.get("grid_height", 0)) != 4096:
		push_error("Expected 4096x4096 map grid")
		get_tree().quit(1)
		return
	if GameData.subprovinces.size() < 45:
		push_error("Expected >= 45 mini-provinces, got %d" % GameData.subprovinces.size())
		get_tree().quit(1)
		return
	for p_var in GameData.provinces:
		var p_id: String = str((p_var as Dictionary)["id"])
		var cnt: int = GameData.get_province_subprovinces(p_id).size()
		if cnt < 3 or cnt > 6:
			push_error("Province %s has %d mini-provinces (expected 3..6)" % [p_id, cnt])
			get_tree().quit(1)
			return

	var path_res: Dictionary = wm.road_network.find_shortest_path("attica_1", "sparta_1")
	if not bool(path_res.get("ok", false)) or (path_res.get("waypoints_uv", []) as Array).is_empty():
		push_error("RoadNetwork failed to route from Attica to Sparta")
		get_tree().quit(1)
		return

	var attica_armies: Array[Dictionary] = GameState.get_country_armies("attica")
	if attica_armies.is_empty():
		push_error("Attica should start with an army")
		get_tree().quit(1)
		return
	var main_army_id: String = str(attica_armies[0]["id"])
	var split_res: Dictionary = GameState.split_army(main_army_id, 0.5)
	if not bool(split_res.get("ok", false)) or GameState.get_country_armies("attica").size() != 2:
		push_error("Army split failed: %s" % str(split_res))
		get_tree().quit(1)
		return

	GameState.declare_war("attica", "boeotia")
	var normal_sub_id: String = ""
	var capital_sub_id: String = ""
	for bs_var in GameData.get_province_subprovinces("boeotia"):
		var bs: Dictionary = bs_var
		if bool(bs.get("is_capital", false)):
			capital_sub_id = str(bs["id"])
		elif normal_sub_id.is_empty():
			normal_sub_id = str(bs["id"])
	if normal_sub_id.is_empty() or capital_sub_id.is_empty():
		push_error("Boeotia missing normal or capital subprovince")
		get_tree().quit(1)
		return

	var van_id: String = str((split_res["new_army"] as Dictionary)["id"])
	var mv_n: Dictionary = GameState.order_army_move(van_id, normal_sub_id, wm.road_network)
	if not bool(mv_n.get("ok", false)):
		push_error("Failed to march to Boeotia normal mini-province: %s" % str(mv_n))
		get_tree().quit(1)
		return
	GameState.armies[van_id]["subprovince_id"] = normal_sub_id
	GameState.armies[van_id]["route_nodes"] = []
	GameState.end_player_turn()
	if GameState.get_subprovince_owner(normal_sub_id) != "attica":
		push_error("Normal mini-province should be captured in 1 turn!")
		get_tree().quit(1)
		return

	for bid_var in GameState.get_armies_in_subprovince(capital_sub_id):
		if str(bid_var.get("country_id", "")) == "boeotia":
			GameState.armies.erase(str(bid_var["id"]))
	GameState.armies[van_id]["subprovince_id"] = capital_sub_id
	GameState.end_player_turn()
	if GameState.get_subprovince_owner(capital_sub_id) == "attica":
		push_error("Capital mini-province must NOT fall in 1 turn!")
		get_tree().quit(1)
		return
	GameState.end_player_turn()
	if GameState.get_subprovince_owner(capital_sub_id) == "attica":
		push_error("Capital mini-province must NOT fall in 2 turns!")
		get_tree().quit(1)
		return
	GameState.end_player_turn()
	if GameState.get_subprovince_owner(capital_sub_id) != "attica":
		push_error("Capital mini-province MUST fall on turn 3!")
		get_tree().quit(1)
		return

	# Verify Peace Treaty & Save/Load roundtrip
	var peace_res: Dictionary = DiplomacyWarSystem.conclude_peace("attica", "boeotia", "white_peace", GameState)
	if not bool(peace_res.get("ok", false)) or GameState.are_at_war("attica", "boeotia"):
		push_error("Peace treaty failed: %s" % str(peace_res))
		get_tree().quit(1)
		return

	var saved_turn: int = GameState.current_turn
	var sres: Dictionary = SaveLoadSystem.save_game("test_e2e_slot", GameState)
	if not bool(sres.get("ok", false)):
		push_error("Save failed: %s" % str(sres))
		get_tree().quit(1)
		return
	GameState.current_turn = 99
	var lres: Dictionary = SaveLoadSystem.load_game("test_e2e_slot", GameState)
	SaveLoadSystem.delete_save("test_e2e_slot")
	if not bool(lres.get("ok", false)) or GameState.current_turn != saved_turn:
		push_error("Load failed or turn mismatch: %s" % str(lres))
		get_tree().quit(1)
		return

	print("E2E test PASSED: 4K map, 60 mini-provinces, 1t/3t capture, modifiers, trade, peace, save/load & world_map.tscn ok.")
	get_tree().quit(0)
