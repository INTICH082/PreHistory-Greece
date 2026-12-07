class_name ArmyManager
extends Node3D

## Renders 3D Strategos/Hoplite army tokens, pulsing ground selection rings/auras,
## animated ribbon march previews, and provides collision-aware badge candidates.

const RoadNetworkType = preload("res://scripts/world/road_network.gd")
const HopliteLibType = preload("res://scripts/world/hoplite_model_library.gd")

signal army_selected(army_id: String)
signal selection_changed(selected_ids: Array[String])

var coords: MapCoordinates
var terrain_manager: TerrainManager
var road_network: RoadNetworkType
var camera: MapCamera
var labels_parent: Control

var selected_army_id: String = ""
var selected_army_ids: Array[String] = []
var hovered_army_id: String = ""

var _army_visuals: Dictionary = {}  # army_id -> { "root", "crest", "ring", "aura", "badge", "lbl", "gen_ico", "sb", "prov_color", "anim_pts", "anim_idx", "anim_t" }
var _path_preview_mesh: MeshInstance3D
var _target_rings_root: Node3D
var _path_ribbon_shader: Shader
var _aura_shader: Shader
var _ring_mesh: ArrayMesh
var _aura_mesh: ArrayMesh
var hoplite_lib: HopliteLibType = HopliteLibType.new()
var _ignore_fog: bool = false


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

	hoplite_lib.ensure_loaded()
	_ring_mesh = _build_ring_mesh(2.5, 3.6, 28)
	_aura_mesh = _build_ring_mesh(0.2, 4.8, 28)

	_path_preview_mesh = MeshInstance3D.new()
	_path_preview_mesh.name = "ArmyPathPreview"
	add_child(_path_preview_mesh)

	_target_rings_root = Node3D.new()
	_target_rings_root.name = "ArmyPathTargets"
	add_child(_target_rings_root)

	if not GameState.armies_updated.is_connected(sync_armies):
		GameState.armies_updated.connect(sync_armies)
	if not GameState.generals_updated.is_connected(sync_armies):
		GameState.generals_updated.connect(sync_armies)

	sync_armies()


func sync_armies() -> void:
	if coords == null or terrain_manager == null:
		return

	# Clean dead selections
	for i in range(selected_army_ids.size() - 1, -1, -1):
		if not GameState.armies.has(selected_army_ids[i]):
			selected_army_ids.remove_at(i)
	selected_army_id = selected_army_ids[0] if not selected_army_ids.is_empty() else ""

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
		var gen: Dictionary = GameState.get_army_general(aid)

		if not _army_visuals.has(aid):
			var token: Dictionary = _create_army_token(aid, cid, strength, target_uv, gen)
			_army_visuals[aid] = token

		var vis: Dictionary = _army_visuals[aid]
		var is_sel: bool = selected_army_ids.has(aid)
		var lbl: Label = vis["lbl"] as Label
		if lbl != null:
			lbl.text = "%d" % strength
			lbl.add_theme_color_override("font_color", Color(1.0, 0.93, 0.62) if is_sel else Color(0.96, 0.92, 0.82))

		var gen_ico: TextureRect = vis.get("gen_ico") as TextureRect
		if gen_ico != null:
			if not gen.is_empty():
				gen_ico.texture = GameAssets.get_general_icon(int(gen.get("portrait_id", 1)))
				gen_ico.visible = true
			else:
				gen_ico.visible = false

		var crest: MeshInstance3D = vis.get("crest") as MeshInstance3D
		if crest != null:
			crest.visible = not gen.is_empty()

		var sb: StyleBoxFlat = vis.get("sb") as StyleBoxFlat
		var prov_col: Color = vis.get("prov_color", Color.GOLD) as Color
		if sb != null:
			sb.border_color = Color(0.98, 0.84, 0.42, 1.0) if is_sel else prov_col
			sb.bg_color = Color(0.18, 0.14, 0.08, 0.95) if is_sel else Color(0.09, 0.11, 0.14, 0.90)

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
	if army_id.is_empty():
		set_selected_armies([])
	else:
		set_selected_armies([army_id])


func set_selected_armies(ids: Array[String]) -> void:
	selected_army_ids.clear()
	for id_s in ids:
		if GameState.armies.has(id_s) and not selected_army_ids.has(id_s):
			selected_army_ids.append(id_s)
	selected_army_id = selected_army_ids[0] if not selected_army_ids.is_empty() else ""
	sync_armies()
	army_selected.emit(selected_army_id)
	selection_changed.emit(selected_army_ids.duplicate())


