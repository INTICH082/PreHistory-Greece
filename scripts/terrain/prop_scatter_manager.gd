class_name PropScatterManager
extends Node3D

## Renders and manages 3D billboard nature props from Ancient_Greece_Biome_Material_Pack
## using GPU-instanced MultiMeshInstance3D layers with biome-aware auto-scatter and editor brushes.

const SPRITE_DIR := "res://assets/ancient_greece_biome_pack/Props/Sprites"
const BiomePackType = preload("res://scripts/terrain/biome_material_pack.gd")

const PROP_DEFS := [
	{"id": "pine", "file": "Mediterranean_Pine_Tree.png", "name": "Сосна", "base_size": 3.4},
	{"id": "olive", "file": "Olive_Tree.png", "name": "Олива", "base_size": 2.9},
	{"id": "fruit", "file": "Fruit_Tree.png", "name": "Фруктовое дерево", "base_size": 2.8},
	{"id": "oak", "file": "Oak_Tree.png", "name": "Дуб", "base_size": 3.2},
	{"id": "shrub", "file": "Low_Shrub.png", "name": "Кустарник", "base_size": 1.6},
	{"id": "boulder", "file": "Rock_Boulder.png", "name": "Валун", "base_size": 2.1},
	{"id": "grass", "file": "Grass_Clump.png", "name": "Трава", "base_size": 1.3},
	{"id": "stones", "file": "Small_Stones.png", "name": "Камни", "base_size": 1.3},
	{"id": "dry_scrub", "file": "Dry_Scrub.png", "name": "Сухой куст", "base_size": 1.5},
]

var coords: MapCoordinates
var terrain_manager: TerrainManager
var territory_manager: TerritoryManager

var props: Array[Dictionary] = []
var prop_textures: Dictionary = {} # prop_id -> ImageTexture
var _mm_nodes: Dictionary = {} # prop_id -> MultiMeshInstance3D
var _prop_mesh: ArrayMesh
var _prop_def_by_id: Dictionary = {}
var _ignore_fog: bool = false
var _water_img: Image
var _dirty_rebuild: bool = false


func setup(p_coords: MapCoordinates, p_terrain: TerrainManager, p_terr: TerritoryManager, map_config: Dictionary) -> void:
	coords = p_coords
	terrain_manager = p_terrain
	territory_manager = p_terr

	_prop_def_by_id.clear()
	for pd_var in PROP_DEFS:
		var pd: Dictionary = pd_var
		_prop_def_by_id[str(pd["id"])] = pd

	var assets: Dictionary = map_config.get("assets", {})
	var water_path := ProjectSettings.globalize_path(str(assets.get("water_data", "res://assets/map/water_data.png")))
	if FileAccess.file_exists(water_path):
		_water_img = Image.load_from_file(water_path)

	_build_shared_quad_mesh()
	_build_multimesh_nodes()


func set_ignore_fog(ignore: bool) -> void:
	if _ignore_fog != ignore:
		_ignore_fog = ignore
		rebuild_multimeshes()


func _build_shared_quad_mesh() -> void:
	if _prop_mesh != null:
		return
	var verts := PackedVector3Array([
		Vector3(-0.5, 0.0, 0.0),
		Vector3(0.5, 0.0, 0.0),
		Vector3(0.5, 1.0, 0.0),
		Vector3(-0.5, 0.0, 0.0),
		Vector3(0.5, 1.0, 0.0),
		Vector3(-0.5, 1.0, 0.0),
	])
	var norms := PackedVector3Array()
	for _i in range(6):
		norms.append(Vector3.UP)
	var uvs := PackedVector2Array([
		Vector2(0.0, 1.0),
		Vector2(1.0, 1.0),
		Vector2(1.0, 0.0),
		Vector2(0.0, 1.0),
		Vector2(1.0, 0.0),
		Vector2(0.0, 0.0),
	])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	_prop_mesh = ArrayMesh.new()
	_prop_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)


