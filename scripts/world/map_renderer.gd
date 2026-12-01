class_name MapRenderer
extends Node3D

## Renders MultiMesh capital & secondary city markers, rivers, ancient roads, and projected labels.

@export var cities_multimesh_path: NodePath = NodePath("../../Objects/Cities")
@export var secondary_cities_multimesh_path: NodePath = NodePath("../../Objects/SecondaryCities")
@export var landmarks_multimesh_path: NodePath = NodePath("../../Objects/Landmarks")
@export var rivers_mesh_path: NodePath = NodePath("../Rivers")
@export var roads_mesh_path: NodePath = NodePath("../Roads")
@export var labels_container_path: NodePath = NodePath("../../UI/MapLabels")

var coords: MapCoordinates
var terrain_manager: TerrainManager
var camera: MapCamera

var _label_entries: Array[Dictionary] = []


func setup(
	p_coords: MapCoordinates,
	p_terrain: TerrainManager,
	p_camera: MapCamera,
	history_manager: HistoryManager,
	_territory_manager: TerritoryManager
) -> void:
	coords = p_coords
	terrain_manager = p_terrain
	camera = p_camera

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
	_build_vector_lines("res://data/map/rivers.json", "rivers", rivers_mesh_path, Color(0.24, 0.62, 0.88, 0.85), 0.25)
	_build_vector_lines("res://data/map/roads.json", "roads", roads_mesh_path, Color(0.78, 0.63, 0.34, 0.72), 0.22)
	_build_city_labels(all_cities)


func _build_capital_markers(capitals: Array) -> void:
	var mm_node: MultiMeshInstance3D = get_node_or_null(cities_multimesh_path) as MultiMeshInstance3D
	if mm_node == null or capitals.is_empty():
		return

	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 1.7
	cyl.bottom_radius = 2.6
	cyl.height = 4.6
	cyl.radial_segments = 12

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.98, 0.84, 0.36)
	mat.emission_enabled = true
	mat.emission = Color(0.45, 0.34, 0.12)
	mat.roughness = 0.35
	cyl.material = mat

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = cyl
	mm.instance_count = capitals.size()

	for i in range(capitals.size()):
		var cap: Dictionary = capitals[i]
		var u: float = float(cap.get("u", 0.5))
		var v: float = float(cap.get("v", 0.5))
		var xz: Vector2 = coords.uv_to_world_xz(u, v)
		var wy: float = terrain_manager.sample_world_y(u, v)
		var pos: Vector3 = Vector3(xz.x, wy + 2.2, xz.y)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos))
		mm.set_instance_color(i, Color(0.98, 0.86, 0.42))

	mm_node.multimesh = mm


func _build_secondary_city_markers(secs: Array) -> void:
	var mm_node: MultiMeshInstance3D = get_node_or_null(secondary_cities_multimesh_path) as MultiMeshInstance3D
	if mm_node == null or secs.is_empty():
		return

	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 1.1
	cyl.bottom_radius = 1.6
	cyl.height = 2.8
	cyl.radial_segments = 8

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.86, 0.84, 0.78)
	mat.emission_enabled = true
	mat.emission = Color(0.18, 0.18, 0.16)
	mat.roughness = 0.45
	cyl.material = mat

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cyl
	mm.instance_count = secs.size()

	for i in range(secs.size()):
		var city: Dictionary = secs[i]
		var u: float = float(city.get("u", 0.5))
		var v: float = float(city.get("v", 0.5))
		var xz: Vector2 = coords.uv_to_world_xz(u, v)
		var wy: float = terrain_manager.sample_world_y(u, v)
		var pos: Vector3 = Vector3(xz.x, wy + 1.4, xz.y)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, pos))

	mm_node.multimesh = mm


func _build_landmark_markers(sites: Array) -> void:
	var mm_node: MultiMeshInstance3D = get_node_or_null(landmarks_multimesh_path) as MultiMeshInstance3D
	if mm_node == null or sites.is_empty():
		return

	var box_m: BoxMesh = BoxMesh.new()
	box_m.size = Vector3(1.1, 1.4, 1.1)
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.albedo_color = Color(0.76, 0.72, 0.64)
	mat.roughness = 0.7
	box_m.material = mat

	var mm: MultiMesh = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = box_m
	mm.instance_count = sites.size()

	for i in range(sites.size()):
		var s: Dictionary = sites[i]
		var u: float = float(s.get("u", 0.5))
		var v: float = float(s.get("v", 0.5))
		var xz: Vector2 = coords.uv_to_world_xz(u, v)
		var wy: float = terrain_manager.sample_world_y(u, v)
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(xz.x, wy + 0.6, xz.y)))

	mm_node.multimesh = mm


