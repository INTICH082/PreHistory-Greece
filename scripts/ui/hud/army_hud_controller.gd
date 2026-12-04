class_name ArmyHudController
extends RefCounted

## Manages SelectedArmyHUD (single & multi-army selection bar), Generals picker popup,
## split, merge, cancel march, and disband actions.

var hud_panel: PanelContainer
var hud_label: RichTextLabel
var general_portrait: TextureRect
var multi_cards_scroll: ScrollContainer
var multi_cards_row: HBoxContainer
var general_btn: Button
var split_btn: Button
var merge_btn: Button
var stop_march_btn: Button
var disband_btn: Button
var cancel_btn: Button

var _ui_layer: CanvasLayer
var _general_popup: PanelContainer
var _general_list_vb: VBoxContainer

var army_manager: ArmyManager
var _emit_toast: Callable
var _refresh_side_armies: Callable
var _ask_confirm: Callable


func setup(
	ui_layer: CanvasLayer,
	p_army_manager: ArmyManager,
	emit_toast_cb: Callable,
	refresh_side_cb: Callable,
	ask_confirm_cb: Callable
) -> void:
	_ui_layer = ui_layer
	army_manager = p_army_manager
	_emit_toast = emit_toast_cb
	_refresh_side_armies = refresh_side_cb
	_ask_confirm = ask_confirm_cb
	if ui_layer == null:
		return

	hud_panel = PanelContainer.new()
	hud_panel.name = "SelectedArmyHUD"
	hud_panel.visible = false
	hud_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_layer.add_child(hud_panel)

	var mg := MarginContainer.new()
	mg.add_theme_constant_override("margin_left", 12)
	mg.add_theme_constant_override("margin_right", 12)
	mg.add_theme_constant_override("margin_top", 8)
	mg.add_theme_constant_override("margin_bottom", 8)
	hud_panel.add_child(mg)

	var main_vb := VBoxContainer.new()
	main_vb.add_theme_constant_override("separation", 6)
	mg.add_child(main_vb)

	var top_hb := HBoxContainer.new()
	top_hb.add_theme_constant_override("separation", 8)
	main_vb.add_child(top_hb)

	general_portrait = TextureRect.new()
	general_portrait.custom_minimum_size = Vector2(46, 46)
	general_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	general_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	general_portrait.visible = false
	top_hb.add_child(general_portrait)

	hud_label = RichTextLabel.new()
	hud_label.bbcode_enabled = true
	hud_label.fit_content = true
	hud_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_label.scroll_active = false
	top_hb.add_child(hud_label)

	general_btn = Button.new()
	general_btn.text = "Полководец"
	general_btn.tooltip_text = "Назначить или нанять полководца"
	general_btn.pressed.connect(_toggle_general_popup)
	top_hb.add_child(general_btn)

	split_btn = Button.new()
	split_btn.text = "Разделить"
	split_btn.tooltip_text = "Разделить войско пополам"
	split_btn.pressed.connect(func() -> void:
		if army_manager == null or army_manager.selected_army_id.is_empty():
			return
		var res: Dictionary = GameState.split_army(army_manager.selected_army_id, 0.5)
		if bool(res.get("ok", false)):
			_emit_toast.call("Войско разделено на два отряда", false)
			refresh()
			_refresh_side_armies.call()
		else:
			_emit_toast.call(str(res.get("reason", "Нельзя разделить")), true)
	)
	top_hb.add_child(split_btn)

	merge_btn = Button.new()
	merge_btn.text = "Объединить"
	merge_btn.tooltip_text = "Объединить дружественные отряды в одной мини-провинции"
	merge_btn.pressed.connect(_on_merge_pressed)
	top_hb.add_child(merge_btn)

	stop_march_btn = Button.new()
	stop_march_btn.text = "Стоп"
	stop_march_btn.tooltip_text = "Отменить запланированный маршрут марша"
	stop_march_btn.pressed.connect(func() -> void:
		if army_manager == null:
			return
		var sel_ids: Array[String] = army_manager.selected_army_ids
		if sel_ids.is_empty() and not army_manager.selected_army_id.is_empty():
			sel_ids = [army_manager.selected_army_id]
		for sid in sel_ids:
			var a: Dictionary = GameState.armies.get(sid, {})
			if str(a.get("country_id", "")) == GameState.player_country_id:
				GameState.cancel_army_march(sid)
		_emit_toast.call("Маршрут отменён", false)
		refresh()
	)
	top_hb.add_child(stop_march_btn)

	disband_btn = Button.new()
	disband_btn.theme_type_variation = &"DangerButton"
	disband_btn.text = "Распустить"
	disband_btn.tooltip_text = "Распустить отряд (возвращает 50% воинов в Граждане)"
	disband_btn.pressed.connect(func() -> void:
		if army_manager == null or army_manager.selected_army_id.is_empty():
			return
		var aid: String = army_manager.selected_army_id
		var a: Dictionary = GameState.armies.get(aid, {})
		var on_disband := func() -> void:
			var dres: Dictionary = GameState.disband_army(aid)
			if bool(dres.get("ok", false)):
				army_manager.set_selected_army("")
				_emit_toast.call("Войско распущено", false)
				_refresh_side_armies.call()
		_ask_confirm.call(
			"Роспуск войска",
			"Распустить [b]%s[/b] (%d воинов)? Половина бойцов вернётся в Граждане." % [str(a.get("name", "Отряд")), int(a.get("strength", 0))],
			on_disband,
			"Распустить",
			true
		)
	)
	top_hb.add_child(disband_btn)

	cancel_btn = Button.new()
	cancel_btn.text = "X"
	cancel_btn.custom_minimum_size = Vector2(30, 30)
	cancel_btn.pressed.connect(func() -> void:
		_close_general_popup()
		if army_manager != null:
			army_manager.set_selected_army("")
	)
	top_hb.add_child(cancel_btn)

	multi_cards_scroll = ScrollContainer.new()
	multi_cards_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	multi_cards_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	multi_cards_scroll.custom_minimum_size = Vector2(0, 72)
	multi_cards_scroll.visible = false
	main_vb.add_child(multi_cards_scroll)

	multi_cards_row = HBoxContainer.new()
	multi_cards_row.add_theme_constant_override("separation", 6)
	multi_cards_scroll.add_child(multi_cards_row)

	_build_general_popup(ui_layer)
	_layout_dock()
	if ui_layer.get_viewport() != null:
		ui_layer.get_viewport().size_changed.connect(_layout_dock)
	GameState.generals_updated.connect(func() -> void:
		refresh()
		if _general_popup != null and _general_popup.visible:
			_refresh_general_popup()
	)


