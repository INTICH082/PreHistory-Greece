class_name SettingsModal
extends Control

## Reusable Settings dialog (Resolution, Window Mode, UI Scale, MSAA 3D, VSync).

var _panel: PanelContainer
var _res_opt: OptionButton
var _mode_opt: OptionButton
var _scale_opt: OptionButton
var _msaa_opt: OptionButton
var _vsync_chk: CheckBox
var _actual_res_lbl: Label


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.03, 0.04, 0.75)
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
	_panel.custom_minimum_size = Vector2(520, 0)
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_bottom", 20)
	_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)

	var title := Label.new()
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.theme_type_variation = &"TitleLabel"
	title.text = "Настройки"
	hdr.add_child(title)

	var x_btn := Button.new()
	x_btn.text = "X"
	x_btn.custom_minimum_size = Vector2(32, 32)
	x_btn.pressed.connect(close)
	hdr.add_child(x_btn)

	vbox.add_child(HSeparator.new())

	# Resolution
	var res_row := _make_row(vbox, "Разрешение экрана:")
	_res_opt = OptionButton.new()
	_res_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for i in range(GameSettings.RESOLUTIONS.size()):
		var r: Vector2i = GameSettings.RESOLUTIONS[i]
		_res_opt.add_item("%d × %d" % [r.x, r.y], i)
	res_row.add_child(_res_opt)

	# Window mode
	var mode_row := _make_row(vbox, "Режим окна:")
	_mode_opt = OptionButton.new()
	_mode_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mode_opt.add_item("Оконный", 0)
	_mode_opt.add_item("На весь экран (без рамки)", 1)
	_mode_opt.add_item("Полноэкранный", 2)
	mode_row.add_child(_mode_opt)

	# UI Scale
	var scale_row := _make_row(vbox, "Масштаб интерфейса:")
	_scale_opt = OptionButton.new()
	_scale_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for s_val in [0.85, 1.0, 1.15, 1.25]:
		_scale_opt.add_item("%d%%" % int(round(s_val * 100.0)))
		_scale_opt.set_item_metadata(_scale_opt.item_count - 1, s_val)
	scale_row.add_child(_scale_opt)

	# MSAA 3D
	var msaa_row := _make_row(vbox, "Сглаживание карты (MSAA):")
	_msaa_opt = OptionButton.new()
	_msaa_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_msaa_opt.add_item("Выкл", 0)
	_msaa_opt.add_item("2x MSAA", 1)
	_msaa_opt.add_item("4x MSAA (Чётко)", 2)
	msaa_row.add_child(_msaa_opt)

	# VSync
	_vsync_chk = CheckBox.new()
	_vsync_chk.text = "Вертикальная синхронизация (VSync)"
	vbox.add_child(_vsync_chk)

	_actual_res_lbl = Label.new()
	_actual_res_lbl.theme_type_variation = &"MutedLabel"
	_actual_res_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_actual_res_lbl)

	vbox.add_child(HSeparator.new())

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 12)
	btn_row.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(btn_row)

	var cancel_btn := Button.new()
	cancel_btn.text = "Закрыть"
	cancel_btn.pressed.connect(close)
	btn_row.add_child(cancel_btn)

	var apply_btn := Button.new()
	apply_btn.theme_type_variation = &"PrimaryButton"
	apply_btn.text = "Применить"
	apply_btn.pressed.connect(_on_apply_pressed)
	btn_row.add_child(apply_btn)


func _make_row(parent: VBoxContainer, label_text: String) -> HBoxContainer:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 12)
	var lbl := Label.new()
	lbl.custom_minimum_size = Vector2(200, 0)
	lbl.text = label_text
	hb.add_child(lbl)
	parent.add_child(hb)
	return hb


func open() -> void:
	_sync_from_settings()
	var vp := get_viewport_rect().size
	if vp.x > 0.0:
		_panel.custom_minimum_size.x = clampf(520.0, 380.0, vp.x - 40.0)
	visible = true
	UIAnimator.animate_panel_in.call_deferred(_panel, Vector2.ZERO, 0.20)


func close() -> void:
	visible = false


func _sync_from_settings() -> void:
	var res_idx: int = GameSettings.RESOLUTIONS.find(GameSettings.resolution)
	_res_opt.select(res_idx if res_idx >= 0 else 3)
	_mode_opt.select(clampi(GameSettings.window_mode, 0, 2))

	var best_scale_idx: int = 1
	for i in range(_scale_opt.item_count):
		if absf(float(_scale_opt.get_item_metadata(i)) - GameSettings.ui_scale) < 0.05:
			best_scale_idx = i
			break
	_scale_opt.select(best_scale_idx)
	_msaa_opt.select(clampi(GameSettings.msaa_3d, 0, 2))
	_vsync_chk.button_pressed = GameSettings.vsync
	if _actual_res_lbl != null:
		var win_sz: Vector2i = DisplayServer.window_get_size()
		var scr_sz: Vector2i = DisplayServer.screen_get_size()
		var txt: String = "Окно: %d×%d  |  Экран: %d×%d" % [win_sz.x, win_sz.y, scr_sz.x, scr_sz.y]
		if GameSettings.window_mode != 0 and (win_sz.x < scr_sz.x or win_sz.y < scr_sz.y):
			txt += "\nЕсли игра запущена во встроенном окне редактора Godot, отключите Embed Game (Run → Embed Game), чтобы открыть реальный полный экран."
		_actual_res_lbl.text = txt


func _on_apply_pressed() -> void:
	var r_idx: int = _res_opt.selected
	if r_idx >= 0 and r_idx < GameSettings.RESOLUTIONS.size():
		GameSettings.resolution = GameSettings.RESOLUTIONS[r_idx]
	GameSettings.window_mode = _mode_opt.selected
	if _scale_opt.selected >= 0:
		GameSettings.ui_scale = float(_scale_opt.get_item_metadata(_scale_opt.selected))
	GameSettings.msaa_3d = _msaa_opt.selected
	GameSettings.vsync = _vsync_chk.button_pressed
	GameSettings.apply_settings()
	GameSettings.save_settings()
	close()


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
