class_name SaveLoadModal
extends Control

## Reusable Save / Load campaign dialog for both TitleMenu and WorldMap.

signal toast_requested(message: String, is_error: bool)
signal save_loaded()

var _panel: PanelContainer
var _title_lbl: Label
var _save_bar: HBoxContainer
var _slot_input: LineEdit
var _saves_list: VBoxContainer
var _allow_save: bool = false


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func _build_ui() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.02, 0.03, 0.04, 0.78)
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
	_panel.custom_minimum_size = Vector2(620, 460)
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

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)

	_title_lbl = Label.new()
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.theme_type_variation = &"TitleLabel"
	_title_lbl.text = "Сохранение и загрузка"
	hdr.add_child(_title_lbl)

	var x_btn := Button.new()
	x_btn.text = "X"
	x_btn.custom_minimum_size = Vector2(32, 32)
	x_btn.pressed.connect(close)
	hdr.add_child(x_btn)

	vb.add_child(HSeparator.new())

	_save_bar = HBoxContainer.new()
	_save_bar.add_theme_constant_override("separation", 8)
	vb.add_child(_save_bar)

	_slot_input = LineEdit.new()
	_slot_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_slot_input.placeholder_text = "Название сохранения (латиница/цифры)..."
	_save_bar.add_child(_slot_input)

	var save_btn := Button.new()
	save_btn.theme_type_variation = &"PrimaryButton"
	save_btn.text = "Сохранить"
	save_btn.pressed.connect(_on_save_pressed)
	_save_bar.add_child(save_btn)

	var quick_btn := Button.new()
	quick_btn.text = "Быстрое сохр."
	quick_btn.pressed.connect(func() -> void:
		var res: Dictionary = SaveLoadSystem.save_game("quicksave", GameState)
		toast_requested.emit("Быстрое сохранение готово" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
		_refresh_list()
	)
	_save_bar.add_child(quick_btn)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(scroll)

	_saves_list = VBoxContainer.new()
	_saves_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_saves_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_saves_list)


func open(allow_save: bool) -> void:
	_allow_save = allow_save
	_save_bar.visible = allow_save
	_title_lbl.text = "Сохранение и загрузка" if allow_save else "Загрузить кампанию"
	if allow_save:
		_slot_input.text = "%s_t%d" % [GameState.player_country_id, GameState.current_turn]
	var vp := get_viewport_rect().size
	if vp.x > 0.0 and vp.y > 0.0:
		_panel.custom_minimum_size = Vector2(clampf(620.0, 420.0, vp.x - 48.0), clampf(460.0, 320.0, vp.y - 64.0))
	_refresh_list()
	visible = true
	UIAnimator.animate_panel_in.call_deferred(_panel, Vector2.ZERO, 0.20)


func close() -> void:
	visible = false


func _on_save_pressed() -> void:
	var raw: String = _slot_input.text.strip_edges()
	if raw.is_empty():
		raw = "%s_t%d" % [GameState.player_country_id, GameState.current_turn]
	var res: Dictionary = SaveLoadSystem.save_game(raw, GameState)
	if bool(res.get("ok", false)):
		toast_requested.emit("Сохранено: %s" % str(res.get("slot", raw)), false)
		_refresh_list()
	else:
		toast_requested.emit(str(res.get("reason", "Ошибка сохранения")), true)


func _refresh_list() -> void:
	for ch in _saves_list.get_children():
		ch.queue_free()

	var saves: Array[Dictionary] = SaveLoadSystem.list_saves()
	if saves.is_empty():
		var empty := Label.new()
		empty.theme_type_variation = &"MutedLabel"
		empty.text = "Нет сохранённых кампаний."
		_saves_list.add_child(empty)
		return

	for s in saves:
		var slot: String = str(s.get("slot", ""))
		var cid: String = str(s.get("country_id", ""))
		var cname: String = str(s.get("country_name", cid))
		var turn: int = int(s.get("turn", 1))
		var yr: int = int(s.get("year", -800))
		var dt: String = str(s.get("saved_at", ""))

		var card := PanelContainer.new()
		card.theme_type_variation = &"CardPanel"
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		card.add_child(hb)

		var fl := TextureRect.new()
		fl.custom_minimum_size = Vector2(36, 36)
		fl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fl.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		fl.texture = GameAssets.get_country_flag(cid)
		hb.add_child(fl)

		var lbl := RichTextLabel.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.bbcode_enabled = true
		lbl.fit_content = true
		lbl.text = "[b]%s[/b] — %s\n[color=#9aa3ad]Ход %d (%s)  •  %s[/color]" % [
			slot, cname, turn, GameState.format_year(yr), dt
		]
		hb.add_child(lbl)

		var load_btn := Button.new()
		load_btn.theme_type_variation = &"PrimaryButton"
		load_btn.text = "Загрузить"
		load_btn.pressed.connect(func() -> void:
			var lres: Dictionary = SaveLoadSystem.load_game(slot, GameState)
			if bool(lres.get("ok", false)):
				close()
				save_loaded.emit()
				toast_requested.emit("Загружено: %s" % slot, false)
			else:
				toast_requested.emit(str(lres.get("reason", "Ошибка загрузки")), true)
		)
		hb.add_child(load_btn)

		var del_btn := Button.new()
		del_btn.theme_type_variation = &"DangerButton"
		del_btn.text = "Удалить"
		del_btn.tooltip_text = "Удалить сохранение"
		del_btn.pressed.connect(func() -> void:
			SaveLoadSystem.delete_save(slot)
			_refresh_list()
		)
		hb.add_child(del_btn)

		_saves_list.add_child(card)


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