func _layout_dock() -> void:
	if hud_panel == null or _ui_layer == null:
		return
	var vp := _ui_layer.get_viewport().get_visible_rect().size
	if vp.x <= 0.0:
		return
	# Keep SelectedArmyHUD strictly between LeftNavRail (~196px) and BottomRightDock (~292px)
	var min_x: float = 200.0
	var max_x: float = maxf(min_x + 420.0, vp.x - 296.0)
	var avail_w: float = max_x - min_x
	var dock_w: float = clampf(avail_w, 460.0, 780.0)
	var center_x: float = (min_x + max_x) * 0.5
	var left_px: float = clampf(center_x - dock_w * 0.5, min_x, maxf(min_x, max_x - dock_w))
	hud_panel.anchor_left = 0.0
	hud_panel.anchor_right = 0.0
	hud_panel.anchor_top = 1.0
	hud_panel.anchor_bottom = 1.0
	hud_panel.offset_left = left_px
	hud_panel.offset_right = left_px + dock_w
	var tall: bool = (multi_cards_scroll != null and multi_cards_scroll.visible)
	hud_panel.offset_bottom = -42.0
	hud_panel.offset_top = -182.0 if tall else -112.0


func _build_general_popup(ui_layer: CanvasLayer) -> void:
	_general_popup = PanelContainer.new()
	_general_popup.name = "GeneralsPickerPopup"
	_general_popup.visible = false
	_general_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	_general_popup.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_general_popup.offset_left = -250.0
	_general_popup.offset_right = 250.0
	_general_popup.offset_top = -420.0
	_general_popup.offset_bottom = -118.0
	ui_layer.add_child(_general_popup)

	var mg := MarginContainer.new()
	mg.add_theme_constant_override("margin_left", 14)
	mg.add_theme_constant_override("margin_right", 14)
	mg.add_theme_constant_override("margin_top", 12)
	mg.add_theme_constant_override("margin_bottom", 12)
	_general_popup.add_child(mg)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	mg.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var title := Label.new()
	title.theme_type_variation = &"SectionHeader"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.text = "Полководцы (Стратеги и Полемархи)"
	hdr.add_child(title)
	var x_b := Button.new()
	x_b.text = "X"
	x_b.custom_minimum_size = Vector2(28, 28)
	x_b.pressed.connect(_close_general_popup)
	hdr.add_child(x_b)

	vb.add_child(HSeparator.new())

	var hire_btn := Button.new()
	hire_btn.theme_type_variation = &"PrimaryButton"
	hire_btn.text = "Нанять нового полководца (80 Казны, 25 Влияния)"
	hire_btn.pressed.connect(func() -> void:
		var res: Dictionary = GameState.recruit_general(GameState.player_country_id)
		if bool(res.get("ok", false)):
			var g: Dictionary = res.get("general", {})
			_emit_toast.call("Нанят полководец: %s (%s)" % [str(g.get("name", "")), str(g.get("trait_name", ""))], false)
			_refresh_general_popup()
		else:
			_emit_toast.call(str(res.get("reason", "Нельзя нанять полководца")), true)
	)
	vb.add_child(hire_btn)

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sc)
	_general_list_vb = VBoxContainer.new()
	_general_list_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_general_list_vb.add_theme_constant_override("separation", 6)
	sc.add_child(_general_list_vb)