func toggle_army_selection(army_id: String) -> void:
	if army_id.is_empty() or not GameState.armies.has(army_id):
		return
	var next: Array[String] = selected_army_ids.duplicate()
	if next.has(army_id):
		next.erase(army_id)
	else:
		next.append(army_id)
	set_selected_armies(next)


func set_hovered_army(army_id: String) -> void:
	hovered_army_id = army_id


func get_selected_player_armies() -> Array[String]:
	var out: Array[String] = []
	for aid in selected_army_ids:
		var a: Dictionary = GameState.armies.get(aid, {})
		if not a.is_empty() and str(a.get("country_id", "")) == GameState.player_country_id:
			out.append(aid)
	return out


func get_armies_in_screen_rect(rect: Rect2, only_player: bool = true) -> Array[String]:
	var out: Array[String] = []
	if camera == null:
		return out
	for aid_var in GameState.armies.keys():
		var aid: String = str(aid_var)
		var a: Dictionary = GameState.armies[aid]
		var cid: String = str(a.get("country_id", ""))
		if only_player and cid != GameState.player_country_id:
			continue
		var vis: Dictionary = _army_visuals.get(aid, {})
		var root_n: Node3D = vis.get("root") as Node3D
		var wp: Vector3 = root_n.position + Vector3(0.0, 2.0, 0.0) if root_n != null else _uv_to_world_pos(Vector2(float((a.get("current_uv", [0.5, 0.5]) as Array)[0]), float((a.get("current_uv", [0.5, 0.5]) as Array)[1])))
		if camera.is_position_behind(wp):
			continue
		var sp: Vector2 = camera.unproject_position(wp)
		if rect.has_point(sp):
			out.append(aid)
	return out


func pick_army_near_uv(uv: Vector2, max_dist_uv: float = 0.025) -> String:
	var best_id: String = ""
	var best_d: float = max_dist_uv
	var best_is_player: bool = false
	for aid_var in GameState.armies.keys():
		var aid: String = str(aid_var)
		var army: Dictionary = GameState.armies[aid]
		var acid: String = str(army.get("country_id", ""))
		var sub_id: String = str(army.get("subprovince_id", ""))
		var uv_arr: Array = army.get("current_uv", [0.5, 0.5])
		var a_uv: Vector2 = Vector2(float(uv_arr[0]), float(uv_arr[1]))
		if GameState.is_game_active and acid != GameState.player_country_id and not _is_army_visible_to_player(sub_id, a_uv):
			continue
		var d: float = uv.distance_to(a_uv)
		var is_p: bool = (acid == GameState.player_country_id)
		if d < max_dist_uv:
			if best_id.is_empty() or (is_p and not best_is_player) or (is_p == best_is_player and d < best_d):
				best_d = d
				best_id = aid
				best_is_player = is_p
	return best_id