func _build_vector_lines(json_path: String, root_key: String, target_path: NodePath, line_color: Color, y_bias: float) -> void:
	var mi: MeshInstance3D = get_node_or_null(target_path) as MeshInstance3D
	if mi == null or not FileAccess.file_exists(json_path):
		return
	var f: FileAccess = FileAccess.open(json_path, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var parsed_dict: Dictionary = parsed as Dictionary
	var items: Array = parsed_dict.get(root_key, [])
	if items.is_empty():
		return

	var verts: PackedVector3Array = PackedVector3Array()
	for item_var in items:
		var item: Dictionary = item_var
		var pts: Array = item.get("points_uv", [])
		for i in range(pts.size() - 1):
			var p0: Array = pts[i]
			var p1: Array = pts[i + 1]
			var xz0: Vector2 = coords.uv_to_world_xz(float(p0[0]), float(p0[1]))
			var xz1: Vector2 = coords.uv_to_world_xz(float(p1[0]), float(p1[1]))
			var y0: float = maxf(terrain_manager.sample_world_y(float(p0[0]), float(p0[1])), 0.0) + y_bias
			var y1: float = maxf(terrain_manager.sample_world_y(float(p1[0]), float(p1[1])), 0.0) + y_bias
			verts.append(Vector3(xz0.x, y0, xz0.y))
			verts.append(Vector3(xz1.x, y1, xz1.y))

	if verts.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	var mesh: ArrayMesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)

	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = line_color
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.mesh = mesh
	mi.material_override = mat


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

		var lbl: Label = Label.new()
		if is_cap:
			lbl.text = "★ %s" % str(city.get("name", ""))
			lbl.add_theme_font_size_override("font_size", 15)
			lbl.add_theme_color_override("font_color", Color(1.0, 0.94, 0.72))
		else:
			lbl.text = str(city.get("name", ""))
			lbl.add_theme_font_size_override("font_size", 13)
			lbl.add_theme_color_override("font_color", Color(0.92, 0.92, 0.88))

		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_color_override("font_outline_color", Color(0.04, 0.04, 0.04, 0.96))
		lbl.add_theme_constant_override("outline_size", 5)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		container.add_child(lbl)

		_label_entries.append({
			"label": lbl,
			"world_pos": Vector3(xz.x, wy + (5.2 if is_cap else 3.4), xz.y),
			"is_capital": is_cap,
			"is_country": false,
			"province_id": str(city.get("province_id", ""))
		})

		if is_cap:
			var pid: String = str(city.get("province_id", ""))
			var prov_data: Dictionary = GameData.get_province(pid)
			var clbl: Label = Label.new()
			clbl.text = str(prov_data.get("country_name", city.get("country_name", ""))).to_upper()
			clbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			clbl.add_theme_font_size_override("font_size", 18)
			clbl.add_theme_color_override("font_color", Color(0.96, 0.89, 0.68, 0.86))
			clbl.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.04, 0.92))
			clbl.add_theme_constant_override("outline_size", 6)
			clbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			container.add_child(clbl)
			_label_entries.append({
				"label": clbl,
				"world_pos": Vector3(xz.x, wy + 13.5, xz.y - 6.0),
				"is_capital": true,
				"is_country": true,
				"province_id": pid
			})


func _process(_delta: float) -> void:
	if camera == null:
		return
	var landmarks_mm: MultiMeshInstance3D = get_node_or_null(landmarks_multimesh_path) as MultiMeshInstance3D
	if landmarks_mm != null:
		landmarks_mm.visible = camera.size < 260.0

	var show_secondary_labels: bool = camera.size < 470.0
	var vp_size: Vector2 = get_viewport().get_visible_rect().size
	for entry in _label_entries:
		var lbl: Label = entry["label"]
		var is_cap: bool = bool(entry["is_capital"])
		var pid: String = str(entry.get("province_id", ""))
		if GameState.is_game_active and not pid.is_empty() and not GameState.is_province_explored(GameState.player_country_id, pid):
			lbl.visible = false
			continue
		if not is_cap and not show_secondary_labels:
			lbl.visible = false
			continue
		var wp: Vector3 = entry["world_pos"]
		if camera.is_position_behind(wp):
			lbl.visible = false
			continue
		var screen_pos: Vector2 = camera.unproject_position(wp)
		lbl.visible = (
			screen_pos.x >= -80.0 and screen_pos.x <= vp_size.x + 80.0
			and screen_pos.y >= -40.0 and screen_pos.y <= vp_size.y + 40.0
		)
		lbl.position = screen_pos - lbl.size * 0.5
