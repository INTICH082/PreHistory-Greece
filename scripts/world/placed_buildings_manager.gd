class_name PlacedBuildingsManager
extends Node3D

## Manages custom 3D placed Greek architectural buildings on the map,
## including selection rings, terrain height snapping, fog visibility, and JSON persistence.

const BuildingLibType = preload("res://scripts/world/building_assets_library.gd")

var coords: MapCoordinates
var terrain_manager: TerrainManager
var territory_manager: TerritoryManager
var lib: BuildingLibType = BuildingLibType.new()

var entries: Array[Dictionary] = []
var selected_id: String = ""
var _nodes_by_id: Dictionary = {} # id -> { "root": Node3D, "ring": MeshInstance3D }
var _next_seq: int = 1
var _ignore_fog: bool = false
var _sel_ring_mesh: ArrayMesh
var _sel_ring_mat: StandardMaterial3D


func setup(p_coords: MapCoordinates, p_terrain: TerrainManager, p_terr: TerritoryManager) -> void:
	coords = p_coords
	terrain_manager = p_terrain
	territory_manager = p_terr
	lib.ensure_built()
	_ensure_ring_res()


func set_ignore_fog(ignore: bool) -> void:
	if _ignore_fog != ignore:
		_ignore_fog = ignore
		refresh_visibility()


