class_name ArmyManager
extends Node3D

## Renders Total War-style 3D army tokens, road movement animations, and shortest-path previews.

const RoadNetworkType = preload("res://scripts/world/road_network.gd")

signal army_selected(army_id: String)

var coords: MapCoordinates
var terrain_manager: TerrainManager
var road_network: RoadNetworkType
var camera: MapCamera
var labels_parent: Control

var selected_army_id: String = ""
var _army_visuals: Dictionary = {}  # army_id -> { "root": Node3D, "badge": PanelContainer, "lbl": Label, "anim_pts": Array[Vector2], "anim_idx": int, "anim_t": float }
var _path_preview_mesh: MeshInstance3D


func setup(
	p_coords: MapCoordinates,
	p_terrain: TerrainManager,
	p_road_net: RoadNetworkType,
	p_camera: MapCamera,
	p_labels_parent: Control
) -> void:
	coords = p_coords
	terrain_manager = p_terrain
	road_network = p_road_net
	camera = p_camera
	labels_parent = p_labels_parent

	_path_preview_mesh = MeshInstance3D.new()
	_path_preview_mesh.name = "ArmyPathPreview"
	add_child(_path_preview_mesh)

	if not GameState.armies_updated.is_connected(sync_armies):
		GameState.armies_updated.connect(sync_armies)

	sync_armies()


func sync_armies() -> void:
	if coords == null or terrain_manager == null:
		return

	# Remove visuals for disbanded/merged armies
	for aid_var in _army_visuals.keys():
		var aid: String = str(aid_var)
		if not GameState.armies.has(aid):
			var old_v: Dictionary = _army_visuals[aid]
			var r_node: Node3D = old_v["root"] as Node3D
			var b_ctrl: Control = old_v["badge"] as Control
			if r_node != null:
				r_node.queue_free()
			if b_ctrl != null:
				b_ctrl.queue_free()
			_army_visuals.erase(aid)

	for aid_var in GameState.armies.keys():
		var aid: String = str(aid_var)
		var army: Dictionary = GameState.armies[aid]
		var cid: String = str(army.get("country_id", ""))
		var strength: int = int(army.get("strength", 0))
		var cur_uv_arr: Array = army.get("current_uv", [0.5, 0.5])
		var target_uv: Vector2 = Vector2(float(cur_uv_arr[0]), float(cur_uv_arr[1]))

		if not _army_visuals.has(aid):
			var token: Dictionary = _create_army_token(aid, cid, strength, target_uv)
			_army_visuals[aid] = token
		else:
			var vis: Dictionary = _army_visuals[aid]
			var lbl: Label = vis["lbl"] as Label
			if lbl != null:
				var sel_prefix: String = "⚔ " if aid == selected_army_id else ""
				lbl.text = "%s%d" % [sel_prefix, strength]
			var root_n: Node3D = vis["root"] as Node3D
			var anim_pts: Array = vis.get("anim_pts", [])
			if anim_pts.is_empty() and root_n != null:
				root_n.position = _uv_to_world_pos(target_uv)

	_update_path_preview()


func animate_army_along_points(army_id: String, waypoints: Array[Vector2]) -> void:
	if not _army_visuals.has(army_id) or waypoints.size() < 2:
		sync_armies()
		return
	var vis: Dictionary = _army_visuals[army_id]
	vis["anim_pts"] = waypoints
	vis["anim_idx"] = 0
	vis["anim_t"] = 0.0
	_army_visuals[army_id] = vis


func set_selected_army(army_id: String) -> void:
	selected_army_id = army_id
	sync_armies()
	army_selected.emit(army_id)


func pick_army_near_uv(uv: Vector2, max_dist_uv: float = 0.025) -> String:
	var best_id: String = ""
	var best_d: float = max_dist_uv
	var best_is_player: bool = false
	for aid_var in GameState.armies.keys():
		var aid: String = str(aid_var)
		var army: Dictionary = GameState.armies[aid]
		var acid: String = str(army.get("country_id", ""))
		var sub_id: String = str(army.get("subprovince_id", ""))
		var parent_pid: String = str(GameData.get_subprovince(sub_id).get("parent_province_id", ""))
		if GameState.is_game_active and acid != GameState.player_country_id and not GameState.is_province_explored(GameState.player_country_id, parent_pid):
			continue
		var uv_arr: Array = army.get("current_uv", [0.5, 0.5])
		var a_uv: Vector2 = Vector2(float(uv_arr[0]), float(uv_arr[1]))
		var d: float = uv.distance_to(a_uv)
		var is_p: bool = (acid == GameState.player_country_id)
		if d < max_dist_uv:
			if best_id.is_empty() or (is_p and not best_is_player) or (is_p == best_is_player and d < best_d):
				best_d = d
				best_id = aid
				best_is_player = is_p
	return best_id


