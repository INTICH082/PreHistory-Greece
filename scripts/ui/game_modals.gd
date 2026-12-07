class_name GameModals
extends Control

## Left slide-out drawer coordinator for Country, Government, Laws, Resources & Trade,
## Techs, Diplomacy, Statistics, Battle/Turn Reports, and Campaign Endgame.

signal modal_closed()
signal toast_requested(message: String, is_error: bool)

var _drawer_panel: PanelContainer
var _title_icon: TextureRect
var _title_label: Label
var _close_btn: Button
var _body_scroll: ScrollContainer
var _body_container: VBoxContainer
var _confirm_dialog: ConfirmDialog

var _current_modal_id: String = ""
var _stats_sort_key: String = "provinces"
var _stats_sort_desc: bool = true
var _stats_tab: String = "all"
var _selected_tech_branch: String = "all"
var _drawer_tween: Tween


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_shell()
	GameState.country_updated.connect(_on_state_changed)
	GameState.senate_updated.connect(_on_state_changed)
	GameState.turn_changed.connect(func(_t: int, _y: int) -> void: _refresh_if_open())
	GameState.game_ended.connect(_on_game_ended)
	get_viewport().size_changed.connect(_on_viewport_resized)


func _build_shell() -> void:
	_drawer_panel = PanelContainer.new()
	_drawer_panel.anchor_left = 0.0
	_drawer_panel.anchor_top = 0.0
	_drawer_panel.anchor_right = 0.0
	_drawer_panel.anchor_bottom = 0.0
	_drawer_panel.offset_left = 196.0
	_drawer_panel.offset_top = 64.0
	_drawer_panel.offset_right = 860.0
	_drawer_panel.offset_bottom = 600.0
	_drawer_panel.clip_contents = true
	_drawer_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_drawer_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	_drawer_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	vbox.add_child(header)

	_title_icon = TextureRect.new()
	_title_icon.custom_minimum_size = Vector2(34, 34)
	_title_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_title_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	header.add_child(_title_icon)

	_title_label = Label.new()
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.theme_type_variation = &"TitleLabel"
	_title_label.text = "Раздел"
	header.add_child(_title_label)

	_close_btn = Button.new()
	_close_btn.text = "X"
	_close_btn.custom_minimum_size = Vector2(32, 32)
	_close_btn.pressed.connect(close_modal)
	header.add_child(_close_btn)

	vbox.add_child(HSeparator.new())

	_body_scroll = ScrollContainer.new()
	_body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(_body_scroll)

	_body_container = VBoxContainer.new()
	_body_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_container.add_theme_constant_override("separation", 10)
	_body_scroll.add_child(_body_container)

	_confirm_dialog = ConfirmDialog.new()
	add_child(_confirm_dialog)


func ask_confirm(title: String, message: String, on_confirm: Callable, confirm_text: String = "Подтвердить", is_danger: bool = true) -> void:
	if _confirm_dialog != null:
		visible = true
		_drawer_panel.visible = not _current_modal_id.is_empty()
		var wrapped := func() -> void:
			if _current_modal_id.is_empty():
				visible = false
			on_confirm.call()
		_confirm_dialog.ask(title, message, wrapped, confirm_text, is_danger)


func is_confirm_open() -> bool:
	return _confirm_dialog != null and _confirm_dialog.visible


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			if is_confirm_open():
				_confirm_dialog.close()
				if _current_modal_id.is_empty():
					visible = false
				get_viewport().set_input_as_handled()
				return
			close_modal()
			get_viewport().set_input_as_handled()


func _compute_drawer_width(modal_id: String) -> float:
	var vp_w: float = get_viewport_rect().size.x
	if vp_w <= 0.0:
		vp_w = 1920.0
	var desired: float = 860.0 if modal_id == "tech" else (780.0 if modal_id in ["statistics", "laws", "diplomacy", "resources", "senate"] else (700.0 if modal_id == "government" else 640.0))
	if _body_container != null:
		var content_min_w: float = _body_container.get_combined_minimum_size().x + 64.0
		desired = maxf(desired, content_min_w)
	var max_safe: float = maxf(460.0, vp_w - 216.0)
	return clampf(desired, 440.0, max_safe)


