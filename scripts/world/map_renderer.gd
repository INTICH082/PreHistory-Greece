class_name MapRenderer
extends Node3D

## Renders architectural 3D city/landmark markers, tapered flowing rivers, styled roads & sea lanes,
## Paradox-style full-territory curved country names, siege badges, and collision-free 2D labels.

const BuildingLibType = preload("res://scripts/world/building_assets_library.gd")

@export var cities_multimesh_path: NodePath = NodePath("../../Objects/Cities")
@export var secondary_cities_multimesh_path: NodePath = NodePath("../../Objects/SecondaryCities")
@export var landmarks_multimesh_path: NodePath = NodePath("../../Objects/Landmarks")
@export var rivers_mesh_path: NodePath = NodePath("../Rivers")
@export var roads_mesh_path: NodePath = NodePath("../Roads")
@export var labels_container_path: NodePath = NodePath("../../UI/MapLabels")

var coords: MapCoordinates
var terrain_manager: TerrainManager
var camera: MapCamera
var _territory_manager: TerritoryManager
var _army_manager: Node

var _label_entries: Array[Dictionary] = []
var _resource_markers: Array[Dictionary] = []
var _siege_badges: Dictionary = {}  # sub_id -> { "panel": PanelContainer, "lbl": Label, "world_pos": Vector3, "province_id": String }
var _country_label_groups: Array[Dictionary] = []  # { "country_id": String, "root": Node3D, "glyphs": Array[Dictionary] }
var _cap_instances: Array[Dictionary] = []
var _sec_instances: Array[Dictionary] = []
var _landmark_instances: Array[Dictionary] = []
var _fog_ribbon_shader: Shader
var _river_ribbon_shader: Shader
var _dirt_road_material: ShaderMaterial
var _last_owners_hash: int = 0


func setup(
	p_coords: MapCoordinates,
	p_terrain: TerrainManager,
	p_camera: MapCamera,
	history_manager: HistoryManager,
	territory_manager: TerritoryManager,
	p_army_manager: Node = null
) -> void:
	coords = p_coords
	terrain_manager = p_terrain
	camera = p_camera
	_territory_manager = territory_manager
	_army_manager = p_army_manager
	_last_owners_hash = 0

	var all_cities: Array = history_manager.cities
	if all_cities.is_empty():
		all_cities = history_manager.capitals

	var caps: Array = []
	var secs: Array = []
	for c_var in all_cities:
		var c: Dictionary = c_var
		if bool(c.get("is_capital", true)):
			caps.append(c)
		else:
			secs.append(c)

	_build_capital_markers(caps)
	_build_secondary_city_markers(secs)
	_build_landmark_markers(history_manager.historical_sites)
	_build_river_ribbons("res://data/map/rivers.json")
	_build_strategic_road_network("res://data/map/road_network.json")
	_build_city_labels(all_cities)
	_build_resource_markers()
	rebuild_country_labels()

	if not GameState.fog_updated.is_connected(refresh_fog_visibility):
		GameState.fog_updated.connect(refresh_fog_visibility)
	if not GameState.armies_updated.is_connected(refresh_fog_visibility):
		GameState.armies_updated.connect(refresh_fog_visibility)
	if not GameState.mini_province_captured.is_connected(_on_borders_changed):
		GameState.mini_province_captured.connect(_on_borders_changed)
	if not GameState.turn_changed.is_connected(_on_turn_changed_sieges):
		GameState.turn_changed.connect(_on_turn_changed_sieges)
	refresh_fog_visibility()
	refresh_siege_badges()


func _on_borders_changed(_sub_id: String, _old_o: String, _new_o: String) -> void:
	rebuild_country_labels()
	refresh_siege_badges()


func _on_turn_changed_sieges(_t: int, _y: int) -> void:
	refresh_siege_badges()


func refresh_fog_visibility() -> void:
	_apply_multimesh_fog(cities_multimesh_path, _cap_instances)
	_apply_multimesh_fog(secondary_cities_multimesh_path, _sec_instances)
	_apply_multimesh_fog(landmarks_multimesh_path, _landmark_instances)


func _apply_multimesh_fog(mm_path: NodePath, entries: Array[Dictionary]) -> void:
	var mm_node: MultiMeshInstance3D = get_node_or_null(mm_path) as MultiMeshInstance3D
	if mm_node == null or mm_node.multimesh == null:
		return
	var mm: MultiMesh = mm_node.multimesh
	var hidden_xf := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), Vector3(0.0, -500.0, 0.0))
	for i in range(mini(mm.instance_count, entries.size())):
		var e: Dictionary = entries[i]
		var uv: Vector2 = e.get("uv", Vector2(0.5, 0.5)) as Vector2
		var visible_inst: bool = (
			not GameState.is_game_active
			or _territory_manager == null
			or _territory_manager.is_uv_visible(uv, 0.36)
		)
		mm.set_instance_transform(i, e["xf"] as Transform3D if visible_inst else hidden_xf)


