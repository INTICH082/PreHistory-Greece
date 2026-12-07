class_name TerritorySelector
extends Node

## O(1) GPU-aligned mouse picker using ray-to-terrain UV projection and Territory ID Map lookup.

signal uv_picked(uv: Vector2, hit_world: Vector3)
signal move_order_requested(uv: Vector2, hit_world: Vector3)
signal box_selection_updated(rect: Rect2, active: bool)
signal box_selection_finished(rect: Rect2, additive: bool)
signal army_hover_uv(uv: Vector2)

const DRAG_THRESHOLD_PX := 8.0

var camera: Camera3D
var coords: MapCoordinates
var terrain_manager: TerrainManager
var territory_manager: TerritoryManager
var intercept_left_click: Callable = Callable()
var last_click_shift: bool = false
var disabled: bool = false

var _press_pos: Vector2 = Vector2.ZERO
var _is_left_down: bool = false
var _is_box_dragging: bool = false
var _right_press_pos: Vector2 = Vector2.ZERO
var _is_right_down: bool = false


func setup(p_cam: Camera3D, p_coords: MapCoordinates, p_terrain: TerrainManager, p_terr: TerritoryManager) -> void:
	camera = p_cam
	coords = p_coords
	terrain_manager = p_terrain
	territory_manager = p_terr


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT and _is_box_dragging:
		_cancel_box_drag()


func _cancel_box_drag() -> void:
	_is_left_down = false
	_is_box_dragging = false
	box_selection_updated.emit(Rect2(), false)


func _make_rect(a: Vector2, b: Vector2) -> Rect2:
	var tl := Vector2(minf(a.x, b.x), minf(a.y, b.y))
	var br := Vector2(maxf(a.x, b.x), maxf(a.y, b.y))
	return Rect2(tl, br - tl)


func _unhandled_input(event: InputEvent) -> void:
	if disabled or camera == null or coords == null or territory_manager == null:
		return

	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		if _is_left_down:
			if (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) == 0:
				_cancel_box_drag()
			elif mm.position.distance_to(_press_pos) >= DRAG_THRESHOLD_PX:
				_is_box_dragging = true
				box_selection_updated.emit(_make_rect(_press_pos, mm.position), true)
		var hit: Dictionary = _pick_terrain_uv(mm.position)
		if bool(hit.get("valid", false)):
			var hit_uv: Vector2 = hit["uv"]
			var nid: int = territory_manager.get_numeric_id_at_uv(hit_uv)
			var snid: int = territory_manager.get_subprovince_numeric_id_at_uv(hit_uv)
			territory_manager.set_hovered_numeric_id(nid)
			territory_manager.set_hovered_subprovince_id(snid)
			army_hover_uv.emit(hit_uv)
		else:
			territory_manager.set_hovered_numeric_id(0)
			territory_manager.set_hovered_subprovince_id(0)
			army_hover_uv.emit(Vector2(-1.0, -1.0))

	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				if mb.alt_pressed:
					return
				_is_left_down = true
				_is_box_dragging = false
				_press_pos = mb.position
			else:
				if _is_box_dragging:
					var rect := _make_rect(_press_pos, mb.position)
					_is_left_down = false
					_is_box_dragging = false
					box_selection_updated.emit(Rect2(), false)
					box_selection_finished.emit(rect, mb.shift_pressed)
					return
				if _is_left_down and mb.position.distance_to(_press_pos) < DRAG_THRESHOLD_PX:
					last_click_shift = mb.shift_pressed
					var hit: Dictionary = _pick_terrain_uv(mb.position)
					if bool(hit.get("valid", false)):
						var hit_uv: Vector2 = hit["uv"]
						var hit_world: Vector3 = hit["world"]
						if intercept_left_click.is_valid() and bool(intercept_left_click.call(hit_uv)):
							_is_left_down = false
							return
						var nid: int = territory_manager.get_numeric_id_at_uv(hit_uv)
						var snid: int = territory_manager.get_subprovince_numeric_id_at_uv(hit_uv)
						territory_manager.set_selected_numeric_id(nid)
						territory_manager.set_selected_subprovince_id(snid)
						uv_picked.emit(hit_uv, hit_world)
				_is_left_down = false
				_is_box_dragging = false
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed:
				_is_right_down = true
				_right_press_pos = mb.position
			else:
				if _is_right_down and mb.position.distance_to(_right_press_pos) < DRAG_THRESHOLD_PX:
					var hit_r: Dictionary = _pick_terrain_uv(mb.position)
					if bool(hit_r.get("valid", false)):
						move_order_requested.emit(hit_r["uv"] as Vector2, hit_r["world"] as Vector3)
				_is_right_down = false


func _pick_terrain_uv(screen_pos: Vector2) -> Dictionary:
	var ray_orig := camera.project_ray_origin(screen_pos)
	var ray_dir := camera.project_ray_normal(screen_pos)
	if absf(ray_dir.y) < 0.0001:
		return {"valid": false}

	# Iterative ray-height refinement (handles 2.5D mountain relief parallax cleanly)
	var t := -ray_orig.y / ray_dir.y
	if t <= 0.0:
		return {"valid": false}

	var hit_pos := ray_orig + ray_dir * t
	for _i in range(4):
		var uv_try := coords.world_xz_to_uv(hit_pos.x, hit_pos.z)
		if uv_try.x < 0.0 or uv_try.x > 1.0 or uv_try.y < 0.0 or uv_try.y > 1.0:
			break
		var target_y := terrain_manager.sample_world_y(uv_try.x, uv_try.y)
		var t_new := (target_y - ray_orig.y) / ray_dir.y
		if t_new > 0.0:
			hit_pos = ray_orig + ray_dir * t_new

	var uv := coords.world_xz_to_uv(hit_pos.x, hit_pos.z)
	var valid := uv.x >= 0.0 and uv.x <= 1.0 and uv.y >= 0.0 and uv.y <= 1.0
	return {"valid": valid, "uv": uv, "world": hit_pos}