func _fit_drawer_to_content() -> void:
	if not visible or _current_modal_id.is_empty() or _current_modal_id == "endgame":
		return
	var vp: Vector2 = get_viewport_rect().size
	if vp.x <= 0.0 or vp.y <= 0.0:
		return
	var w: float = _compute_drawer_width(_current_modal_id)
	var max_h: float = maxf(260.0, vp.y - 114.0)
	var content_h: float = 360.0
	if _body_container != null:
		content_h = _body_container.get_combined_minimum_size().y + 116.0
	var h: float = clampf(content_h, 220.0, max_h)
	_drawer_panel.anchor_top = 0.0
	_drawer_panel.anchor_bottom = 0.0
	_drawer_panel.offset_top = 64.0
	_drawer_panel.offset_bottom = 64.0 + h
	if _drawer_tween == null or not _drawer_tween.is_running():
		_drawer_panel.offset_left = 196.0
		_drawer_panel.offset_right = 196.0 + w
	else:
		_drawer_panel.offset_right = _drawer_panel.offset_left + w


func _on_viewport_resized() -> void:
	if not visible or _current_modal_id.is_empty():
		return
	if _current_modal_id == "endgame":
		_apply_endgame_layout()
	else:
		_render_current_modal()
		_fit_drawer_to_content.call_deferred()


func _apply_drawer_anchors() -> void:
	var vp: Vector2 = get_viewport_rect().size
	var max_h: float = maxf(260.0, vp.y - 114.0) if vp.y > 0.0 else 720.0
	_drawer_panel.anchor_left = 0.0
	_drawer_panel.anchor_top = 0.0
	_drawer_panel.anchor_right = 0.0
	_drawer_panel.anchor_bottom = 0.0
	_drawer_panel.offset_top = 64.0
	_drawer_panel.offset_bottom = 64.0 + minf(680.0, max_h)


func _apply_endgame_layout() -> void:
	var vp := get_viewport_rect().size
	var box_w: float = clampf(620.0, 440.0, maxf(460.0, vp.x - 80.0))
	var box_h: float = clampf(360.0, 280.0, maxf(300.0, vp.y - 120.0))
	_drawer_panel.anchor_left = 0.5
	_drawer_panel.anchor_right = 0.5
	_drawer_panel.anchor_top = 0.5
	_drawer_panel.anchor_bottom = 0.5
	_drawer_panel.offset_left = -box_w * 0.5
	_drawer_panel.offset_right = box_w * 0.5
	_drawer_panel.offset_top = -box_h * 0.5
	_drawer_panel.offset_bottom = box_h * 0.5


func open_modal(modal_id: String) -> void:
	if visible and _current_modal_id == modal_id:
		close_modal()
		return
	_current_modal_id = modal_id
	_drawer_panel.visible = true
	visible = true

	if _drawer_tween != null and _drawer_tween.is_valid():
		_drawer_tween.kill()

	_apply_drawer_anchors()
	_render_current_modal()
	var width: float = _compute_drawer_width(modal_id)
	_drawer_panel.offset_left = 176.0
	_drawer_panel.offset_right = 176.0 + width
	_drawer_panel.modulate.a = 0.0

	_drawer_tween = _drawer_panel.create_tween()
	_drawer_tween.set_parallel(true)
	_drawer_tween.set_trans(Tween.TRANS_CUBIC)
	_drawer_tween.set_ease(Tween.EASE_OUT)
	_drawer_tween.tween_property(_drawer_panel, "offset_left", 196.0, 0.22)
	_drawer_tween.tween_property(_drawer_panel, "offset_right", 196.0 + width, 0.22)
	_drawer_tween.tween_property(_drawer_panel, "modulate:a", 1.0, 0.20)
	_drawer_tween.finished.connect(_fit_drawer_to_content)
	_fit_drawer_to_content.call_deferred()


func close_modal() -> void:
	if _drawer_tween != null and _drawer_tween.is_valid():
		_drawer_tween.kill()
	visible = false
	_current_modal_id = ""
	if _confirm_dialog != null:
		_confirm_dialog.close()
	modal_closed.emit()


func get_current_modal_id() -> String:
	return _current_modal_id if visible else ""


func _on_state_changed(_cid: String) -> void:
	_refresh_if_open()


