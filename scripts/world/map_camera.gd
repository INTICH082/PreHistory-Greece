class_name MapCamera
extends Camera3D

## 2.5D Orthogonal Camera with smooth inertia, pan, zoom, rotation, pitch, and bounds clamping.

signal view_changed(focus_pos: Vector3, ortho_size: float)

@export var min_ortho_size: float = 28.0
@export var max_ortho_size: float = 980.0
@export var default_ortho_size: float = 620.0
@export var pan_speed: float = 1.0
@export var zoom_factor: float = 0.12
@export var inertia_damping: float = 10.0

var focus_point: Vector3 = Vector3.ZERO
var target_focus: Vector3 = Vector3.ZERO
var target_size: float = 620.0
var yaw_deg: float = 0.0
var target_yaw_deg: float = 0.0
var pitch_deg: float = -58.0
var target_pitch_deg: float = -58.0

var half_bound_x: float = 480.0
var half_bound_z: float = 480.0

var _is_panning: bool = false
var _is_left_dragging: bool = false
var _left_press_pos: Vector2 = Vector2.ZERO
var _is_orbiting: bool = false
var _last_mouse_pos: Vector2 = Vector2.ZERO


func configure(coords: MapCoordinates) -> void:
	projection = PROJECTION_ORTHOGONAL
	half_bound_x = coords.world_width * 0.52
	half_bound_z = coords.world_height * 0.52
	max_ortho_size = maxf(coords.world_width, coords.world_height) * 1.05
	target_size = clampf(default_ortho_size, min_ortho_size, max_ortho_size)
	size = target_size
	near = 1.0
	far = 3500.0
	_apply_transform()


func reset_view() -> void:
	target_focus = Vector3.ZERO
	target_size = clampf(default_ortho_size, min_ortho_size, max_ortho_size)
	target_yaw_deg = 0.0
	target_pitch_deg = -58.0


func focus_uv(coords: MapCoordinates, uv: Vector2, zoom_size: float = 180.0) -> void:
	var xz := coords.uv_to_world_xz(uv.x, uv.y)
	target_focus = Vector3(xz.x, 0.0, xz.y)
	target_size = clampf(zoom_size, min_ortho_size, max_ortho_size)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			target_size = clampf(target_size * (1.0 - zoom_factor), min_ortho_size, max_ortho_size)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			target_size = clampf(target_size * (1.0 + zoom_factor), min_ortho_size, max_ortho_size)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_is_left_dragging = true
				_left_press_pos = mb.position
				_last_mouse_pos = mb.position
			else:
				_is_left_dragging = false
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_is_panning = mb.pressed
			_last_mouse_pos = mb.position
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if Input.is_key_pressed(KEY_SHIFT):
				_is_orbiting = mb.pressed
			else:
				_is_panning = mb.pressed
			_last_mouse_pos = mb.position
			if not mb.pressed:
				_is_orbiting = false
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var delta := mm.position - _last_mouse_pos
		_last_mouse_pos = mm.position
		if _is_panning:
			_pan_by_screen_delta(delta)
		elif _is_left_dragging and mm.position.distance_to(_left_press_pos) >= 8.0:
			_pan_by_screen_delta(delta)
		elif _is_orbiting:
			target_yaw_deg -= delta.x * 0.28
			target_pitch_deg = clampf(target_pitch_deg - delta.y * 0.22, -85.0, -32.0)


func _pan_by_screen_delta(delta: Vector2) -> void:
	var vp_h := maxf(get_viewport().get_visible_rect().size.y, 1.0)
	var world_per_px := size / vp_h
	var yaw_rad := deg_to_rad(yaw_deg)
	var right := Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad))
	var forward := Vector3(sin(yaw_rad), 0.0, cos(yaw_rad))
	target_focus -= right * (delta.x * world_per_px)
	target_focus -= forward * (delta.y * world_per_px / maxf(sin(deg_to_rad(-pitch_deg)), 0.35))


func _process(delta: float) -> void:
	var move_dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		move_dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		move_dir.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		move_dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		move_dir.y += 1.0

	if move_dir.length_squared() > 0.0:
		move_dir = move_dir.normalized()
		var speed := size * 0.85 * pan_speed * delta
		var yaw_rad := deg_to_rad(yaw_deg)
		var right := Vector3(cos(yaw_rad), 0.0, -sin(yaw_rad))
		var forward := Vector3(sin(yaw_rad), 0.0, cos(yaw_rad))
		target_focus += (right * move_dir.x + forward * move_dir.y) * speed

	if Input.is_key_pressed(KEY_Q):
		target_yaw_deg += 55.0 * delta
	if Input.is_key_pressed(KEY_E):
		target_yaw_deg -= 55.0 * delta
	if Input.is_key_pressed(KEY_R):
		target_pitch_deg = clampf(target_pitch_deg + 35.0 * delta, -85.0, -32.0)
	if Input.is_key_pressed(KEY_F):
		target_pitch_deg = clampf(target_pitch_deg - 35.0 * delta, -85.0, -32.0)

	target_focus.x = clampf(target_focus.x, -half_bound_x, half_bound_x)
	target_focus.z = clampf(target_focus.z, -half_bound_z, half_bound_z)

	var t := clampf(delta * inertia_damping, 0.0, 1.0)
	var prev_focus := focus_point
	var prev_size := size
	focus_point = focus_point.lerp(target_focus, t)
	size = lerpf(size, target_size, t)
	yaw_deg = lerpf(yaw_deg, target_yaw_deg, t)
	pitch_deg = lerpf(pitch_deg, target_pitch_deg, t)
	_apply_transform()

	if focus_point.distance_squared_to(prev_focus) > 0.01 or absf(size - prev_size) > 0.05:
		view_changed.emit(focus_point, size)


func _apply_transform() -> void:
	var dist := 900.0
	var pitch_rad := deg_to_rad(pitch_deg)
	var yaw_rad := deg_to_rad(yaw_deg)
	var offset := Vector3(
		sin(yaw_rad) * cos(pitch_rad),
		-sin(pitch_rad),
		cos(yaw_rad) * cos(pitch_rad)
	) * dist
	global_position = focus_point + offset
	look_at(focus_point, Vector3.UP)