func _build_multimesh_nodes() -> void:
	for k in _mm_nodes.keys():
		var old_n := _mm_nodes[k] as Node
		if is_instance_valid(old_n):
			old_n.queue_free()
	_mm_nodes.clear()
	prop_textures.clear()

	for pd_var in PROP_DEFS:
		var pd: Dictionary = pd_var
		var pid: String = str(pd["id"])
		var abs_path := ProjectSettings.globalize_path("%s/%s" % [SPRITE_DIR, str(pd["file"])])
		if not FileAccess.file_exists(abs_path):
			continue
		var img := Image.load_from_file(abs_path)
		if img == null:
			continue
		img.generate_mipmaps()
		var tex := ImageTexture.create_from_image(img)
		prop_textures[pid] = tex

		var mat := StandardMaterial3D.new()
		mat.albedo_texture = tex
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		mat.alpha_scissor_threshold = 0.42
		mat.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		mat.billboard_keep_scale = true
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		mat.roughness = 0.88
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
		mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS

		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _prop_mesh
		mm.instance_count = 0

		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Props_%s" % pid
		mmi.multimesh = mm
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		_mm_nodes[pid] = mmi


func auto_scatter_from_splats(biome_pack: BiomePackType, cities: Array, target_count: int = 2200, seed_val: int = 800400) -> void:
	props.clear()
	if biome_pack == null or coords == null or terrain_manager == null:
		rebuild_multimeshes()
		return

	var rng := RandomNumberGenerator.new()
	rng.seed = seed_val

	var city_uvs: Array[Vector2] = []
	for c_var in cities:
		var c: Dictionary = c_var
		city_uvs.append(Vector2(float(c.get("u", 0.5)), float(c.get("v", 0.5))))

	var ww := _water_img.get_width() if _water_img != null else 0
	var wh := _water_img.get_height() if _water_img != null else 0

	var attempts := 0
	var max_attempts := target_count * 7
	while props.size() < target_count and attempts < max_attempts:
		attempts += 1
		var u := rng.randf_range(0.03, 0.97)
		var v := rng.randf_range(0.03, 0.97)

		# Must be land
		var coast_sdf := 0.7
		if _water_img != null:
			var wx := clampi(int(u * float(ww)), 0, ww - 1)
			var wy := clampi(int(v * float(wh)), 0, wh - 1)
			coast_sdf = _water_img.get_pixel(wx, wy).b
		if coast_sdf < 0.512:
			continue

		var elev := terrain_manager.sample_elevation_m(u, v)
		if elev < 2.0:
			continue

		# Keep clear of city cores
		var near_city := false
		for cuv in city_uvs:
			if cuv.distance_squared_to(Vector2(u, v)) < 0.00016:
				near_city = true
				break
		if near_city:
			continue

		var slot := biome_pack.get_dominant_biome_slot_at_uv(Vector2(u, v))
		var ptype := _pick_prop_for_biome_slot(slot, coast_sdf, rng)
		if ptype.is_empty():
			continue

		var sc := rng.randf_range(0.82, 1.24)
		props.append({
			"type": ptype,
			"u": snappedf(u, 0.00001),
			"v": snappedf(v, 0.00001),
			"scale": snappedf(sc, 0.01),
		})

	rebuild_multimeshes()


func _pick_prop_for_biome_slot(slot: int, coast_sdf: float, rng: RandomNumberGenerator) -> String:
	var r := rng.randf()
	match slot:
		0: # 01_Plains -> sparse grass & small stones
			if r < 0.50: return "grass"
			if r < 0.72: return "stones"
			if r < 0.86: return "shrub"
			return ""
		1: # 02_Sandy_Coast -> stones & dry scrub (keep trees off immediate beach)
			if coast_sdf < 0.528:
				return "stones" if r < 0.6 else "dry_scrub"
			if r < 0.45: return "dry_scrub"
			if r < 0.80: return "stones"
			return "grass"
		2: # 03_Forested_Highlands -> dense pines, oaks, shrubs
			if r < 0.44: return "pine"
			if r < 0.76: return "oak"
			if r < 0.92: return "shrub"
			return "boulder"
		3: # 04_Olive_Groves -> olive & fruit trees
			if r < 0.56: return "olive"
			if r < 0.80: return "fruit"
			if r < 0.94: return "grass"
			return "shrub"
		4: # 05_Mountains -> boulders & stones
			if r < 0.58: return "boulder"
			if r < 0.84: return "stones"
			if r < 0.94: return "dry_scrub"
			return "pine"
		5: # 06_Hills -> shrubs, grass, occasional olive/dry scrub
			if r < 0.34: return "shrub"
			if r < 0.62: return "grass"
			if r < 0.78: return "olive"
			if r < 0.90: return "dry_scrub"
			return "stones"
	return "grass"


