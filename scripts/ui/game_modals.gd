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
var _selected_tech_branch: String = "army"


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_shell()
	GameState.country_updated.connect(_on_state_changed)
	GameState.turn_changed.connect(func(_t: int, _y: int) -> void: _refresh_if_open())
	GameState.game_ended.connect(_on_game_ended)


func _build_shell() -> void:
	_drawer_panel = PanelContainer.new()
	_drawer_panel.anchor_left = 0.0
	_drawer_panel.anchor_top = 0.0
	_drawer_panel.anchor_right = 0.0
	_drawer_panel.anchor_bottom = 1.0
	_drawer_panel.offset_left = 196.0
	_drawer_panel.offset_top = 64.0
	_drawer_panel.offset_right = 760.0
	_drawer_panel.offset_bottom = -46.0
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
	_close_btn.text = "✕"
	_close_btn.pressed.connect(close_modal)
	header.add_child(_close_btn)

	vbox.add_child(HSeparator.new())

	_body_scroll = ScrollContainer.new()
	_body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(_body_scroll)

	_body_container = VBoxContainer.new()
	_body_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_container.add_theme_constant_override("separation", 10)
	_body_scroll.add_child(_body_container)

	_confirm_dialog = ConfirmDialog.new()
	add_child(_confirm_dialog)


func ask_confirm(title: String, message: String, on_confirm: Callable, confirm_text: String = "Подтвердить") -> void:
	if _confirm_dialog != null:
		visible = true
		_drawer_panel.visible = not _current_modal_id.is_empty()
		_confirm_dialog.ask(title, message, func() -> void:
			if _current_modal_id.is_empty():
				visible = false
			on_confirm.call()
		, confirm_text)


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


func open_modal(modal_id: String) -> void:
	if visible and _current_modal_id == modal_id:
		close_modal()
		return
	_current_modal_id = modal_id
	_drawer_panel.visible = true
	visible = true

	var width: float = 760.0 if modal_id in ["statistics", "tech", "laws", "diplomacy", "resources"] else 580.0
	_drawer_panel.offset_right = 196.0 + width
	_render_current_modal()

	_drawer_panel.modulate.a = 0.0
	var tw := _drawer_panel.create_tween()
	tw.set_parallel(true)
	tw.set_trans(Tween.TRANS_CUBIC)
	tw.set_ease(Tween.EASE_OUT)
	_drawer_panel.offset_left = 172.0
	_drawer_panel.offset_right = 172.0 + width
	tw.tween_property(_drawer_panel, "offset_left", 196.0, 0.22)
	tw.tween_property(_drawer_panel, "offset_right", 196.0 + width, 0.22)
	tw.tween_property(_drawer_panel, "modulate:a", 1.0, 0.20)


func close_modal() -> void:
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
			TechModalView.render(
				_body_container,
				_selected_tech_branch,
				func(b_id: String) -> void:
					_selected_tech_branch = b_id
					_render_current_modal()
				,
				_emit_toast
			)
		"diplomacy":
			_title_label.text = "Дипломатия"
			DiplomacyModalView.render(_body_container, _emit_toast, ask_confirm, _render_current_modal)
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


func _on_game_ended(result_type: String, details: Dictionary) -> void:
	_current_modal_id = "endgame"
	_drawer_panel.visible = true
	visible = true
	_drawer_panel.offset_left = 196.0
	_drawer_panel.offset_right = 760.0
	_clear_body()
	_title_icon.texture = GameAssets.get_country_flag(GameState.player_country_id)
	match result_type:
		"victory":
			_title_label.text = "Победа!"
		"defeat":
			_title_label.text = "Поражение"
		_:
			_title_label.text = "Итог кампании"

	var card := PanelContainer.new()
	card.theme_type_variation = &"CardPanel"
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	card.add_child(vb)

	var lbl := RichTextLabel.new()
	lbl.bbcode_enabled = true
	lbl.fit_content = true
	lbl.text = "[b]%s[/b]\n\nИтоговый ход: %d (%s)" % [
		str(details.get("reason", "Кампания завершена.")),
		GameState.current_turn,
		GameState.format_year(GameState.current_year)
	]
	vb.add_child(lbl)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	vb.add_child(btns)

	var new_btn := Button.new()
	new_btn.theme_type_variation = &"PrimaryButton"
	new_btn.text = "Новая игра"
	new_btn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/main.tscn")
	)
	btns.add_child(new_btn)

	var menu_btn := Button.new()
	menu_btn.text = "Главное меню"
	menu_btn.pressed.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/menu/title_menu.tscn")
	)
	btns.add_child(menu_btn)

	var view_btn := Button.new()
	view_btn.text = "Осмотреть карту"
	view_btn.pressed.connect(close_modal)
	btns.add_child(view_btn)

	_body_container.add_child(card)
