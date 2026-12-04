extends Node
## Global UI micro-animation manager for buttons and panels.

const HOVER_SCALE := Vector2(1.025, 1.025)
const PRESS_SCALE := Vector2(0.97, 0.97)
const HOVER_MODULATE := Color(1.08, 1.04, 0.96, 1.0)
const ANIM_TIME_HOVER := 0.12
const ANIM_TIME_PRESS := 0.07


func _ready() -> void:
	get_tree().node_added.connect(_on_node_added)
	_bind_recursive(get_tree().root)


func _bind_recursive(node: Node) -> void:
	_try_bind_control(node)
	for child in node.get_children():
		_bind_recursive(child)


func _on_node_added(node: Node) -> void:
	_try_bind_control(node)


func _try_bind_control(node: Node) -> void:
	if not (node is BaseButton):
		return
	var btn := node as BaseButton
	if btn.has_meta("_ui_anim_bound") or btn.has_meta("no_ui_anim"):
		return

	btn.set_meta("_ui_anim_bound", true)
	btn.resized.connect(_update_pivot.bind(btn))
	btn.mouse_entered.connect(_on_btn_hover.bind(btn, true))
	btn.mouse_exited.connect(_on_btn_hover.bind(btn, false))
	btn.button_down.connect(_on_btn_down.bind(btn))
	btn.button_up.connect(_on_btn_up.bind(btn))
	_update_pivot.call_deferred(btn)


func _update_pivot(btn: Control) -> void:
	if is_instance_valid(btn):
		btn.pivot_offset = btn.size * 0.5


func _kill_existing_tween(ctrl: Control) -> void:
	if ctrl.has_meta("_ui_tween"):
		var old_tw: Variant = ctrl.get_meta("_ui_tween")
		if old_tw is Tween and (old_tw as Tween).is_valid():
			(old_tw as Tween).kill()


func _tween_button(btn: BaseButton, target_scale: Vector2, target_mod: Color, duration: float) -> void:
	if not is_instance_valid(btn) or not btn.is_inside_tree():
		return
	_update_pivot(btn)
	_kill_existing_tween(btn)
	var tw := btn.create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_QUAD)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(btn, "scale", target_scale, duration)
	tw.tween_property(btn, "modulate", target_mod, duration)
	btn.set_meta("_ui_tween", tw)


func _on_btn_hover(btn: BaseButton, entered: bool) -> void:
	if btn.disabled:
		return
	if entered:
		_tween_button(btn, HOVER_SCALE, HOVER_MODULATE, ANIM_TIME_HOVER)
	else:
		_tween_button(btn, Vector2.ONE, Color.WHITE, ANIM_TIME_HOVER)


func _on_btn_down(btn: BaseButton) -> void:
	if btn.disabled:
		return
	_tween_button(btn, PRESS_SCALE, Color(0.95, 0.92, 0.88, 1.0), ANIM_TIME_PRESS)


func _on_btn_up(btn: BaseButton) -> void:
	if btn.disabled:
		return
	var hovered := btn.is_hovered()
	_tween_button(
		btn,
		HOVER_SCALE if hovered else Vector2.ONE,
		HOVER_MODULATE if hovered else Color.WHITE,
		ANIM_TIME_HOVER
	)


func _kill_panel_tween(ctrl: Control) -> void:
	if ctrl.has_meta("_ui_panel_tween"):
		var old_tw: Variant = ctrl.get_meta("_ui_panel_tween")
		if old_tw is Tween and (old_tw as Tween).is_valid():
			(old_tw as Tween).kill()


## Smoothly fades and scales a UI panel into view without mutating container-managed position.
func animate_panel_in(ctrl: Control, _slide_offset: Vector2 = Vector2.ZERO, duration: float = 0.22, delay: float = 0.0) -> void:
	if not is_instance_valid(ctrl) or not ctrl.is_inside_tree():
		return
	_kill_panel_tween(ctrl)
	var use_scale := ctrl.size.x >= 4.0 and ctrl.size.y >= 4.0
	if use_scale:
		ctrl.pivot_offset = ctrl.size * 0.5
		ctrl.scale = Vector2(0.965, 0.965)
	else:
		ctrl.scale = Vector2.ONE
	ctrl.modulate.a = 0.0

	var tw := ctrl.create_tween()
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(ctrl, "modulate:a", 1.0, duration)
	if use_scale:
		tw.tween_property(ctrl, "scale", Vector2.ONE, duration)
	ctrl.set_meta("_ui_panel_tween", tw)


## Smoothly fades and shrinks a UI panel out of view, then hides it and resets transform.
func animate_panel_out(ctrl: Control, duration: float = 0.14) -> void:
	if not is_instance_valid(ctrl) or not ctrl.is_inside_tree():
		return
	_kill_panel_tween(ctrl)
	var use_scale := ctrl.size.x >= 4.0 and ctrl.size.y >= 4.0
	if use_scale:
		ctrl.pivot_offset = ctrl.size * 0.5

	var tw := ctrl.create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_IN)
	tw.tween_property(ctrl, "modulate:a", 0.0, duration)
	if use_scale:
		tw.tween_property(ctrl, "scale", Vector2(0.97, 0.97), duration)
	tw.chain().tween_callback(func() -> void:
		if is_instance_valid(ctrl):
			ctrl.hide()
			ctrl.modulate.a = 1.0
			ctrl.scale = Vector2.ONE
	)
	ctrl.set_meta("_ui_panel_tween", tw)


## Brief celebratory or warning highlight flash on a control.
func pulse_flash(ctrl: Control, flash_color: Color = Color(1.25, 1.15, 0.85, 1.0), duration: float = 0.35) -> void:
	if not is_instance_valid(ctrl) or not ctrl.is_inside_tree():
		return
	if ctrl.has_meta("_ui_flash_tween"):
		var old_ftw: Variant = ctrl.get_meta("_ui_flash_tween")
		if old_ftw is Tween and (old_ftw as Tween).is_valid():
			(old_ftw as Tween).kill()
	ctrl.modulate = flash_color
	var tw := ctrl.create_tween()
	tw.set_trans(Tween.TRANS_QUAD)
	tw.set_ease(Tween.EASE_OUT)
	tw.tween_property(ctrl, "modulate", Color.WHITE, duration)
	ctrl.set_meta("_ui_flash_tween", tw)