func _create_army_token(aid: String, country_id: String, strength: int, uv: Vector2) -> Dictionary:
	var root_n: Node3D = Node3D.new()
	root_n.name = "Army_%s" % aid
	root_n.position = _uv_to_world_pos(uv)
	add_child(root_n)

	var prov_color: Color = Color(0.85, 0.25, 0.25)
	var gp: Dictionary = GameData.get_province(country_id)
	if not gp.is_empty():
		var terr_json_color: String = _get_country_color_hex(country_id)
		prov_color = Color.from_string(terr_json_color, prov_color)

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = prov_color
	mat.emission_enabled = true
	mat.emission = prov_color * 0.35
	mat.roughness = 0.35

	# Warrior / Hoplite miniature token (base pedestal + body + shield/crest)
	var base_m: CylinderMesh = CylinderMesh.new()
	base_m.top_radius = 1.9
	base_m.bottom_radius = 2.2
	base_m.height = 0.8
	var base_mi: MeshInstance3D = MeshInstance3D.new()
	base_mi.mesh = base_m
	base_mi.position = Vector3(0.0, 0.4, 0.0)
	base_mi.material_override = mat
	root_n.add_child(base_mi)

	var body_m: CapsuleMesh = CapsuleMesh.new()
	body_m.radius = 0.85
	body_m.height = 3.6
	var body_mi: MeshInstance3D = MeshInstance3D.new()
	body_mi.mesh = body_m
	body_mi.position = Vector3(0.0, 2.4, 0.0)
	body_mi.material_override = mat
	root_n.add_child(body_mi)

	var spear_m: CylinderMesh = CylinderMesh.new()
	spear_m.top_radius = 0.12
	spear_m.bottom_radius = 0.15
	spear_m.height = 6.2
	var spear_mat: StandardMaterial3D = StandardMaterial3D.new()
	spear_mat.albedo_color = Color(0.92, 0.82, 0.45)
	spear_mat.metallic = 0.5
	var spear_mi: MeshInstance3D = MeshInstance3D.new()
	spear_mi.mesh = spear_m
	spear_mi.position = Vector3(1.1, 3.2, 0.0)
	spear_mi.material_override = spear_mat
	root_n.add_child(spear_mi)

	# Floating troop strength badge
	var badge: PanelContainer = PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb: StyleBoxFlat = StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.11, 0.14, 0.90)
	sb.border_color = prov_color
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	badge.add_theme_stylebox_override("panel", sb)

	var lbl: Label = Label.new()
	lbl.text = "%d" % strength
	lbl.add_theme_font_size_override("font_size", 12)
	lbl.add_theme_color_override("font_color", Color(0.98, 0.94, 0.82))
	badge.add_child(lbl)

	if labels_parent != null:
		labels_parent.add_child(badge)

	return {
		"root": root_n,
		"badge": badge,
		"lbl": lbl,
		"anim_pts": [],
		"anim_idx": 0,
		"anim_t": 0.0,
	}


func _get_country_color_hex(country_id: String) -> String:
	var tm_map: Dictionary = {
		"attica": "#3B82F6", "sparta": "#DC2626", "laconia": "#EA580C",
		"epirus": "#16A34A", "macedonia": "#F59E0B", "crete": "#0EA5E9",
		"thessaly": "#84CC16", "argolis": "#F43F5E", "corinthia": "#A855F7",
		"boeotia": "#6366F1", "messenia": "#10B981", "ionia": "#EC4899",
		"rhodes": "#14B8A6", "phocis": "#EAB308", "chalcidice_thrace": "#D97706",
	}
	return str(tm_map.get(country_id, "#EAB308"))