func _ensure_ring_res() -> void:
	if _sel_ring_mesh != null:
		return
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var segs := 32
	var r_in := 3.2
	var r_out := 3.8
	for i in range(segs):
		var a0 := (float(i) / float(segs)) * TAU
		var a1 := (float(i + 1) / float(segs)) * TAU
		var c0 := Vector3(cos(a0), 0.0, sin(a0))
		var c1 := Vector3(cos(a1), 0.0, sin(a1))
		verts.append(c0 * r_in); verts.append(c0 * r_out); verts.append(c1 * r_out)
		verts.append(c0 * r_in); verts.append(c1 * r_out); verts.append(c1 * r_in)
		for _k in range(6):
			norms.append(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	_sel_ring_mesh = ArrayMesh.new()
	_sel_ring_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	_sel_ring_mat = StandardMaterial3D.new()
	_sel_ring_mat.albedo_color = Color(0.98, 0.84, 0.36, 0.92)
	_sel_ring_mat.emission_enabled = true
	_sel_ring_mat.emission = Color(0.95, 0.78, 0.25)
	_sel_ring_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_sel_ring_mat.cull_mode = BaseMaterial3D.CULL_DISABLED


func add_building(btype: String, uv: Vector2, rot_deg: float = 0.0, scale_val: float = -1.0, custom_id: String = "") -> Dictionary:
	var def := lib.get_def(btype)
	var sc := float(def.get("default_scale", 1.0)) if scale_val <= 0.0 else scale_val
	var bid := custom_id if not custom_id.is_empty() else "bld_%d_%d" % [Time.get_ticks_msec() % 100000, _next_seq]
	_next_seq += 1
	var entry := {
		"id": bid,
		"type": str(def["id"]),
		"u": clampf(uv.x, 0.0, 1.0),
		"v": clampf(uv.y, 0.0, 1.0),
		"rot_deg": rot_deg,
		"scale": clampf(sc, 0.3, 4.0),
	}
	entries.append(entry)
	_spawn_node(entry)
	return entry


func remove_building(bid: String) -> bool:
	for i in range(entries.size()):
		if str(entries[i]["id"]) == bid:
			entries.remove_at(i)
			if _nodes_by_id.has(bid):
				var root := (_nodes_by_id[bid] as Dictionary).get("root") as Node
				if is_instance_valid(root):
					root.queue_free()
				_nodes_by_id.erase(bid)
			if selected_id == bid:
				selected_id = ""
			return true
	return false


func get_building(bid: String) -> Dictionary:
	for e in entries:
		if str(e["id"]) == bid:
			return e
	return {}


func update_building(bid: String, uv: Vector2, rot_deg: float, scale_val: float) -> void:
	for i in range(entries.size()):
		if str(entries[i]["id"]) == bid:
			entries[i]["u"] = clampf(uv.x, 0.0, 1.0)
			entries[i]["v"] = clampf(uv.y, 0.0, 1.0)
			entries[i]["rot_deg"] = rot_deg
			entries[i]["scale"] = clampf(scale_val, 0.3, 4.0)
			_sync_node_transform(entries[i])
			return


func set_selected(bid: String) -> void:
	selected_id = bid
	for k in _nodes_by_id.keys():
		var ring := (_nodes_by_id[k] as Dictionary).get("ring") as MeshInstance3D
		if ring != null:
			ring.visible = (str(k) == selected_id)


func pick_building_near_uv(uv: Vector2, max_dist_uv: float = 0.016) -> String:
	var best_id := ""
	var best_d := max_dist_uv
	for e in entries:
		var buv := Vector2(float(e["u"]), float(e["v"]))
		var d := uv.distance_to(buv)
		if d < best_d:
			best_d = d
			best_id = str(e["id"])
	return best_id


func clear_all() -> void:
	entries.clear()
	selected_id = ""
	for k in _nodes_by_id.keys():
		var root := (_nodes_by_id[k] as Dictionary).get("root") as Node
		if is_instance_valid(root):
			root.queue_free()
	_nodes_by_id.clear()


func serialize_all() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e in entries:
		out.append(e.duplicate(true))
	return out


func restore_all(data: Array) -> void:
	clear_all()
	for e_var in data:
		if typeof(e_var) == TYPE_DICTIONARY:
			var e: Dictionary = (e_var as Dictionary).duplicate(true)
			entries.append(e)
			_spawn_node(e)


func refresh_heights() -> void:
	for e in entries:
		_sync_node_transform(e)


func refresh_visibility() -> void:
	var gs_node: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	var check_fog := (not _ignore_fog) and gs_node != null and bool(gs_node.get("is_game_active")) and territory_manager != null
	for e in entries:
		var bid := str(e["id"])
		var rec: Dictionary = _nodes_by_id.get(bid, {})
		var root := rec.get("root") as Node3D
		if root == null:
			continue
		if check_fog:
			root.visible = territory_manager.is_uv_visible(Vector2(float(e["u"]), float(e["v"])), 0.34)
		else:
			root.visible = true


func _spawn_node(e: Dictionary) -> void:
	if coords == null or terrain_manager == null:
		return
	var bid := str(e["id"])
	var btype := str(e["type"])

	var root := Node3D.new()
	root.name = "Placed_%s" % bid
	add_child(root)

	var mi := MeshInstance3D.new()
	mi.mesh = lib.get_mesh(btype)
	root.add_child(mi)

	var ring := MeshInstance3D.new()
	ring.mesh = _sel_ring_mesh
	ring.material_override = _sel_ring_mat
	ring.position = Vector3(0.0, 0.25, 0.0)
	ring.visible = (bid == selected_id)
	root.add_child(ring)

	_nodes_by_id[bid] = {"root": root, "ring": ring}
	_sync_node_transform(e)


func _sync_node_transform(e: Dictionary) -> void:
	if coords == null or terrain_manager == null:
		return
	var bid := str(e["id"])
	var rec: Dictionary = _nodes_by_id.get(bid, {})
	var root := rec.get("root") as Node3D
	if root == null:
		return
	var u := float(e["u"])
	var v := float(e["v"])
	var xz := coords.uv_to_world_xz(u, v)
	var wy := maxf(terrain_manager.sample_world_y(u, v), 0.0)
	var sc := float(e.get("scale", 1.0))
	root.position = Vector3(xz.x, wy + 0.08, xz.y)
	root.rotation = Vector3(0.0, deg_to_rad(float(e.get("rot_deg", 0.0))), 0.0)
	root.scale = Vector3(sc, sc, sc)


func save_to_file(path: String) -> bool:
	var f := FileAccess.open(ProjectSettings.globalize_path(path), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify({"buildings": entries}, "  "))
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
	restore_all((parsed as Dictionary).get("buildings", []))
	return true