func _build_ring_mesh(inner_r: float, outer_r: float, segs: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var norms := PackedVector3Array()
	for i in range(segs):
		var a0: float = (float(i) / float(segs)) * TAU
		var a1: float = (float(i + 1) / float(segs)) * TAU
		var c0 := Vector3(cos(a0), 0.0, sin(a0))
		var c1 := Vector3(cos(a1), 0.0, sin(a1))
		var p_in0 := c0 * inner_r
		var p_out0 := c0 * outer_r
		var p_in1 := c1 * inner_r
		var p_out1 := c1 * outer_r
		verts.append(p_in0); verts.append(p_out0); verts.append(p_out1)
		verts.append(p_in0); verts.append(p_out1); verts.append(p_in1)
		uvs.append(Vector2(0.0, 0.0)); uvs.append(Vector2(1.0, 0.0)); uvs.append(Vector2(1.0, 1.0))
		uvs.append(Vector2(0.0, 0.0)); uvs.append(Vector2(1.0, 1.0)); uvs.append(Vector2(0.0, 1.0))
		for _k in range(6):
			norms.append(Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _create_aura_material(col: Color, is_ring: bool) -> ShaderMaterial:
	if _aura_shader == null:
		_aura_shader = Shader.new()
		_aura_shader.code = """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never;
uniform vec4 ring_color : source_color = vec4(0.98, 0.84, 0.42, 0.9);
uniform float pulse_speed = 3.2;
uniform bool is_outer_aura = false;
void fragment() {
	float pulse = 0.78 + 0.22 * sin(TIME * pulse_speed);
	float alpha = ring_color.a * pulse;
	if (is_outer_aura) {
		alpha *= (1.0 - smoothstep(0.0, 1.0, UV.x)) * 0.65;
	}
	ALBEDO = ring_color.rgb;
	ALPHA = alpha;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = _aura_shader
	sm.set_shader_parameter("ring_color", col)
	sm.set_shader_parameter("is_outer_aura", not is_ring)
	return sm


func _create_army_token(aid: String, country_id: String, strength: int, uv: Vector2, gen: Dictionary) -> Dictionary:
	var root_n := Node3D.new()
	root_n.name = "Army_%s" % aid
	root_n.position = _uv_to_world_pos(uv)
	add_child(root_n)

	var prov_color := Color(0.85, 0.25, 0.25)
	var terr_json_color: String = _get_country_color_hex(country_id)
	prov_color = Color.from_string(terr_json_color, prov_color)

	var mat := StandardMaterial3D.new()
	mat.albedo_color = prov_color
	mat.emission_enabled = true
	mat.emission = prov_color * 0.32
	mat.roughness = 0.38

	var bronze_mat := StandardMaterial3D.new()
	bronze_mat.albedo_color = Color(0.88, 0.72, 0.36)
	bronze_mat.metallic = 0.55
	bronze_mat.roughness = 0.32

	# Ground selection ring & radial aura
	var ring_mi := MeshInstance3D.new()
	ring_mi.mesh = _ring_mesh
	ring_mi.position = Vector3(0.0, 0.35, 0.0)
	ring_mi.visible = false
	ring_mi.material_override = _create_aura_material(Color(0.98, 0.85, 0.42, 0.94), true)
	root_n.add_child(ring_mi)

	var aura_mi := MeshInstance3D.new()
	aura_mi.mesh = _aura_mesh
	aura_mi.position = Vector3(0.0, 0.28, 0.0)
	aura_mi.visible = false
	aura_mi.material_override = _create_aura_material(Color(0.95, 0.78, 0.34, 0.45), false)
	root_n.add_child(aura_mi)

	# Tactical faction pedestal + 3D Modular UV PBR Hoplite Phalanx formation
	var base_m := CylinderMesh.new()
	base_m.top_radius = 2.05
	base_m.bottom_radius = 2.38
	base_m.height = 0.34
	var base_mi := MeshInstance3D.new()
	base_mi.mesh = base_m
	base_mi.position = Vector3(0.0, 0.17, 0.0)
	base_mi.material_override = mat
	root_n.add_child(base_mi)

	var phalanx_node: Node3D = null
	var crest_mi: MeshInstance3D = null
	if hoplite_lib.is_loaded:
		phalanx_node = hoplite_lib.create_hoplite_unit_node(country_id, not gen.is_empty(), 1.95)
		phalanx_node.position = Vector3(0.0, 0.32, 0.0)
		root_n.add_child(phalanx_node)
		crest_mi = phalanx_node.get_node_or_null("Soldier_0/Crest") as MeshInstance3D
	else:
		# Fallback stylized token if GLB missing
		var body_m := CapsuleMesh.new()
		body_m.radius = 0.88
		body_m.height = 3.5
		var body_mi := MeshInstance3D.new()
		body_mi.mesh = body_m
		body_mi.position = Vector3(0.0, 2.4, 0.0)
		body_mi.material_override = mat
		root_n.add_child(body_mi)
		var crest_m := BoxMesh.new()
		crest_m.size = Vector3(0.32, 0.9, 1.75)
		crest_mi = MeshInstance3D.new()
		crest_mi.mesh = crest_m
		crest_mi.position = Vector3(0.0, 4.95, 0.0)
		crest_mi.material_override = bronze_mat
		crest_mi.visible = not gen.is_empty()
		root_n.add_child(crest_mi)

	# Floating troop strength & general medallion badge
	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.11, 0.14, 0.90)
	sb.border_color = prov_color
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	badge.add_theme_stylebox_override("panel", sb)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 4)
	badge.add_child(hb)

	var gen_ico := TextureRect.new()
	gen_ico.custom_minimum_size = Vector2(18, 18)
	gen_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gen_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gen_ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if not gen.is_empty():
		gen_ico.texture = GameAssets.get_general_icon(int(gen.get("portrait_id", 1)))
		gen_ico.visible = true
	else:
		gen_ico.visible = false
	hb.add_child(gen_ico)

	var lbl := Label.new()
	lbl.text = "%d" % strength
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.96, 0.92, 0.82))
	hb.add_child(lbl)

	if labels_parent != null:
		labels_parent.add_child(badge)

	return {
		"root": root_n,
		"phalanx": phalanx_node,
		"crest": crest_mi,
		"ring": ring_mi,
		"aura": aura_mi,
		"badge": badge,
		"lbl": lbl,
		"gen_ico": gen_ico,
		"sb": sb,
		"prov_color": prov_color,
		"anim_pts": [],
		"anim_idx": 0,
		"anim_t": 0.0,
	}


func set_ignore_fog(ignore: bool) -> void:
	_ignore_fog = ignore


func _get_country_color_hex(country_id: String) -> String:
	var tm_map: Dictionary = {
		"attica": "#3B82F6", "sparta": "#DC2626", "laconia": "#EA580C",
		"epirus": "#16A34A", "macedonia": "#F59E0B", "crete": "#0EA5E9",
		"thessaly": "#84CC16", "argolis": "#F43F5E", "corinthia": "#A855F7",
		"boeotia": "#6366F1", "messenia": "#10B981", "ionia": "#EC4899",
		"rhodes": "#14B8A6", "phocis": "#EAB308", "chalcidice_thrace": "#D97706",
	}
	return str(tm_map.get(country_id, "#EAB308"))


func _is_army_visible_to_player(sub_id: String, a_uv: Vector2) -> bool:
	if GameState.is_subprovince_explored(GameState.player_country_id, sub_id):
		return true
	var tm: Node = get_node_or_null("../../MapLayers/TerritoryManager")
	if tm != null and tm.has_method("is_uv_visible"):
		return bool(tm.call("is_uv_visible", a_uv, 0.36))
	return false


func _uv_to_world_pos(uv: Vector2) -> Vector3:
	var xz: Vector2 = coords.uv_to_world_xz(uv.x, uv.y)
	var wy: float = maxf(terrain_manager.sample_world_y(uv.x, uv.y), 0.0)
	return Vector3(xz.x, wy + 0.45, xz.y)


func _create_path_ribbon_material() -> ShaderMaterial:
	if _path_ribbon_shader == null:
		_path_ribbon_shader = Shader.new()
		_path_ribbon_shader.code = """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled;
uniform vec4 path_color : source_color = vec4(0.98, 0.84, 0.34, 0.94);
void fragment() {
	// Animated chevron pattern moving forward along UV2.x
	float chevron = fract(UV2.x * 1.4 - TIME * 1.8 - abs(UV2.y - 0.5) * 1.1);
	float dash = smoothstep(0.15, 0.30, chevron) * (1.0 - smoothstep(0.70, 0.85, chevron));
	float edge = 1.0 - smoothstep(0.65, 1.0, abs(UV2.y - 0.5) * 2.0);
	ALBEDO = mix(path_color.rgb, vec3(1.0, 0.96, 0.75), dash * 0.45);
	ALPHA = path_color.a * edge * (0.45 + 0.55 * dash);
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = _path_ribbon_shader
	return sm


func _update_path_preview() -> void:
	if _path_preview_mesh == null or road_network == null:
		return
	_path_preview_mesh.mesh = null
	if _target_rings_root != null:
		for ch in _target_rings_root.get_children():
			ch.queue_free()

	if selected_army_ids.is_empty():
		return

	var verts := PackedVector3Array()
	var uv2s := PackedVector2Array()
	var any_hostile: bool = false

	for aid in selected_army_ids:
		if not GameState.armies.has(aid):
			continue
		var army: Dictionary = GameState.armies[aid]
		var route_nodes: Array = army.get("route_nodes", [])
		if route_nodes.is_empty():
			continue

		var cur_sub: String = str(army.get("subprovince_id", ""))
		var pts_uv: Array[Vector2] = []
		var prev_id: String = cur_sub
		for nxt_var in route_nodes:
			var nxt_id: String = str(nxt_var)
			var seg: Array[Vector2] = road_network.get_edge_points(prev_id, nxt_id)
			for p in seg:
				if pts_uv.is_empty() or pts_uv[pts_uv.size() - 1].distance_to(p) > 0.0005:
					pts_uv.append(p)
			prev_id = nxt_id

		if pts_uv.size() < 2:
			continue

		var dest_owner: String = GameState.get_subprovince_owner(prev_id)
		if dest_owner != str(army.get("country_id", "")) and GameState.are_at_war(str(army.get("country_id", "")), dest_owner):
			any_hostile = true

		# Build ribbon strip for this army's march route
		var acc_d: float = 0.0
		var half_w: float = 0.95
		var left_v: Array[Vector3] = []
		var right_v: Array[Vector3] = []
		var d_arr: Array[float] = []
		for i in range(pts_uv.size()):
			var uv_i: Vector2 = pts_uv[i]
			var uv_prev: Vector2 = pts_uv[maxi(0, i - 1)]
			var uv_next: Vector2 = pts_uv[mini(pts_uv.size() - 1, i + 1)]
			var xz_i: Vector2 = coords.uv_to_world_xz(uv_i.x, uv_i.y)
			var xz_p: Vector2 = coords.uv_to_world_xz(uv_prev.x, uv_prev.y)
			var xz_n: Vector2 = coords.uv_to_world_xz(uv_next.x, uv_next.y)
			if i > 0:
				acc_d += xz_i.distance_to(xz_p) * 0.14
			var tang: Vector2 = xz_n - xz_p
			tang = tang.normalized() if tang.length_squared() > 0.0001 else Vector2.RIGHT
			var perp := Vector2(-tang.y, tang.x) * half_w
			var y_i: float = maxf(terrain_manager.sample_world_y(uv_i.x, uv_i.y), 0.0) + 0.85
			left_v.append(Vector3(xz_i.x - perp.x, y_i, xz_i.y - perp.y))
			right_v.append(Vector3(xz_i.x + perp.x, y_i, xz_i.y + perp.y))
			d_arr.append(acc_d)

		for i in range(pts_uv.size() - 1):
			verts.append(left_v[i]); verts.append(right_v[i]); verts.append(right_v[i + 1])
			verts.append(left_v[i]); verts.append(right_v[i + 1]); verts.append(left_v[i + 1])
			uv2s.append(Vector2(d_arr[i], 0.0)); uv2s.append(Vector2(d_arr[i], 1.0)); uv2s.append(Vector2(d_arr[i + 1], 1.0))
			uv2s.append(Vector2(d_arr[i], 0.0)); uv2s.append(Vector2(d_arr[i + 1], 1.0)); uv2s.append(Vector2(d_arr[i + 1], 0.0))

		# Destination target ring
		if _target_rings_root != null and _ring_mesh != null:
			var last_uv: Vector2 = pts_uv[pts_uv.size() - 1]
			var tring := MeshInstance3D.new()
			tring.mesh = _ring_mesh
			tring.position = _uv_to_world_pos(last_uv) + Vector3(0.0, 0.35, 0.0)
			tring.scale = Vector3(1.15, 1.0, 1.15)
			tring.material_override = _create_aura_material(
				Color(0.95, 0.36, 0.30, 0.92) if any_hostile else Color(0.98, 0.84, 0.38, 0.92),
				true
			)
			_target_rings_root.add_child(tring)

	if verts.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_path_preview_mesh.mesh = mesh
	var rmat: ShaderMaterial = _create_path_ribbon_material()
	rmat.set_shader_parameter("path_color", Color(0.96, 0.38, 0.28, 0.95) if any_hostile else Color(0.98, 0.84, 0.34, 0.94))
	_path_preview_mesh.material_override = rmat


func get_screen_label_candidates(vp_size: Vector2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if camera == null or coords == null or terrain_manager == null:
		return out
	for aid_var in _army_visuals.keys():
		var aid: String = str(aid_var)
		var vis: Dictionary = _army_visuals[aid]
		var root_n: Node3D = vis["root"] as Node3D
		var badge: Control = vis["badge"] as Control
		if root_n == null or badge == null or not root_n.visible:
			if badge != null:
				badge.visible = false
			continue
		var wp: Vector3 = root_n.position + Vector3(0.0, 5.8, 0.0)
		if camera.is_position_behind(wp):
			badge.visible = false
			continue
		var sp: Vector2 = camera.unproject_position(wp)
		if sp.x < -60.0 or sp.x > vp_size.x + 60.0 or sp.y < -40.0 or sp.y > vp_size.y + 40.0:
			badge.visible = false
			continue
		var is_sel: bool = selected_army_ids.has(aid)
		out.append({
			"control": badge,
			"anchor": sp,
			"priority": 100 if is_sel else 72,
			"force_visible": true,
		})
	return out


func _process(delta: float) -> void:
	if camera == null or coords == null or terrain_manager == null:
		return
	var t_now: float = float(Time.get_ticks_msec()) * 0.001
	for aid_var in _army_visuals.keys():
		var aid: String = str(aid_var)
		var vis: Dictionary = _army_visuals[aid]
		var root_n: Node3D = vis["root"] as Node3D
		var badge: Control = vis["badge"] as Control
		if root_n == null or badge == null:
			continue

		var army: Dictionary = GameState.armies.get(aid, {})
		var acid: String = str(army.get("country_id", ""))
		var sub_id: String = str(army.get("subprovince_id", ""))
		var uv_arr: Array = army.get("current_uv", [0.5, 0.5])
		var a_uv: Vector2 = Vector2(float(uv_arr[0]), float(uv_arr[1]))
		var explored: bool = (
			_ignore_fog
			or not GameState.is_game_active
			or acid == GameState.player_country_id
			or _is_army_visible_to_player(sub_id, a_uv)
		)
		root_n.visible = explored
		if not explored:
			badge.visible = false
			continue

		# Selection ring & aura visibility/pulse
		var is_sel: bool = selected_army_ids.has(aid)
		var is_hov: bool = (aid == hovered_army_id and not is_sel)
		var ring_mi: MeshInstance3D = vis.get("ring") as MeshInstance3D
		var aura_mi: MeshInstance3D = vis.get("aura") as MeshInstance3D
		if ring_mi != null and aura_mi != null:
			ring_mi.visible = is_sel or is_hov
			aura_mi.visible = is_sel
			if is_sel:
				var sc: float = 1.0 + 0.08 * sin(t_now * 4.2)
				ring_mi.scale = Vector3(sc, 1.0, sc)
				aura_mi.scale = Vector3(1.0 + 0.12 * sin(t_now * 3.0), 1.0, 1.0 + 0.12 * sin(t_now * 3.0))
			elif is_hov:
				ring_mi.scale = Vector3(0.92, 1.0, 0.92)

		# Smooth march along road polyline waypoints
		var phalanx_n: Node3D = vis.get("phalanx") as Node3D
		var anim_pts: Array = vis.get("anim_pts", [])
		if anim_pts.size() >= 2:
			var idx: int = int(vis.get("anim_idx", 0))
			if idx < anim_pts.size() - 1:
				var p0: Vector2 = anim_pts[idx]
				var p1: Vector2 = anim_pts[idx + 1]
				var seg_len: float = maxf(p0.distance_to(p1), 0.002)
				var step_t: float = delta * (0.09 / seg_len)
				var t: float = float(vis.get("anim_t", 0.0)) + step_t
				if t >= 1.0:
					idx += 1
					t = 0.0
				if idx >= anim_pts.size() - 1:
					vis["anim_pts"] = []
					var last_pt: Vector2 = anim_pts[anim_pts.size() - 1]
					root_n.position = _uv_to_world_pos(last_pt)
					if phalanx_n != null:
						phalanx_n.position.y = 0.32
						phalanx_n.rotation.y = 0.0
				else:
					var cur_uv: Vector2 = (anim_pts[idx] as Vector2).lerp(anim_pts[idx + 1] as Vector2, t)
					root_n.position = _uv_to_world_pos(cur_uv)
					if phalanx_n != null:
						var wp0 := coords.uv_to_world_xz((anim_pts[idx] as Vector2).x, (anim_pts[idx] as Vector2).y)
						var wp1 := coords.uv_to_world_xz((anim_pts[idx + 1] as Vector2).x, (anim_pts[idx + 1] as Vector2).y)
						var dir_xz := wp1 - wp0
						if dir_xz.length_squared() > 0.0001:
							phalanx_n.rotation.y = atan2(dir_xz.x, dir_xz.y)
						phalanx_n.position.y = 0.32 + absf(sin(t_now * 11.0)) * 0.16
					vis["anim_idx"] = idx
					vis["anim_t"] = t
			else:
				vis["anim_pts"] = []