func _refresh_if_open() -> void:
	if visible and not _current_modal_id.is_empty():
		_render_current_modal()


func _clear_body() -> void:
	for ch in _body_container.get_children():
		ch.queue_free()


func _emit_toast(msg: String, is_err: bool = false) -> void:
	toast_requested.emit(msg, is_err)


func _render_current_modal() -> void:
	_clear_body()
	var player_id: String = GameState.player_country_id
	_title_icon.texture = GameAssets.get_country_flag(player_id)

	match _current_modal_id:
		"country":
			_title_label.text = "Держава и контроль"
			CountryModalView.render(_body_container)
		"government":
			_title_label.text = "Правительство и строй"
			GovernmentLawsView.render_government(_body_container, _emit_toast)
		"laws":
			_title_label.text = "Законы и политика"
			GovernmentLawsView.render_laws(_body_container, _emit_toast)
		"resources":
			_title_label.text = "Ресурсы и торговля"
			ResourcesTradeView.render(_body_container, _emit_toast, _render_current_modal)
		"tech":
			_title_label.text = "Дерево исследований"
			var on_branch := func(b_id: String) -> void:
				_selected_tech_branch = b_id
				_render_current_modal()
			TechModalView.render(_body_container, _selected_tech_branch, on_branch, _emit_toast)
		"diplomacy":
			_title_label.text = "Дипломатия"
			DiplomacyModalView.render(_body_container, _emit_toast, ask_confirm, _render_current_modal)
		"senate":
			_title_label.text = "Буле и Герусия (Сенат)"
			SenateModalView.render(_body_container, _emit_toast, _render_current_modal)
		"statistics":
			_title_label.text = "Статистика и рейтинги"
			StatisticsModalView.render(
				_body_container,
				_stats_tab,
				_stats_sort_key,
				_stats_sort_desc,
				func(tid: String, skey: String) -> void:
					_stats_tab = tid
					_stats_sort_key = skey
					_stats_sort_desc = true
					_render_current_modal()
			)
		"reports":
			_title_label.text = "События хода и битвы"
			TurnReportsView.render(_body_container)

	_fit_drawer_to_content.call_deferred()


func _on_game_ended(result_type: String, details: Dictionary) -> void:
	if _drawer_tween != null and _drawer_tween.is_valid():
		_drawer_tween.kill()
	_current_modal_id = "endgame"
	_drawer_panel.visible = true
	visible = true
	_apply_endgame_layout()
	_clear_body()
	_title_icon.texture = GameAssets.get_country_flag(GameState.player_country_id)
	match result_type:
		"victory":
			_title_label.text = "Триумф и победа!"
		"defeat":
			_title_label.text = "Падение полиса"
		_:
			_title_label.text = "Итог кампании"

	var card := PanelContainer.new()
	card.theme_type_variation = &"CardPanel"
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	card.add_child(vb)

	var accent_col: String = UiText.COL_GOOD if result_type == "victory" else UiText.COL_DANGER
	var lbl := RichTextLabel.new()
	lbl.bbcode_enabled = true
	lbl.fit_content = true
	lbl.text = "[color=%s][b]%s[/b][/color]\n\nЗавершено на ходу: [color=%s]%d[/color] (%s)" % [
		accent_col,
		str(details.get("reason", "Кампания завершена.")),
		UiText.COL_GOLD,
		GameState.current_turn,
		GameState.format_year(GameState.current_year)
	]
	vb.add_child(lbl)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	vb.add_child(btns)

	var new_btn := Button.new()
	new_btn.theme_type_variation = &"PrimaryButton"
	new_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	new_btn.text = "Новая игра"
	new_btn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main.tscn")
	)
	btns.add_child(new_btn)

	var menu_btn := Button.new()
	menu_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	menu_btn.text = "Главное меню"
	menu_btn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/menu/title_menu.tscn")
	)
	btns.add_child(menu_btn)

	var view_btn := Button.new()
	view_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	view_btn.text = "Осмотреть карту"
	view_btn.pressed.connect(close_modal)
	btns.add_child(view_btn)

	_body_container.add_child(card)
	UIAnimator.animate_panel_in.call_deferred(_drawer_panel, Vector2.ZERO, 0.25)