func _toggle_general_popup() -> void:
	if _general_popup == null:
		return
	if _general_popup.visible:
		_close_general_popup()
	else:
		_refresh_general_popup()
		_general_popup.visible = true
		UIAnimator.animate_panel_in.call_deferred(_general_popup, Vector2.ZERO, 0.18)


func _close_general_popup() -> void:
	if _general_popup != null and _general_popup.visible:
		_general_popup.visible = false


func _refresh_general_popup() -> void:
	if _general_list_vb == null or army_manager == null:
		return
	for ch in _general_list_vb.get_children():
		ch.queue_free()
	var target_aid: String = army_manager.selected_army_id
	var gens: Array[Dictionary] = GameState.get_country_generals(GameState.player_country_id)
	if gens.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.theme_type_variation = &"MutedLabel"
		empty_lbl.text = "У державы пока нет свободных или служащих полководцев."
		_general_list_vb.add_child(empty_lbl)
		return

	for g in gens:
		var gid: String = str(g.get("id", ""))
		var assigned_aid: String = str(g.get("army_id", ""))
		var is_here: bool = (not target_aid.is_empty() and assigned_aid == target_aid)
		var card := PanelContainer.new()
		card.theme_type_variation = &"SubtlePanel" if is_here else &"CardPanel"
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		card.add_child(hb)

		var p_ico := TextureRect.new()
		p_ico.custom_minimum_size = Vector2(44, 44)
		p_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		p_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		p_ico.texture = GameAssets.get_general_icon(int(g.get("portrait_id", 1)))
		hb.add_child(p_ico)

		var desc := RichTextLabel.new()
		desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		desc.bbcode_enabled = true
		desc.fit_content = true
		desc.scroll_active = false
		var place_txt: String = "В резерве"
		if is_here:
			place_txt = "[color=%s]Командует этим отрядом[/color]" % UiText.COL_GOOD
		elif not assigned_aid.is_empty() and GameState.armies.has(assigned_aid):
			place_txt = "[color=%s]В отряде: %s[/color]" % [UiText.COL_WARN, str(GameState.armies[assigned_aid].get("name", assigned_aid))]
		desc.text = "[b]%s %s[/b] (Ур. %d • Опыт: %d)\n[color=%s]%s[/color] — %s\n%s" % [
			str(g.get("title", "Стратег")), str(g.get("name", "")),
			int(g.get("level", 1)), int(g.get("xp", 0)),
			UiText.COL_GOLD, str(g.get("trait_name", "")), str(g.get("trait_desc", "")),
			place_txt
		]
		hb.add_child(desc)

		var act_btn := Button.new()
		if is_here:
			act_btn.text = "Отозвать"
			act_btn.pressed.connect(func() -> void:
				var r: Dictionary = GameState.unassign_general(GameState.player_country_id, gid)
				if bool(r.get("ok", false)):
					_emit_toast.call("Полководец отозван в резерв", false)
					_refresh_general_popup()
					refresh()
			)
		else:
			act_btn.theme_type_variation = &"PrimaryButton"
			act_btn.text = "Назначить"
			act_btn.disabled = target_aid.is_empty()
			act_btn.pressed.connect(func() -> void:
				var r: Dictionary = GameState.assign_general_to_army(GameState.player_country_id, gid, target_aid)
				if bool(r.get("ok", false)):
					_emit_toast.call("Назначен полководец: %s" % str(g.get("name", "")), false)
					_close_general_popup()
					refresh()
				else:
					_emit_toast.call(str(r.get("reason", "")), true)
			)
		hb.add_child(act_btn)
		_general_list_vb.add_child(card)