func _create_fog_ribbon_material(col: Color, is_dashed: bool = false) -> Material:
	if _fog_ribbon_shader == null:
		_fog_ribbon_shader = Shader.new()
		_fog_ribbon_shader.code = """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled;
uniform vec4 line_color : source_color = vec4(1.0);
uniform sampler2D fog_mask_tex : filter_linear, repeat_disable;
uniform bool use_fog = false;
uniform bool soft_edge = true;
void fragment() {
	float edge_alpha = 1.0;
	if (soft_edge) {
		float d = abs(UV2.y - 0.5) * 2.0;
		edge_alpha = 1.0 - smoothstep(0.55, 1.0, d);
	}
	if (use_fog) {
		float f = texture(fog_mask_tex, UV).r;
		if (f < 0.30) {
			discard;
		}
		ALPHA = line_color.a * edge_alpha * smoothstep(0.30, 0.56, f);
	} else {
		ALPHA = line_color.a * edge_alpha;
	}
	ALBEDO = line_color.rgb;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = _fog_ribbon_shader
	sm.set_shader_parameter("line_color", col)
	sm.set_shader_parameter("soft_edge", not is_dashed)
	if _territory_manager != null and _territory_manager.fog_texture != null:
		sm.set_shader_parameter("fog_mask_tex", _territory_manager.fog_texture)
		sm.set_shader_parameter("use_fog", true)
	return sm


func _load_raw_img_tex(path: String) -> ImageTexture:
	if not FileAccess.file_exists(path):
		return null
	var img: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null:
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _create_dirt_road_material() -> Material:
	if _dirt_road_material == null:
		var sm := ShaderMaterial.new()
		sm.shader = load("res://shaders/dirt_road_3d.gdshader")
		sm.set_shader_parameter("road_albedo_tex", _load_raw_img_tex("res://assets/greek_dirt_road_godot_pack/textures/dirt_road_albedo.png"))
		sm.set_shader_parameter("road_normal_tex", _load_raw_img_tex("res://assets/greek_dirt_road_godot_pack/textures/dirt_road_normal.png"))
		sm.set_shader_parameter("road_roughness_tex", _load_raw_img_tex("res://assets/greek_dirt_road_godot_pack/textures/dirt_road_roughness.png"))
		sm.set_shader_parameter("road_strip_tex", _load_raw_img_tex("res://assets/greek_dirt_road_godot_pack/textures/dirt_road_strip.png"))
		if _territory_manager != null and _territory_manager.fog_texture != null:
			sm.set_shader_parameter("fog_mask_tex", _territory_manager.fog_texture)
			sm.set_shader_parameter("use_fog", true)
		_dirt_road_material = sm
	return _dirt_road_material


func _create_river_material() -> Material:
	if _river_ribbon_shader == null:
		_river_ribbon_shader = Shader.new()
		_river_ribbon_shader.code = """
shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled;
uniform vec4 river_deep : source_color = vec4(0.14, 0.45, 0.72, 0.92);
uniform vec4 river_crest : source_color = vec4(0.42, 0.78, 0.96, 0.96);
uniform sampler2D fog_mask_tex : filter_linear, repeat_disable;
uniform bool use_fog = false;
void fragment() {
	float across = abs(UV2.y - 0.5) * 2.0;
	float edge_alpha = 1.0 - smoothstep(0.45, 1.0, across);
	float flow = sin(UV2.x * 48.0 - TIME * 2.4) * 0.5 + 0.5;
	float center_shine = (1.0 - smoothstep(0.0, 0.55, across)) * (0.35 + 0.35 * flow);
	vec3 col = mix(river_deep.rgb, river_crest.rgb, center_shine);
	if (use_fog) {
		float f = texture(fog_mask_tex, UV).r;
		if (f < 0.30) {
			discard;
		}
		ALPHA = river_deep.a * edge_alpha * smoothstep(0.30, 0.56, f);
	} else {
		ALPHA = river_deep.a * edge_alpha;
	}
	ALBEDO = col;
}
"""
	var sm := ShaderMaterial.new()
	sm.shader = _river_ribbon_shader
	if _territory_manager != null and _territory_manager.fog_texture != null:
		sm.set_shader_parameter("fog_mask_tex", _territory_manager.fog_texture)
		sm.set_shader_parameter("use_fog", true)
	return sm


func _append_box_to_arrays(verts: PackedVector3Array, norms: PackedVector3Array, center: Vector3, size: Vector3) -> void:
	var hx: float = size.x * 0.5
	var hy: float = size.y * 0.5
	var hz: float = size.z * 0.5
	var p000 := center + Vector3(-hx, -hy, -hz)
	var p100 := center + Vector3(hx, -hy, -hz)
	var p110 := center + Vector3(hx, hy, -hz)
	var p010 := center + Vector3(-hx, hy, -hz)
	var p001 := center + Vector3(-hx, -hy, hz)
	var p101 := center + Vector3(hx, -hy, hz)
	var p111 := center + Vector3(hx, hy, hz)
	var p011 := center + Vector3(-hx, hy, hz)
	var faces := [
		[p010, p110, p111, p011, Vector3.UP],
		[p001, p101, p111, p011, Vector3.BACK],
		[p100, p000, p010, p110, Vector3.FORWARD],
		[p000, p001, p011, p010, Vector3.LEFT],
		[p101, p100, p110, p111, Vector3.RIGHT],
	]
	for f in faces:
		var n: Vector3 = f[4]
		verts.append(f[0]); verts.append(f[1]); verts.append(f[2])
		verts.append(f[0]); verts.append(f[2]); verts.append(f[3])
		for _k in range(6):
			norms.append(n)


func _build_acropolis_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	# Stepped marble plinth + Parthenon-inspired hall + raised roof ridge
	_append_box_to_arrays(verts, norms, Vector3(0.0, 0.5, 0.0), Vector3(5.0, 1.0, 4.2))
	_append_box_to_arrays(verts, norms, Vector3(0.0, 1.35, 0.0), Vector3(4.0, 0.7, 3.3))
	_append_box_to_arrays(verts, norms, Vector3(0.0, 2.45, 0.0), Vector3(3.1, 1.5, 2.4))
	_append_box_to_arrays(verts, norms, Vector3(0.0, 3.45, 0.0), Vector3(3.4, 0.5, 2.6))
	_append_box_to_arrays(verts, norms, Vector3(0.0, 3.85, 0.0), Vector3(2.8, 0.35, 1.4))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _build_polis_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	# Stone wall plinth + towered polis cluster
	_append_box_to_arrays(verts, norms, Vector3(0.0, 0.45, 0.0), Vector3(3.2, 0.9, 3.0))
	_append_box_to_arrays(verts, norms, Vector3(-0.45, 1.45, 0.2), Vector3(1.5, 1.2, 1.5))
	_append_box_to_arrays(verts, norms, Vector3(0.7, 1.25, -0.35), Vector3(1.2, 0.8, 1.2))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _build_ruins_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	_append_box_to_arrays(verts, norms, Vector3(0.0, 0.2, 0.0), Vector3(1.8, 0.4, 1.5))
	_append_box_to_arrays(verts, norms, Vector3(-0.45, 0.9, 0.0), Vector3(0.38, 1.1, 0.38))
	_append_box_to_arrays(verts, norms, Vector3(0.45, 0.75, 0.0), Vector3(0.38, 0.8, 0.38))
	_append_box_to_arrays(verts, norms, Vector3(0.0, 1.5, 0.0), Vector3(1.4, 0.24, 0.45))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m


func _build_capital_markers(capitals: Array) -> void:
	var mm_node: MultiMeshInstance3D = get_node_or_null(cities_multimesh_path) as MultiMeshInstance3D
	_cap_instances.clear()
	if mm_node == null or capitals.is_empty():
		return

	var bld_lib := BuildingLibType.new()
	var mesh_m: ArrayMesh = bld_lib.get_mesh("acropolis")

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh_m
	mm.instance_count = capitals.size()

	for i in range(capitals.size()):
		var cap: Dictionary = capitals[i]
		var u: float = float(cap.get("u", 0.5))
		var v: float = float(cap.get("v", 0.5))
		var xz: Vector2 = coords.uv_to_world_xz(u, v)
		var wy: float = terrain_manager.sample_world_y(u, v)
		var xf := Transform3D(Basis.IDENTITY, Vector3(xz.x, wy + 0.15, xz.y))
		mm.set_instance_transform(i, xf)
		_cap_instances.append({"xf": xf, "province_id": str(cap.get("province_id", "")), "uv": Vector2(u, v)})

	mm_node.multimesh = mm


func _build_secondary_city_markers(secs: Array) -> void:
	var mm_node: MultiMeshInstance3D = get_node_or_null(secondary_cities_multimesh_path) as MultiMeshInstance3D
	_sec_instances.clear()
	if mm_node == null or secs.is_empty():
		return

	var bld_lib := BuildingLibType.new()
	var mesh_m: ArrayMesh = bld_lib.get_mesh("polis_quarter")

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh_m
	mm.instance_count = secs.size()

	for i in range(secs.size()):
		var city: Dictionary = secs[i]
		var u: float = float(city.get("u", 0.5))
		var v: float = float(city.get("v", 0.5))
		var xz: Vector2 = coords.uv_to_world_xz(u, v)
		var wy: float = terrain_manager.sample_world_y(u, v)
		var xf := Transform3D(Basis.IDENTITY, Vector3(xz.x, wy + 0.1, xz.y))
		mm.set_instance_transform(i, xf)
		_sec_instances.append({"xf": xf, "province_id": str(city.get("province_id", "")), "uv": Vector2(u, v)})

	mm_node.multimesh = mm


func _build_landmark_markers(sites: Array) -> void:
	var mm_node: MultiMeshInstance3D = get_node_or_null(landmarks_multimesh_path) as MultiMeshInstance3D
	_landmark_instances.clear()
	if mm_node == null or sites.is_empty():
		return

	var bld_lib := BuildingLibType.new()
	var mesh_m: ArrayMesh = bld_lib.get_mesh("monument")

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh_m
	mm.instance_count = sites.size()

	for i in range(sites.size()):
		var s: Dictionary = sites[i]
		var u: float = float(s.get("u", 0.5))
		var v: float = float(s.get("v", 0.5))
		var xz: Vector2 = coords.uv_to_world_xz(u, v)
		var wy: float = terrain_manager.sample_world_y(u, v)
		var xf := Transform3D(Basis.IDENTITY, Vector3(xz.x, wy + 0.05, xz.y))
		mm.set_instance_transform(i, xf)
		var pid: String = str(s.get("province_id", ""))
		if pid.is_empty() and _territory_manager != null:
			pid = str(_territory_manager.get_province_at_uv(Vector2(u, v)).get("id", ""))
		_landmark_instances.append({"xf": xf, "province_id": pid, "uv": Vector2(u, v)})

	mm_node.multimesh = mm


func _append_polyline_ribbon(
	pts_uv: Array,
	half_w_start: float,
	half_w_end: float,
	y_bias: float,
	verts: PackedVector3Array,
	uvs: PackedVector2Array,
	uv2s: PackedVector2Array
) -> void:
	if pts_uv.size() < 2:
		return
	var n_pts: int = pts_uv.size()
	var left_pts: Array[Vector3] = []
	var right_pts: Array[Vector3] = []
	var uv_pts: Array[Vector2] = []
	var dists: Array[float] = []
	var acc_len: float = 0.0

	for i in range(n_pts):
		var p_raw: Variant = pts_uv[i]
		var uv_i: Vector2 = p_raw as Vector2 if p_raw is Vector2 else Vector2(float(p_raw[0]), float(p_raw[1]))
		var xz_i: Vector2 = coords.uv_to_world_xz(uv_i.x, uv_i.y)
		var y_i: float = maxf(terrain_manager.sample_world_y(uv_i.x, uv_i.y), 0.0) + y_bias

		var prev_raw: Variant = pts_uv[maxi(0, i - 1)]
		var next_raw: Variant = pts_uv[mini(n_pts - 1, i + 1)]
		var uv_prev: Vector2 = prev_raw as Vector2 if prev_raw is Vector2 else Vector2(float(prev_raw[0]), float(prev_raw[1]))
		var uv_next: Vector2 = next_raw as Vector2 if next_raw is Vector2 else Vector2(float(next_raw[0]), float(next_raw[1]))
		var xz_prev: Vector2 = coords.uv_to_world_xz(uv_prev.x, uv_prev.y)
		var xz_next: Vector2 = coords.uv_to_world_xz(uv_next.x, uv_next.y)
		if i > 0:
			acc_len += xz_i.distance_to(xz_prev) * 0.04

		var tangent: Vector2 = xz_next - xz_prev
		if tangent.length_squared() < 0.0001:
			tangent = Vector2(1.0, 0.0)
		else:
			tangent = tangent.normalized()
		var perp: Vector2 = Vector2(-tangent.y, tangent.x)
		var t: float = float(i) / float(maxi(1, n_pts - 1))
		var hw: float = lerpf(half_w_start, half_w_end, t)

		left_pts.append(Vector3(xz_i.x - perp.x * hw, y_i, xz_i.y - perp.y * hw))
		right_pts.append(Vector3(xz_i.x + perp.x * hw, y_i, xz_i.y + perp.y * hw))
		uv_pts.append(uv_i)
		dists.append(acc_len)

	for i in range(n_pts - 1):
		var l0: Vector3 = left_pts[i]
		var r0: Vector3 = right_pts[i]
		var l1: Vector3 = left_pts[i + 1]
		var r1: Vector3 = right_pts[i + 1]
		var u0: Vector2 = uv_pts[i]
		var u1: Vector2 = uv_pts[i + 1]
		var d0: float = dists[i]
		var d1: float = dists[i + 1]

		verts.append(l0); verts.append(r0); verts.append(r1)
		verts.append(l0); verts.append(r1); verts.append(l1)
		uvs.append(u0); uvs.append(u0); uvs.append(u1)
		uvs.append(u0); uvs.append(u1); uvs.append(u1)
		uv2s.append(Vector2(d0, 0.0)); uv2s.append(Vector2(d0, 1.0)); uv2s.append(Vector2(d1, 1.0))
		uv2s.append(Vector2(d0, 0.0)); uv2s.append(Vector2(d1, 1.0)); uv2s.append(Vector2(d1, 0.0))


func _build_river_ribbons(json_path: String) -> void:
	var mi: MeshInstance3D = get_node_or_null(rivers_mesh_path) as MeshInstance3D
	if mi == null or not FileAccess.file_exists(json_path):
		return
	var f: FileAccess = FileAccess.open(json_path, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var items: Array = (parsed as Dictionary).get("rivers", [])
	if items.is_empty():
		return

	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	for item_var in items:
		var item: Dictionary = item_var
		var pts: Array = item.get("points_uv", [])
		_append_polyline_ribbon(pts, 0.24, 0.62, 0.34, verts, uvs, uv2s)

	if verts.is_empty():
		return
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mi.mesh = mesh
	mi.material_override = _create_river_material()


func _build_strategic_road_network(json_path: String) -> void:
	var roads_node: MeshInstance3D = get_node_or_null(roads_mesh_path) as MeshInstance3D
	if roads_node == null or not FileAccess.file_exists(json_path):
		return

	var f: FileAccess = FileAccess.open(json_path, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var data: Dictionary = parsed as Dictionary
	var edges: Array = data.get("edges", [])

	var land_verts := PackedVector3Array()
	var land_uvs := PackedVector2Array()
	var land_uv2s := PackedVector2Array()

	var sea_verts := PackedVector3Array()
	var sea_uvs := PackedVector2Array()
	var sea_uv2s := PackedVector2Array()

	for e_var in edges:
		var e: Dictionary = e_var
		var is_sea: bool = bool(e.get("is_sea_route", false))
		var pts: Array = e.get("points_uv", [])
		if pts.size() < 2:
			continue
		if is_sea:
			# Styled nautical dashed plaques along sea lane
			var p_start: Vector2 = Vector2(float(pts[0][0]), float(pts[0][1]))
			var p_end: Vector2 = Vector2(float(pts[pts.size() - 1][0]), float(pts[pts.size() - 1][1]))
			var xz0: Vector2 = coords.uv_to_world_xz(p_start.x, p_start.y)
			var xz1: Vector2 = coords.uv_to_world_xz(p_end.x, p_end.y)
			var total_d: float = xz0.distance_to(xz1)
			var dash_step: float = 7.5
			var dash_len: float = 3.6
			var hw: float = 0.52
			var n_dashes: int = maxi(1, int(floor(total_d / dash_step)))
			var dir_xz: Vector2 = (xz1 - xz0).normalized() if total_d > 0.01 else Vector2.RIGHT
			var perp: Vector2 = Vector2(-dir_xz.y, dir_xz.x) * hw
			for k in range(n_dashes):
				var t0: float = clampf((float(k) * dash_step) / maxf(total_d, 0.01), 0.0, 1.0)
				var t1: float = clampf((float(k) * dash_step + dash_len) / maxf(total_d, 0.01), 0.0, 1.0)
				if t1 <= t0:
					continue
				var a_xz: Vector2 = xz0.lerp(xz1, t0)
				var b_xz: Vector2 = xz0.lerp(xz1, t1)
				var a_uv: Vector2 = p_start.lerp(p_end, t0)
				var b_uv: Vector2 = p_start.lerp(p_end, t1)
				var va := Vector3(a_xz.x - perp.x, 0.34, a_xz.y - perp.y)
				var vb := Vector3(a_xz.x + perp.x, 0.34, a_xz.y + perp.y)
				var vc := Vector3(b_xz.x + perp.x, 0.34, b_xz.y + perp.y)
				var vd := Vector3(b_xz.x - perp.x, 0.34, b_xz.y - perp.y)
				sea_verts.append(va); sea_verts.append(vb); sea_verts.append(vc)
				sea_verts.append(va); sea_verts.append(vc); sea_verts.append(vd)
				sea_uvs.append(a_uv); sea_uvs.append(a_uv); sea_uvs.append(b_uv)
				sea_uvs.append(a_uv); sea_uvs.append(b_uv); sea_uvs.append(b_uv)
				sea_uv2s.append(Vector2(0.0, 0.0)); sea_uv2s.append(Vector2(0.0, 1.0)); sea_uv2s.append(Vector2(1.0, 1.0))
				sea_uv2s.append(Vector2(0.0, 0.0)); sea_uv2s.append(Vector2(1.0, 1.0)); sea_uv2s.append(Vector2(1.0, 0.0))
		else:
			_append_polyline_ribbon(pts, 0.92, 0.92, 0.38, land_verts, land_uvs, land_uv2s)

	if not land_verts.is_empty():
		var land_norms := PackedVector3Array()
		var land_tangs := PackedFloat32Array()
		land_norms.resize(land_verts.size())
		land_norms.fill(Vector3.UP)
		land_tangs.resize(land_verts.size() * 4)
		for ti in range(land_verts.size()):
			land_tangs[ti * 4] = 1.0
			land_tangs[ti * 4 + 1] = 0.0
			land_tangs[ti * 4 + 2] = 0.0
			land_tangs[ti * 4 + 3] = 1.0
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = land_verts
		arrays[Mesh.ARRAY_NORMAL] = land_norms
		arrays[Mesh.ARRAY_TANGENT] = land_tangs
		arrays[Mesh.ARRAY_TEX_UV] = land_uvs
		arrays[Mesh.ARRAY_TEX_UV2] = land_uv2s
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		roads_node.mesh = mesh
		roads_node.material_override = _create_dirt_road_material()

	for ch in roads_node.get_children():
		ch.queue_free()
	if not sea_verts.is_empty():
		var sea_mi := MeshInstance3D.new()
		sea_mi.name = "SeaRoutes"
		var s_arrays := []
		s_arrays.resize(Mesh.ARRAY_MAX)
		s_arrays[Mesh.ARRAY_VERTEX] = sea_verts
		s_arrays[Mesh.ARRAY_TEX_UV] = sea_uvs
		s_arrays[Mesh.ARRAY_TEX_UV2] = sea_uv2s
		var s_mesh := ArrayMesh.new()
		s_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, s_arrays)
		sea_mi.mesh = s_mesh
		sea_mi.material_override = _create_fog_ribbon_material(Color(0.84, 0.78, 0.56, 0.52), true)
		roads_node.add_child(sea_mi)


func rebuild_country_labels() -> void:
	if _territory_manager == null or coords == null or terrain_manager == null:
		return

	var cur_hash: int = int(hash(GameState.mini_province_owners))
	if GameState.mini_province_owners.is_empty():
		cur_hash = 1
	if not _country_label_groups.is_empty() and cur_hash == _last_owners_hash:
		return
	_last_owners_hash = cur_hash

	for entry in _country_label_groups:
		var old_n: Node3D = entry.get("root") as Node3D
		if old_n != null:
			old_n.queue_free()
	_country_label_groups.clear()

	var disp_font: Font = load("res://assets/fonts/greek_freak_display.tres") as Font
	var layouts: Array[Dictionary] = _territory_manager.compute_live_country_label_layouts()

	for lay in layouts:
		var cid: String = str(lay.get("country_id", ""))
		var gp: Dictionary = GameData.get_province(cid)
		var cname: String = str(gp.get("country_name", cid)).to_upper()
		if cname.is_empty():
			continue

		var center_uv: Vector2 = lay["center_uv"]
		var dir_uv: Vector2 = lay["dir_uv"]
		var perp_uv: Vector2 = lay["perp_uv"]
		var major_span_uv: float = float(lay["major_span_uv"])
		var minor_span_uv: float = float(lay["minor_span_uv"])
		var thickness_uv: float = float(lay.get("thickness_uv", minor_span_uv))
		var bend_uv: float = float(lay["bend_uv"])

		var char_cnt: int = maxi(1, cname.length())
		var span_world: float = major_span_uv * coords.world_width * 0.90
		var minor_world: float = maxf(minor_span_uv, thickness_uv * 1.15) * coords.world_height * 0.88
		# Bold Paradox-style typography spanning the territory without giant gaps on short names
		var max_h_by_width: float = span_world / maxf(float(char_cnt) * 0.74, 2.0)
		var max_h_by_height: float = minor_world * 0.92
		var target_letter_h: float = clampf(minf(max_h_by_width, max_h_by_height), 7.5, 44.0)
		var glyph_scale: float = target_letter_h / (96.0 * 0.09)
		var word_span_world: float = minf(span_world, float(maxi(1, char_cnt - 1)) * target_letter_h * 1.38 + target_letter_h * 0.55)
		var word_span_uv: float = maxf(0.035, word_span_world / maxf(coords.world_width, 1.0))

		var root := Node3D.new()
		root.name = "CountryLabelGroup_%s" % cid
		add_child(root)

		var glyphs_info: Array[Dictionary] = []
		var p_start: Vector2 = center_uv - dir_uv * (word_span_uv * 0.5)
		var p_end: Vector2 = center_uv + dir_uv * (word_span_uv * 0.5)
		var p_ctrl: Vector2 = center_uv + perp_uv * (bend_uv * 1.35)

		for ci in range(char_cnt):
			var ch_str: String = cname.substr(ci, 1)
			var t: float = 0.5 if char_cnt == 1 else float(ci) / float(char_cnt - 1)
			var omt: float = 1.0 - t
			var guv: Vector2 = (omt * omt) * p_start + (2.0 * omt * t) * p_ctrl + (t * t) * p_end
			# Tangent along quadratic Bezier for Paradox-like curved letter orientation
			var tan_uv: Vector2 = 2.0 * omt * (p_ctrl - p_start) + 2.0 * t * (p_end - p_ctrl)
			if tan_uv.length_squared() < 0.000001:
				tan_uv = dir_uv
			else:
				tan_uv = tan_uv.normalized()
			var seg_deg: float = clampf(rad_to_deg(atan2(tan_uv.y, tan_uv.x)), -65.0, 65.0)

			var xz: Vector2 = coords.uv_to_world_xz(guv.x, guv.y)
			var wy: float = maxf(terrain_manager.sample_world_y(guv.x, guv.y), 0.0)

			var lbl3d := Label3D.new()
			lbl3d.text = ch_str
			if disp_font != null:
				lbl3d.font = disp_font
			lbl3d.font_size = 96
			lbl3d.outline_size = 20
			lbl3d.pixel_size = 0.09
			lbl3d.modulate = Color(0.97, 0.92, 0.78, 0.78)
			lbl3d.outline_modulate = Color(0.04, 0.03, 0.02, 0.90)
			lbl3d.no_depth_test = true
			lbl3d.render_priority = 4
			lbl3d.billboard = BaseMaterial3D.BILLBOARD_DISABLED
			lbl3d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl3d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			lbl3d.position = Vector3(xz.x, wy + 7.0, xz.y)
			lbl3d.rotation = Vector3(-PI * 0.5, -deg_to_rad(seg_deg), 0.0)
			lbl3d.scale = Vector3(glyph_scale, glyph_scale, 1.0)
			root.add_child(lbl3d)

			var home_prov: String = str(_territory_manager.get_province_at_uv(guv).get("id", cid))
			glyphs_info.append({"node": lbl3d, "home_province_id": home_prov, "uv": guv})

		_country_label_groups.append({
			"country_id": cid,
			"root": root,
			"glyphs": glyphs_info,
		})


func refresh_siege_badges() -> void:
	var container: Control = get_node_or_null(labels_container_path) as Control
	if container == null or coords == null or terrain_manager == null:
		return

	var active_prog: Dictionary = GameState.mini_province_capture_progress
	for sid_var in _siege_badges.keys():
		var sid: String = str(sid_var)
		if not active_prog.has(sid):
			var old_entry: Dictionary = _siege_badges[sid]
			var p_node: Control = old_entry.get("panel") as Control
			if p_node != null:
				p_node.queue_free()
			_siege_badges.erase(sid)

	for sid_var in active_prog.keys():
		var sid: String = str(sid_var)
		var st: Dictionary = active_prog[sid]
		var sub: Dictionary = GameData.get_subprovince(sid)
		if sub.is_empty():
			continue
		var cur_t: int = int(st.get("turns", 0))
		var req_t: int = int(st.get("required", 1))
		var atk_id: String = str(st.get("attacker_id", ""))
		var atk_name: String = str(GameData.get_province(atk_id).get("country_name", atk_id))
		var txt: String = "ОСАДА %d/%d (%s)" % [cur_t, req_t, atk_name]

		if not _siege_badges.has(sid):
			var panel := PanelContainer.new()
			panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(0.24, 0.07, 0.07, 0.92)
			sb.border_color = Color(0.95, 0.56, 0.32, 0.98)
			sb.set_border_width_all(2)
			sb.set_corner_radius_all(4)
			sb.content_margin_left = 7
			sb.content_margin_right = 7
			sb.content_margin_top = 2
			sb.content_margin_bottom = 2
			panel.add_theme_stylebox_override("panel", sb)

			var lbl := Label.new()
			lbl.add_theme_font_size_override("font_size", 12)
			lbl.add_theme_color_override("font_color", Color(1.0, 0.92, 0.72))
			lbl.text = txt
			panel.add_child(lbl)
			container.add_child(panel)

			var cuv: Array = sub.get("center_uv", [0.5, 0.5])
			var u: float = float(cuv[0])
			var v: float = float(cuv[1])
			var xz: Vector2 = coords.uv_to_world_xz(u, v)
			var wy: float = maxf(terrain_manager.sample_world_y(u, v), 0.0)
			_siege_badges[sid] = {
				"panel": panel,
				"lbl": lbl,
				"world_pos": Vector3(xz.x, wy + 7.2, xz.y),
				"province_id": str(sub.get("parent_province_id", "")),
				"sub_id": sid,
			}
		else:
			var entry: Dictionary = _siege_badges[sid]
			var lbl: Label = entry.get("lbl") as Label
			if lbl != null:
				lbl.text = txt


func _build_city_labels(all_cities: Array) -> void:
	var container: Control = get_node_or_null(labels_container_path) as Control
	if container == null:
		return
	for entry in _label_entries:
		var old_lbl: Label = entry["label"]
		old_lbl.queue_free()
	_label_entries.clear()

	for c_var in all_cities:
		var city: Dictionary = c_var
		var is_cap: bool = bool(city.get("is_capital", true))
		var u: float = float(city.get("u", 0.5))
		var v: float = float(city.get("v", 0.5))
		var xz: Vector2 = coords.uv_to_world_xz(u, v)
		var wy: float = maxf(terrain_manager.sample_world_y(u, v), 0.0)

		var lbl := Label.new()
		if is_cap:
			lbl.text = str(city.get("name", ""))
			lbl.add_theme_font_size_override("font_size", 16)
			lbl.add_theme_color_override("font_color", Color(1.0, 0.93, 0.68))
		else:
			lbl.text = str(city.get("name", ""))
			lbl.add_theme_font_size_override("font_size", 13)
			lbl.add_theme_color_override("font_color", Color(0.92, 0.90, 0.85))

		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.02, 0.96))
		lbl.add_theme_constant_override("outline_size", 5)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		container.add_child(lbl)

		_label_entries.append({
			"label": lbl,
			"world_pos": Vector3(xz.x, wy + (5.2 if is_cap else 3.4), xz.y),
			"is_capital": is_cap,
			"province_id": str(city.get("province_id", "")),
			"uv": Vector2(u, v),
		})


func _build_resource_markers() -> void:
	var container: Control = get_node_or_null(labels_container_path) as Control
	if container == null or _territory_manager == null:
		return
	for rm in _resource_markers:
		var old_p: Control = rm.get("panel") as Control
		if old_p != null:
			old_p.queue_free()
	_resource_markers.clear()

	for m in _territory_manager.get_resource_map_markers():
		var rid: String = str(m.get("resource_id", ""))
		var amt: int = int(m.get("amount", 1))
		var col: Color = m.get("color", Color.WHITE) as Color
		var uv: Vector2 = m.get("uv", Vector2(0.5, 0.5)) as Vector2
		var sid: String = str(m.get("sub_id", ""))
		var pid: String = str(m.get("province_id", ""))

		var panel := PanelContainer.new()
		panel.visible = false
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.08, 0.10, 0.14, 0.88)
		sb.border_color = col
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(5)
		sb.content_margin_left = 5
		sb.content_margin_right = 6
		sb.content_margin_top = 3
		sb.content_margin_bottom = 3
		panel.add_theme_stylebox_override("panel", sb)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 4)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(hb)

		var swatch := ColorRect.new()
		swatch.custom_minimum_size = Vector2(9, 18)
		swatch.color = col
		swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(swatch)

		var ico := TextureRect.new()
		ico.custom_minimum_size = Vector2(22, 22)
		ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ico.texture = GameAssets.get_resource_icon(rid)
		ico.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(ico)

		var lbl := Label.new()
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.98, 0.95, 0.88))
		lbl.text = "×%d" % amt
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.add_child(lbl)

		container.add_child(panel)
		var xz: Vector2 = coords.uv_to_world_xz(uv.x, uv.y)
		var wy: float = maxf(terrain_manager.sample_world_y(uv.x, uv.y), 0.0)
		_resource_markers.append({
			"panel": panel,
			"world_pos": Vector3(xz.x, wy + 2.6, xz.y),
			"sub_id": sid,
			"province_id": pid,
			"uv": uv,
		})


func _process(_delta: float) -> void:
	if camera == null:
		return
	var landmarks_mm: MultiMeshInstance3D = get_node_or_null(landmarks_multimesh_path) as MultiMeshInstance3D
	if landmarks_mm != null:
		landmarks_mm.visible = camera.size < 260.0

	for grp in _country_label_groups:
		var root: Node3D = grp.get("root") as Node3D
		if root == null:
			continue
		var alpha: float = clampf((camera.size - 60.0) / 150.0, 0.22, 0.80)
		var glyphs: Array = grp.get("glyphs", [])
		for g_var in glyphs:
			var g: Dictionary = g_var
			var lbl3d: Label3D = g.get("node") as Label3D
			if lbl3d == null:
				continue
			var guv: Vector2 = g.get("uv", Vector2(0.5, 0.5)) as Vector2
			var is_exp: bool = (
				not GameState.is_game_active
				or _territory_manager == null
				or _territory_manager.is_uv_visible(guv, 0.36)
			)
			lbl3d.visible = is_exp
			if is_exp:
				lbl3d.modulate.a = alpha
				lbl3d.outline_modulate.a = alpha * 0.95

	_layout_all_2d_labels()


func _layout_all_2d_labels() -> void:
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	var candidates: Array[Dictionary] = []

	# 1. Army badges (from ArmyManager)
	if _army_manager != null and _army_manager.has_method("get_screen_label_candidates"):
		var army_cands: Array = _army_manager.call("get_screen_label_candidates", vp_size)
		for ac in army_cands:
			candidates.append(ac as Dictionary)

	# 2. Siege badges
	for sid_var in _siege_badges.keys():
		var sb_entry: Dictionary = _siege_badges[sid_var]
		var panel: Control = sb_entry.get("panel") as Control
		if panel == null:
			continue
		var sub_id: String = str(sb_entry.get("sub_id", str(sid_var)))
		if GameState.is_game_active and _territory_manager != null and not _territory_manager.is_subprovince_visible(sub_id):
			panel.visible = false
			continue
		var wp: Vector3 = sb_entry["world_pos"]
		if camera.is_position_behind(wp):
			panel.visible = false
			continue
		var sp: Vector2 = camera.unproject_position(wp)
		if sp.x < -80.0 or sp.x > vp_size.x + 80.0 or sp.y < -40.0 or sp.y > vp_size.y + 40.0:
			panel.visible = false
			continue
		candidates.append({
			"control": panel,
			"anchor": sp,
			"priority": 88,
			"force_visible": true,
		})

	# 2.5 Resource map icons (visible only in "resources" map mode)
	var is_res_mode: bool = (_territory_manager != null and _territory_manager.current_map_mode == "resources")
	for rm in _resource_markers:
		var rpanel: Control = rm.get("panel") as Control
		if rpanel == null:
			continue
		if not is_res_mode:
			rpanel.visible = false
			continue
		var rsub_id: String = str(rm.get("sub_id", ""))
		if GameState.is_game_active and _territory_manager != null and not _territory_manager.is_subprovince_visible(rsub_id):
			rpanel.visible = false
			continue
		var rwp: Vector3 = rm["world_pos"]
		if camera.is_position_behind(rwp):
			rpanel.visible = false
			continue
		var rsp: Vector2 = camera.unproject_position(rwp)
		if rsp.x < -80.0 or rsp.x > vp_size.x + 80.0 or rsp.y < -40.0 or rsp.y > vp_size.y + 40.0:
			rpanel.visible = false
			continue
		candidates.append({
			"control": rpanel,
			"anchor": rsp,
			"priority": 94,
			"force_visible": true,
		})

	# 3. City labels (capitals + secondary cities)
	var show_secondary_labels: bool = camera.size < 470.0
	for entry in _label_entries:
		var lbl: Label = entry["label"]
		var is_cap: bool = bool(entry["is_capital"])
		var cuv: Vector2 = entry.get("uv", Vector2(0.5, 0.5)) as Vector2
		if GameState.is_game_active and _territory_manager != null and not _territory_manager.is_uv_visible(cuv, 0.36):
			lbl.visible = false
			continue
		if not is_cap and not show_secondary_labels:
			lbl.visible = false
			continue
		var wp: Vector3 = entry["world_pos"]
		if camera.is_position_behind(wp):
			lbl.visible = false
			continue
		var sp: Vector2 = camera.unproject_position(wp)
		if sp.x < -80.0 or sp.x > vp_size.x + 80.0 or sp.y < -40.0 or sp.y > vp_size.y + 40.0:
			lbl.visible = false
			continue
		candidates.append({
			"control": lbl,
			"anchor": sp,
			"priority": 55 if is_cap else 20,
			"force_visible": is_cap,
		})

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("priority", 0)) > int(b.get("priority", 0))
	)

	var placed_rects: Array[Rect2] = []
	for cand in candidates:
		var ctrl: Control = cand.get("control") as Control
		if ctrl == null:
			continue
		var anchor: Vector2 = cand["anchor"]
		var sz: Vector2 = ctrl.get_combined_minimum_size()
		if ctrl.size.x > sz.x:
			sz.x = ctrl.size.x
		if ctrl.size.y > sz.y:
			sz.y = ctrl.size.y
		var force_vis: bool = bool(cand.get("force_visible", false))

		var offsets: Array[Vector2] = [
			Vector2.ZERO,
			Vector2(0.0, -(sz.y + 8.0)),
			Vector2(0.0, sz.y + 8.0),
			Vector2(sz.x * 0.62 + 12.0, 0.0),
			Vector2(-(sz.x * 0.62 + 12.0), 0.0),
			Vector2(0.0, -(sz.y * 2.0 + 14.0)),
			Vector2(0.0, sz.y * 2.0 + 14.0),
		]

		var chosen_pos: Vector2 = anchor - sz * 0.5
		var found_clear: bool = false
		for off in offsets:
			var pos_try: Vector2 = (anchor + off) - sz * 0.5
			var rect_try := Rect2(pos_try - Vector2(3.0, 2.0), sz + Vector2(6.0, 4.0))
			var hits: bool = false
			for pr in placed_rects:
				if pr.intersects(rect_try):
					hits = true
					break
			if not hits:
				chosen_pos = pos_try
				placed_rects.append(rect_try)
				found_clear = true
				break

		if found_clear or force_vis:
			ctrl.visible = true
			ctrl.position = chosen_pos
			if not found_clear:
				placed_rects.append(Rect2(chosen_pos, sz))
		else:
			ctrl.visible = false