func _uv_to_world_pos(uv: Vector2) -> Vector3:
	var xz: Vector2 = coords.uv_to_world_xz(uv.x, uv.y)
	var wy: float = maxf(terrain_manager.sample_world_y(uv.x, uv.y), 0.0)
	return Vector3(xz.x, wy + 0.5, xz.y)


func _update_path_preview() -> void:
	if _path_preview_mesh == null or road_network == null:
		return
	_path_preview_mesh.mesh = null
	if selected_army_id.is_empty() or not GameState.armies.has(selected_army_id):
		return
	var army: Dictionary = GameState.armies[selected_army_id]
	var route_nodes: Array = army.get("route_nodes", [])
	if route_nodes.is_empty():
		return

	var cur_sub: String = str(army.get("subprovince_id", ""))
	var pts_uv: Array[Vector2] = []
	var prev_id: String = cur_sub
	for nxt_var in route_nodes:
		var nxt_id: String = str(nxt_var)
		var seg: Array[Vector2] = road_network.get_edge_points(prev_id, nxt_id)
		for p in seg:
			pts_uv.append(p)
		prev_id = nxt_id

	if pts_uv.size() < 2:
		return

	var verts: PackedVector3Array = PackedVector3Array()
	for i in range(pts_uv.size() - 1):
		var p0: Vector3 = _uv_to_world_pos(pts_uv[i]) + Vector3(0.0, 0.7, 0.0)
		var p1: Vector3 = _uv_to_world_pos(pts_uv[i + 1]) + Vector3(0.0, 0.7, 0.0)
		verts.append(p0)
		verts.append(p1)

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.98, 0.85, 0.25, 0.95)
	_path_preview_mesh.mesh = mesh
	_path_preview_mesh.material_override = mat


func _process(delta: float) -> void:
	if camera == null or coords == null or terrain_manager == null:
		return
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	for aid_var in _army_visuals.keys():
		var aid: String = str(aid_var)
		var vis: Dictionary = _army_visuals[aid]
		var root_n: Node3D = vis["root"] as Node3D
		var badge: Control = vis["badge"] as Control
		if root_n == null or badge == null:
			continue

		var army: Dictionary = GameState.armies.get(aid, {})
		var sub_id: String = str(army.get("subprovince_id", ""))
		var sub_data: Dictionary = GameData.get_subprovince(sub_id)
		var parent_pid: String = str(sub_data.get("parent_province_id", ""))
		var explored: bool = (
			not GameState.is_game_active
			or parent_pid.is_empty()
			or GameState.is_province_explored(GameState.player_country_id, parent_pid)
		)
		root_n.visible = explored
		if not explored:
			badge.visible = false
			continue

		# Smooth march along road polyline waypoints
		var anim_pts: Array = vis.get("anim_pts", [])
		if anim_pts.size() >= 2:
			var idx: int = int(vis.get("anim_idx", 0))
			var t: float = float(vis.get("anim_t", 0.0)) + delta * 4.5
			if idx < anim_pts.size() - 1:
				var p0: Vector2 = anim_pts[idx]
				var p1: Vector2 = anim_pts[idx + 1]
				var seg_len: float = maxf(p0.distance_to(p1), 0.002)
				var step_t: float = delta * (0.08 / seg_len)
				t = float(vis.get("anim_t", 0.0)) + step_t
				if t >= 1.0:
					idx += 1
					t = 0.0
				if idx >= anim_pts.size() - 1:
					vis["anim_pts"] = []
					var last_pt: Vector2 = anim_pts[anim_pts.size() - 1]
					root_n.position = _uv_to_world_pos(last_pt)
				else:
					var cur_uv: Vector2 = (anim_pts[idx] as Vector2).lerp(anim_pts[idx + 1] as Vector2, t)
					root_n.position = _uv_to_world_pos(cur_uv)
					vis["anim_idx"] = idx
					vis["anim_t"] = t
			else:
				vis["anim_pts"] = []

		var wp: Vector3 = root_n.position + Vector3(0.0, 5.2, 0.0)
		if camera.is_position_behind(wp):
			badge.visible = false
			continue
		var sp: Vector2 = camera.unproject_position(wp)
		badge.visible = (
			sp.x >= -60.0 and sp.x <= vp_size.x + 60.0
			and sp.y >= -40.0 and sp.y <= vp_size.y + 40.0
		)
		badge.position = sp - badge.size * 0.5