func _on_merge_pressed() -> void:
	if army_manager == null:
		return
	var sel_ids: Array[String] = army_manager.selected_army_ids
	if sel_ids.size() > 1:
		var lead_id: String = sel_ids[0]
		var lead_sub: String = str(GameState.armies.get(lead_id, {}).get("subprovince_id", ""))
		var merged_any: bool = false
		for i in range(1, sel_ids.size()):
			var oid: String = sel_ids[i]
			var o_dict: Dictionary = GameState.armies.get(oid, {})
			if str(o_dict.get("subprovince_id", "")) == lead_sub:
				var mr: Dictionary = GameState.merge_armies(lead_id, oid)
				if bool(mr.get("ok", false)):
					merged_any = true
		if merged_any:
			army_manager.set_selected_army(lead_id)
			_emit_toast.call("Отряды объединены", false)
			_refresh_side_armies.call()
			return
	if army_manager.selected_army_id.is_empty():
		return
	var sel_id: String = army_manager.selected_army_id
	var a: Dictionary = GameState.armies.get(sel_id, {})
	var sid: String = str(a.get("subprovince_id", ""))
	var merged_local: bool = false
	for other in GameState.get_armies_in_subprovince(sid):
		var oid: String = str(other["id"])
		if oid != sel_id and str(other.get("country_id", "")) == GameState.player_country_id:
			var mres: Dictionary = GameState.merge_armies(sel_id, oid)
			if bool(mres.get("ok", false)):
				merged_local = true
	if merged_local:
		_emit_toast.call("Войска объединены", false)
		refresh()
		_refresh_side_armies.call()
	else:
		_emit_toast.call("Нет других ваших отрядов в этой области", true)


func has_player_army_selected() -> bool:
	if army_manager == null:
		return false
	return not army_manager.get_selected_player_armies().is_empty()