func add_prop(prop_type: String, uv: Vector2, scale_val: float = 1.0) -> void:
	if not _prop_def_by_id.has(prop_type):
		return
	props.append({
		"type": prop_type,
		"u": clampf(uv.x, 0.0, 1.0),
		"v": clampf(uv.y, 0.0, 1.0),
		"scale": clampf(scale_val, 0.35, 3.0),
	})
	rebuild_multimeshes()


func scatter_brush(prop_type: String, uv: Vector2, radius_uv: float, count: int = 6, min_scale: float = 0.8, max_scale: float = 1.25) -> int:
	if not _prop_def_by_id.has(prop_type):
		return 0
	var added := 0
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var ww := _water_img.get_width() if _water_img != null else 0
	var wh := _water_img.get_height() if _water_img != null else 0

	for _i in range(count * 3):
		if added >= count:
			break
		var ang := rng.randf_range(0.0, TAU)
		var dist := sqrt(rng.randf()) * radius_uv
		var pu := clampf(uv.x + cos(ang) * dist, 0.005, 0.995)
		var pv := clampf(uv.y + sin(ang) * dist, 0.005, 0.995)
		if _water_img != null:
			var wx := clampi(int(pu * float(ww)), 0, ww - 1)
			var wy := clampi(int(pv * float(wh)), 0, wh - 1)
			if _water_img.get_pixel(wx, wy).b < 0.502:
				continue
		props.append({
			"type": prop_type,
			"u": pu,
			"v": pv,
			"scale": rng.randf_range(min_scale, max_scale),
		})
		added += 1

	if added > 0:
		rebuild_multimeshes()
	return added


func erase_brush(uv: Vector2, radius_uv: float) -> int:
	var r_sq := radius_uv * radius_uv
	var removed := 0
	for i in range(props.size() - 1, -1, -1):
		var p: Dictionary = props[i]
		var du := float(p["u"]) - uv.x
		var dv := float(p["v"]) - uv.y
		if du * du + dv * dv <= r_sq:
			props.remove_at(i)
			removed += 1
	if removed > 0:
		rebuild_multimeshes()
	return removed


func clear_all() -> void:
	props.clear()
	rebuild_multimeshes()


func rebuild_multimeshes() -> void:
	if coords == null or terrain_manager == null:
		return

	var grouped: Dictionary = {}
	for pd_var in PROP_DEFS:
		grouped[str((pd_var as Dictionary)["id"])] = []

	var gs_node: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	var check_fog := (not _ignore_fog) and gs_node != null and bool(gs_node.get("is_game_active")) and territory_manager != null
	for p_var in props:
		var p: Dictionary = p_var
		var pid: String = str(p.get("type", ""))
		if not grouped.has(pid):
			continue
		var u := float(p.get("u", 0.5))
		var v := float(p.get("v", 0.5))
		if check_fog and not territory_manager.is_uv_visible(Vector2(u, v), 0.34):
			continue
		(grouped[pid] as Array).append(p)

	for pid_var in grouped.keys():
		var pid: String = str(pid_var)
		var mmi: MultiMeshInstance3D = _mm_nodes.get(pid) as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null:
			continue
		var arr: Array = grouped[pid]
		var mm := mmi.multimesh
		mm.instance_count = arr.size()
		var base_sz := float((_prop_def_by_id.get(pid, {}) as Dictionary).get("base_size", 2.0))
		for i in range(arr.size()):
			var p: Dictionary = arr[i]
			var u := float(p["u"])
			var v := float(p["v"])
			var sc := float(p.get("scale", 1.0)) * base_sz
			var xz := coords.uv_to_world_xz(u, v)
			var wy := maxf(terrain_manager.sample_world_y(u, v), 0.0)
			var xf := Transform3D(Basis.IDENTITY.scaled(Vector3(sc, sc, sc)), Vector3(xz.x, wy + 0.04, xz.y))
			mm.set_instance_transform(i, xf)


func save_to_file(path: String) -> bool:
	var f := FileAccess.open(ProjectSettings.globalize_path(path), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"props": props}))
	return true


func load_from_file(path: String) -> bool:
	var abs_p := ProjectSettings.globalize_path(path)
	if not FileAccess.file_exists(path) and not FileAccess.file_exists(abs_p):
		return false
	var f := FileAccess.open(abs_p, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var arr: Array = (parsed as Dictionary).get("props", [])
	props.clear()
	for item_var in arr:
		if typeof(item_var) == TYPE_DICTIONARY:
			props.append(item_var as Dictionary)
	rebuild_multimeshes()
	return true
