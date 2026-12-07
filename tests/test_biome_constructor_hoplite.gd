extends Node

## Comprehensive E2E test for BiomeMaterialPack, PropScatterManager,
## HopliteModelLibrary (Modular UV PBR Hoplite), PlacedBuildingsManager, and MapConstructorController.

const BiomePackType := preload("res://scripts/terrain/biome_material_pack.gd")
const BuildingLibType := preload("res://scripts/world/building_assets_library.gd")
const MapConstructorType := preload("res://scripts/editor/map_constructor.gd")

func _fail(msg: String) -> void:
	push_error(msg)
	get_tree().quit(1)

func _ready() -> void:
	GameState.autosave_enabled = false
	GameState.start_new_game("attica")

	var map_scene: PackedScene = load("res://scenes/map/world_map.tscn")
	var wm: WorldManager = map_scene.instantiate() as WorldManager
	get_tree().root.add_child.call_deferred(wm)
	await get_tree().process_frame
	await get_tree().process_frame

	# 1. Verify BiomeMaterialPack & shader wiring
	if not wm._biome_pack.is_loaded:
		_fail("BiomeMaterialPack did not load")
		return
	if not bool(wm.terrain_material.get_shader_parameter("has_biome_pack")):
		_fail("terrain_material missing has_biome_pack = true")
		return
	if wm._biome_pack.swatches.size() != 6:
		_fail("Expected 6 biome swatches")
		return

	# 2. Verify PropScatterManager loaded 2200 default props
	if wm._prop_scatter == null or wm._prop_scatter.props.size() < 1000:
		_fail("Expected pre-baked default props to load")
		return

	# 3. Verify HopliteModelLibrary & ArmyManager 3D Phalanx tokens
	if not wm.army_manager.hoplite_lib.is_loaded:
		_fail("HopliteModelLibrary failed to load GLB/PBR textures")
		return
	var sparta_pal := wm.army_manager.hoplite_lib.get_faction_palette("sparta")
	if str(sparta_pal.get("symbol", "")) != "Lambda":
		_fail("Expected Sparta palette from Faction_Palettes.json")
		return
	var attica_armies := GameState.get_country_armies("attica")
	if attica_armies.is_empty():
		_fail("Expected Attica starting army")
		return
	var aid0 := str(attica_armies[0]["id"])
	var vis0: Dictionary = wm.army_manager._army_visuals.get(aid0, {})
	if vis0.get("phalanx") == null:
		_fail("Expected HoplitePhalanx 3D node on army token")
		return

	# 4. Verify BuildingAssetsLibrary builds all 12 building meshes
	var blib := BuildingLibType.new()
	blib.ensure_built()
	for bd_var in BuildingLibType.BUILDING_DEFS:
		var bid := str((bd_var as Dictionary)["id"])
		var bm := blib.get_mesh(bid)
		if bm == null or bm.get_surface_count() == 0:
			_fail("Missing 3D mesh for building %s" % bid)
			return

	# 5. Verify MapConstructorController workflows
	wm._open_map_constructor(false)
	var mc := wm._map_constructor
	if not mc.is_active or not wm.territory_selector.disabled:
		_fail("MapConstructor did not activate properly")
		return
	if bool(wm.terrain_material.get_shader_parameter("use_fog")):
		_fail("Fog should be disabled in MapConstructor")
		return

	# 5a. Material paint + Undo
	var paint_uv := Vector2(0.475, 0.538)
	var before_slot := wm._biome_pack.get_dominant_biome_slot_at_uv(paint_uv)
	var target_slot := 1 if before_slot != 1 else 4
	mc._mat_slot = target_slot
	mc._brush_radius_uv = 0.03
	mc._brush_strength = 1.0
	mc._push_undo_splats()
	mc._apply_material_paint(paint_uv)
	if wm._biome_pack.get_dominant_biome_slot_at_uv(paint_uv) != target_slot:
		_fail("Material brush paint did not update splatmap")
		return
	mc.undo()
	if wm._biome_pack.get_dominant_biome_slot_at_uv(paint_uv) != before_slot:
		_fail("Undo did not restore splatmap")
		return

	# 5b. Building placement, rotate/scale, Undo/Redo
	mc._push_undo_buildings()
	var b_entry := wm._placed_buildings.add_building("acropolis", paint_uv, 45.0, 1.5)
	if wm._placed_buildings.entries.size() != 1:
		_fail("Expected 1 placed building")
		return
	wm._placed_buildings.update_building(str(b_entry["id"]), paint_uv, 90.0, 2.0)
	if absf(float(wm._placed_buildings.get_building(str(b_entry["id"]))["rot_deg"]) - 90.0) > 0.1:
		_fail("Building rotation update failed")
		return
	mc.undo()
	if wm._placed_buildings.entries.size() != 0:
		_fail("Undo did not remove placed building")
		return
	mc.redo()
	if wm._placed_buildings.entries.size() != 1:
		_fail("Redo did not restore placed building")
		return

	# 5c. Props scatter & erase
	var cnt_before := wm._prop_scatter.props.size()
	mc._push_undo_props()
	wm._prop_scatter.scatter_brush("olive", paint_uv, 0.02, 8, 0.9, 1.2)
	if wm._prop_scatter.props.size() <= cnt_before:
		_fail("Prop scatter brush did not add props")
		return
	mc.undo()
	if wm._prop_scatter.props.size() != cnt_before:
		_fail("Prop scatter undo failed")
		return

	# 5d. Terrain sculpt + Undo
	var elev_before := wm.terrain_manager.sample_elevation_m(paint_uv.x, paint_uv.y)
	mc._sculpt_mode = "raise"
	mc._sculpt_strength_m = 120.0
	mc._begin_terrain_undo_patch(paint_uv)
	mc._apply_terrain_sculpt(paint_uv)
	mc._commit_terrain_undo_patch()
	var elev_after := wm.terrain_manager.sample_elevation_m(paint_uv.x, paint_uv.y)
	if elev_after <= elev_before + 1.0:
		_fail("Terrain sculpt raise did not increase elevation (%f -> %f)" % [elev_before, elev_after])
		return
	mc.undo()
	var elev_undone := wm.terrain_manager.sample_elevation_m(paint_uv.x, paint_uv.y)
	if absf(elev_undone - elev_before) > 0.5:
		_fail("Terrain sculpt undo failed (%f vs %f)" % [elev_undone, elev_before])
		return
	mc._terrain_modified = false

	# 5e. Hoplite army spawn & remove in constructor
	var arm_cnt_before := GameState.armies.size()
	var spawned := GameState.spawn_constructor_army("sparta", "attica_1", paint_uv, 1500, true)
	if GameState.armies.size() != arm_cnt_before + 1:
		_fail("Constructor army spawn failed")
		return
	if wm.army_manager._army_visuals.get(str(spawned["id"]), {}).get("phalanx") == null:
		_fail("Spawned constructor Sparta army missing HoplitePhalanx visual")
		return
	GameState.remove_constructor_army(str(spawned["id"]))
	if GameState.armies.size() != arm_cnt_before:
		_fail("Constructor army remove failed")
		return

	# 5f. Save & load custom map roundtrip (preserve any existing active map pointer)
	var ptr_abs := ProjectSettings.globalize_path(MapConstructorType.ACTIVE_MAP_PTR)
	var prev_active_map := ""
	var had_prev_active := FileAccess.file_exists(ptr_abs)
	if had_prev_active:
		var pf := FileAccess.open(ptr_abs, FileAccess.READ)
		if pf != null:
			prev_active_map = pf.get_as_text()

	mc._map_name_edit.text = "test_e2e_custom_map"
	mc._on_save_pressed()
	wm._placed_buildings.clear_all()
	mc._load_custom_map("test_e2e_custom_map")
	if wm._placed_buildings.entries.size() != 1:
		_fail("Custom map load did not restore placed building")
		return
	mc._delete_custom_map("test_e2e_custom_map")
	if had_prev_active:
		var wf := FileAccess.open(ptr_abs, FileAccess.WRITE)
		if wf != null:
			wf.store_string(prev_active_map)
	elif FileAccess.file_exists(ptr_abs):
		DirAccess.remove_absolute(ptr_abs)

	mc.close()
	if mc.is_active or wm.territory_selector.disabled:
		_fail("MapConstructor did not close cleanly")
		return

	print("BiomePack + MapConstructor + Hoplite PBR E2E test PASSED.")
	get_tree().quit(0)
