class_name ConfirmDialog
extends Control

## Reusable styled confirmation modal for critical actions (Declare War, Disband Army, Exit without saving).

var _panel: PanelContainer
var _title_lbl: Label
var _msg_lbl: RichTextLabel
var _confirm_btn: Button
var _cancel_btn: Button
var _on_confirm: Callable = Callable()


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.03, 0.04, 0.72)
	backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			close()
	)
	add_child(backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_panel = PanelContainer.new()
	_panel.custom_minimum_size = Vector2(440, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_panel)

	var mg := MarginContainer.new()
	mg.add_theme_constant_override("margin_left", 22)
	mg.add_theme_constant_override("margin_top", 18)
	mg.add_theme_constant_override("margin_right", 22)
	mg.add_theme_constant_override("margin_bottom", 18)
	_panel.add_child(mg)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	mg.add_child(vb)

	_title_lbl = Label.new()
	_title_lbl.theme_type_variation = &"TitleLabel"
	_title_lbl.text = "Подтверждение"
	vb.add_child(_title_lbl)

	vb.add_child(HSeparator.new())

	_msg_lbl = RichTextLabel.new()
	_msg_lbl.bbcode_enabled = true
	_msg_lbl.fit_content = true
	_msg_lbl.text = ""
	vb.add_child(_msg_lbl)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 10)
	vb.add_child(row)

	_cancel_btn = Button.new()
	_cancel_btn.text = "Отмена"
	_cancel_btn.pressed.connect(close)
	row.add_child(_cancel_btn)

	_confirm_btn = Button.new()
	_confirm_btn.theme_type_variation = &"PrimaryButton"
	_confirm_btn.text = "Подтвердить"
	_confirm_btn.pressed.connect(_on_confirm_pressed)
	row.add_child(_confirm_btn)


func ask(title: String, message: String, callback: Callable, confirm_label: String = "Подтвердить", is_danger: bool = true) -> void:
	_title_lbl.text = title
	_msg_lbl.text = message
	_confirm_btn.text = confirm_label
	_confirm_btn.theme_type_variation = &"DangerButton" if is_danger else &"PrimaryButton"
	var vp_w: float = get_viewport_rect().size.x
	if vp_w > 0.0:
		_panel.custom_minimum_size.x = minf(440.0, vp_w - 40.0)
	_on_confirm = callback
	visible = true
	UIAnimator.animate_panel_in.call_deferred(_panel, Vector2.ZERO, 0.18)


func close() -> void:
	visible = false
	_on_confirm = Callable()


func _on_confirm_pressed() -> void:
	var cb: Callable = _on_confirm
	close()
	if cb.is_valid():
		cb.call()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
