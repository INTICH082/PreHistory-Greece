class_name MinimapController
extends RefCounted

## Manages the bottom-right minimap shader, camera viewport box, click/drag navigation,
## and live markers for player's capital and armies.

var minimap_rect: TextureRect
var camera_box: ReferenceRect
var coords: MapCoordinates
var camera: MapCamera
var territory_manager: TerritoryManager

var _minimap_mat: ShaderMaterial
var _dragging: bool = false
var _markers_layer: Control


func setup(
	p_minimap_rect: TextureRect,
	p_camera_box: ReferenceRect,
	p_coords: MapCoordinates,
	p_camera: MapCamera,
	p_terr: TerritoryManager,
	map_config: Dictionary,
	load_tex_cb: Callable
) -> void:
	minimap_rect = p_minimap_rect
	camera_box = p_camera_box
	coords = p_coords
	camera = p_camera
	territory_manager = p_terr
	if minimap_rect == null:
		return

	var assets: Dictionary = map_config.get("assets", {})
	var relief_tex: Texture2D = load_tex_cb.call(str(assets.get("albedo_relief", ""))) as Texture2D
	minimap_rect.texture = relief_tex

	_minimap_mat = ShaderMaterial.new()
	_minimap_mat.shader = load("res://shaders/country_select_map.gdshader")
	_minimap_mat.set_shader_parameter("albedo_relief_tex", relief_tex)
	_minimap_mat.set_shader_parameter("water_depth_tex", load_tex_cb.call(str(assets.get("water_depth", ""))))
	_minimap_mat.set_shader_parameter("territory_id_tex", load_tex_cb.call(str(assets.get("territory_id_map", ""))))
	_minimap_mat.set_shader_parameter("territory_palette_tex", territory_manager.palette_texture)
	_minimap_mat.set_shader_parameter("territory_borders_tex", load_tex_cb.call(str(assets.get("territory_borders", ""))))
	var clouds_tex: Texture2D = load_tex_cb.call("res://assets/textures/map/fog_clouds.png") as Texture2D
	if clouds_tex != null:
		_minimap_mat.set_shader_parameter("fog_clouds_tex", clouds_tex)
		_minimap_mat.set_shader_parameter("has_fog_clouds", true)
	_minimap_mat.set_shader_parameter("fog_mask_tex", territory_manager.fog_texture)
	_minimap_mat.set_shader_parameter("use_fog", true)
	_minimap_mat.set_shader_parameter("selected_territory_id", 1)
	_minimap_mat.set_shader_parameter("hovered_territory_id", 0)
	minimap_rect.material = _minimap_mat

	_markers_layer = Control.new()
	_markers_layer.name = "MinimapMarkers"
	_markers_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	_markers_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_rect.add_child(_markers_layer)
	if camera_box != null:
		minimap_rect.move_child(camera_box, minimap_rect.get_child_count() - 1)

	minimap_rect.gui_input.connect(_on_gui_input)
	minimap_rect.resized.connect(func() -> void:
		if camera != null:
			update_camera_box(camera.focus_point, camera.size)
		refresh_markers()
	)
	GameState.armies_updated.connect(refresh_markers)
	refresh_markers()


func set_selected_territory(nid: int) -> void:
	if _minimap_mat != null:
		_minimap_mat.set_shader_parameter("selected_territory_id", nid)


func refresh_markers() -> void:
	if _markers_layer == null or minimap_rect == null or minimap_rect.size.x <= 1.0:
		return
	for ch in _markers_layer.get_children():
		ch.queue_free()

	var pid: String = GameState.player_country_id
	var prov: Dictionary = territory_manager.provinces_by_id.get(pid, {})
	if not prov.is_empty():
		var cuv: Array = prov.get("capital_uv", [0.5, 0.5])
		var cap_dot := ColorRect.new()
		cap_dot.custom_minimum_size = Vector2(6, 6)
		cap_dot.size = Vector2(6, 6)
		cap_dot.color = Color(1.0, 0.88, 0.32, 1.0)
		cap_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cap_dot.position = Vector2(float(cuv[0]) * minimap_rect.size.x - 3.0, float(cuv[1]) * minimap_rect.size.y - 3.0)
		_markers_layer.add_child(cap_dot)

	for a_var in GameState.armies.values():
		var a: Dictionary = a_var
		var acid: String = str(a.get("country_id", ""))
		var sub_id: String = str(a.get("subprovince_id", ""))
		var uv_arr: Array = a.get("current_uv", [0.5, 0.5])
		var a_uv := Vector2(float(uv_arr[0]), float(uv_arr[1]))
		if acid != pid and not GameState.is_subprovince_explored(pid, sub_id) and not territory_manager.is_uv_visible(a_uv, 0.36):
			continue
		var dot := ColorRect.new()
		dot.size = Vector2(4, 4)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if acid == pid:
			dot.color = Color(0.32, 0.88, 0.56, 1.0)
		elif GameState.are_at_war(pid, acid):
			dot.color = Color(0.95, 0.35, 0.32, 1.0)
		else:
			dot.color = Color(0.85, 0.85, 0.85, 0.85)
		dot.position = Vector2(float(uv_arr[0]) * minimap_rect.size.x - 2.0, float(uv_arr[1]) * minimap_rect.size.y - 2.0)
		_markers_layer.add_child(dot)


func _on_gui_input(event: InputEvent) -> void:
	if minimap_rect == null or minimap_rect.size.x <= 1.0 or minimap_rect.size.y <= 1.0:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			if mb.pressed:
				_jump_camera(mb.position)
	elif event is InputEventMouseMotion and _dragging:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_jump_camera(mm.position)


func _jump_camera(local_pos: Vector2) -> void:
	if camera == null or minimap_rect == null:
		return
	var uv := Vector2(
		clampf(local_pos.x / minimap_rect.size.x, 0.0, 1.0),
		clampf(local_pos.y / minimap_rect.size.y, 0.0, 1.0)
	)
	camera.focus_uv(coords, uv, camera.target_size)


func update_camera_box(focus_pos: Vector3, ortho_size: float) -> void:
	if camera_box == null or minimap_rect == null or minimap_rect.size.x <= 1.0:
		return
	var uv: Vector2 = coords.world_xz_to_uv(focus_pos.x, focus_pos.z)
	var aspect: float = maxf(minimap_rect.get_viewport_rect().size.x / maxf(minimap_rect.get_viewport_rect().size.y, 1.0), 0.5)
	var span_v: float = clampf(ortho_size / maxf(coords.world_height, 1.0), 0.04, 1.0)
	var span_u: float = clampf((ortho_size * aspect) / maxf(coords.world_width, 1.0), 0.04, 1.0)
	var box_size := Vector2(span_u * minimap_rect.size.x, span_v * minimap_rect.size.y)
	var center_px := Vector2(uv.x * minimap_rect.size.x, uv.y * minimap_rect.size.y)
	camera_box.size = box_size
	camera_box.position = center_px - box_size * 0.5