func refresh() -> void:
	if hud_panel == null or army_manager == null:
		return

	var multi_ids: Array[String] = []
	for aid in army_manager.selected_army_ids:
		if GameState.armies.has(aid):
			multi_ids.append(aid)

	if multi_ids.is_empty():
		var single: String = army_manager.selected_army_id
		if single.is_empty() or not GameState.armies.has(single):
			hud_panel.visible = false
			multi_cards_scroll.visible = false
			_close_general_popup()
			return
		multi_ids.append(single)

	hud_panel.visible = true

	# Multi-selection bottom strip
	if multi_ids.size() > 1:
		general_portrait.visible = false
		multi_cards_scroll.visible = true
		general_btn.visible = false
		split_btn.visible = false
		disband_btn.visible = false

		var total_str: int = 0
		var any_route: bool = false
		var can_merge: bool = false
		var seen_subs: Dictionary = {}
		for ch in multi_cards_row.get_children():
			ch.queue_free()

		for aid in multi_ids:
			var a: Dictionary = GameState.armies[aid]
			total_str += int(a.get("strength", 0))
			if not (a.get("route_nodes", []) as Array).is_empty():
				any_route = true
			var ssub: String = str(a.get("subprovince_id", ""))
			if seen_subs.has(ssub):
				can_merge = true
			seen_subs[ssub] = true

			var unit_btn := Button.new()
			unit_btn.custom_minimum_size = Vector2(158, 60)
			var gen: Dictionary = GameState.get_army_general(aid)
			var g_tag: String = "\nПолководец: %s" % str(gen.get("name", "")) if not gen.is_empty() else ""
			unit_btn.text = "%s\n%d в. • %d/%d х.%s" % [
				str(a.get("name", "Отряд")),
				int(a.get("strength", 0)),
				int(a.get("moves_left", 0)),
				int(a.get("max_moves", 2)),
				g_tag
			]
			if not gen.is_empty():
				unit_btn.icon = GameAssets.get_general_icon(int(gen.get("portrait_id", 1)))
				unit_btn.expand_icon = true
			unit_btn.pressed.connect(func() -> void:
				if Input.is_key_pressed(KEY_SHIFT):
					army_manager.toggle_army_selection(aid)
				else:
					army_manager.set_selected_army(aid)
			)
			multi_cards_row.add_child(unit_btn)

		merge_btn.visible = true
		merge_btn.disabled = not can_merge
		stop_march_btn.visible = any_route
		hud_label.text = "Выбрано отрядов: [color=%s][b]%d[/b][/color]  •  Общая сила: [color=%s][b]%d[/b][/color] воинов\n[color=%s]ПКМ по карте — марш всеми отрядами[/color]" % [
			UiText.COL_GOLD, multi_ids.size(), UiText.COL_GOOD, total_str, UiText.COL_GOLD
		]
		_layout_dock()
		return

	# Single army view
	multi_cards_scroll.visible = false
	var aid: String = multi_ids[0]
	var a: Dictionary = GameState.armies[aid]
	var cid: String = str(a.get("country_id", ""))
	var is_mine: bool = (cid == GameState.player_country_id)
	var sid: String = str(a.get("subprovince_id", ""))
	var sub_name: String = str(GameData.get_subprovince(sid).get("name", sid))
	var moves_l: int = int(a.get("moves_left", 0))
	var max_m: int = int(a.get("max_moves", 2))
	var strength: int = int(a.get("strength", 0))
	var has_route: bool = not (a.get("route_nodes", []) as Array).is_empty()
	var gen: Dictionary = GameState.get_army_general(aid)

	if not gen.is_empty():
		general_portrait.visible = true
		general_portrait.texture = GameAssets.get_general_icon(int(gen.get("portrait_id", 1)))
		general_portrait.tooltip_text = GeneralsSystem.format_general_summary(gen)
	else:
		general_portrait.visible = false

	if is_mine:
		var gen_line: String = (
			"[color=%s]%s %s (ур. %d)[/color]" % [UiText.COL_GOLD, str(gen.get("title", "")), str(gen.get("name", "")), int(gen.get("level", 1))]
			if not gen.is_empty()
			else "[color=%s]Без полководца[/color]" % UiText.COL_MUTED
		)
		hud_label.text = "[b]%s[/b] — [color=%s]%d воинов[/color] • %s\n%s • Ходы: %d/%d • [color=%s]ПКМ — марш[/color]" % [
			str(a.get("name", "Армия")), UiText.COL_GOLD, strength, gen_line, sub_name, moves_l, max_m, UiText.COL_GOLD
		]
		general_btn.visible = true
		general_btn.text = "Сменить" if not gen.is_empty() else "Полководец"
		split_btn.visible = true
		merge_btn.visible = true
		stop_march_btn.visible = has_route
		disband_btn.visible = true
		split_btn.disabled = strength < 200
		var local_cnt: int = 0
		for other in GameState.get_armies_in_subprovince(sid):
			if str(other.get("country_id", "")) == GameState.player_country_id:
				local_cnt += 1
		merge_btn.disabled = local_cnt < 2
	else:
		_close_general_popup()
		var owner_name: String = str(GameData.get_province(cid).get("country_name", cid))
		var rel_tag: String = "[color=%s]Враг[/color]" % UiText.COL_DANGER if GameState.are_at_war(GameState.player_country_id, cid) else ("[color=%s]Союзник[/color]" % UiText.COL_GOOD if GameState.are_allied(GameState.player_country_id, cid) else "Нейтральная")
		var gen_note: String = " • Полководец: %s" % str(gen.get("name", "")) if not gen.is_empty() else ""
		hud_label.text = "[b]%s[/b] (%s • %s)%s\nСила: [color=%s]%d[/color] | Позиция: %s" % [
			str(a.get("name", "Армия")), owner_name, rel_tag, gen_note, UiText.COL_GOLD, strength, sub_name
		]
		general_btn.visible = false
		split_btn.visible = false
		merge_btn.visible = false
		stop_march_btn.visible = false
		disband_btn.visible = false

	_layout_dock()
