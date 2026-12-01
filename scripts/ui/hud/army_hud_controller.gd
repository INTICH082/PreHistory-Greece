class_name ArmyHudController
extends RefCounted

## Manages SelectedArmyHUD: player army controls (split, merge, cancel march, disband)
## and read-only inspection for visible foreign armies.

var hud_panel: PanelContainer
var hud_label: RichTextLabel
var split_btn: Button
var merge_btn: Button
var stop_march_btn: Button
var disband_btn: Button
var cancel_btn: Button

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
	army_manager = p_army_manager
	_emit_toast = emit_toast_cb
	_refresh_side_armies = refresh_side_cb
	_ask_confirm = ask_confirm_cb
	if ui_layer == null:
		return

	hud_panel = PanelContainer.new()
	hud_panel.name = "SelectedArmyHUD"
	hud_panel.visible = false
	hud_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hud_panel.offset_left = -330
	hud_panel.offset_right = 330
	hud_panel.offset_top = -108
	hud_panel.offset_bottom = -42
	ui_layer.add_child(hud_panel)

	var mg := MarginContainer.new()
	mg.add_theme_constant_override("margin_left", 12)
	mg.add_theme_constant_override("margin_right", 12)
	mg.add_theme_constant_override("margin_top", 8)
	mg.add_theme_constant_override("margin_bottom", 8)
	hud_panel.add_child(mg)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	mg.add_child(hb)

	hud_label = RichTextLabel.new()
	hud_label.bbcode_enabled = true
	hud_label.fit_content = true
	hud_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hud_label.scroll_active = false
	hb.add_child(hud_label)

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
	hb.add_child(split_btn)

	merge_btn = Button.new()
	merge_btn.text = "Объединить"
	merge_btn.tooltip_text = "Объединить все дружественные отряды в этой мини-провинции"
	merge_btn.pressed.connect(func() -> void:
		if army_manager == null or army_manager.selected_army_id.is_empty():
			return
		var sel_id: String = army_manager.selected_army_id
		var a: Dictionary = GameState.armies.get(sel_id, {})
		var sid: String = str(a.get("subprovince_id", ""))
		var merged_any: bool = false
		for other in GameState.get_armies_in_subprovince(sid):
			var oid: String = str(other["id"])
			if oid != sel_id and str(other.get("country_id", "")) == GameState.player_country_id:
				var mres: Dictionary = GameState.merge_armies(sel_id, oid)
				if bool(mres.get("ok", false)):
					merged_any = true
		if merged_any:
			_emit_toast.call("Войска объединены", false)
			refresh()
			_refresh_side_armies.call()
		else:
			_emit_toast.call("Нет других ваших отрядов в этой области", true)
	)
	hb.add_child(merge_btn)

	stop_march_btn = Button.new()
	stop_march_btn.text = "Стоп"
	stop_march_btn.tooltip_text = "Отменить запланированный маршрут марша"
	stop_march_btn.pressed.connect(func() -> void:
		if army_manager == null or army_manager.selected_army_id.is_empty():
			return
		GameState.cancel_army_march(army_manager.selected_army_id)
		_emit_toast.call("Маршрут отменён", false)
		refresh()
	)
	hb.add_child(stop_march_btn)

	disband_btn = Button.new()
	disband_btn.text = "Распустить"
	disband_btn.tooltip_text = "Распустить отряд (возвращает 50% воинов в Граждане)"
	disband_btn.pressed.connect(func() -> void:
		if army_manager == null or army_manager.selected_army_id.is_empty():
			return
		var aid: String = army_manager.selected_army_id
		var a: Dictionary = GameState.armies.get(aid, {})
		_ask_confirm.call(
			"Роспуск войска",
			"Распустить [b]%s[/b] (%d воинов)? Половина бойцов вернётся в Граждане." % [str(a.get("name", "Отряд")), int(a.get("strength", 0))],
			func() -> void:
				var dres: Dictionary = GameState.disband_army(aid)
				if bool(dres.get("ok", false)):
					army_manager.set_selected_army("")
					_emit_toast.call("Войско распущено", false)
					_refresh_side_armies.call()
			,
			"Распустить"
		)
	)
	hb.add_child(disband_btn)

	cancel_btn = Button.new()
	cancel_btn.text = "✕"
	cancel_btn.pressed.connect(func() -> void:
		if army_manager != null:
			army_manager.set_selected_army("")
	)
	hb.add_child(cancel_btn)


func has_player_army_selected() -> bool:
	if army_manager == null or army_manager.selected_army_id.is_empty():
		return false
	var a: Dictionary = GameState.armies.get(army_manager.selected_army_id, {})
	return not a.is_empty() and str(a.get("country_id", "")) == GameState.player_country_id


func refresh() -> void:
	if hud_panel == null or army_manager == null:
		return
	var aid: String = army_manager.selected_army_id
	if aid.is_empty() or not GameState.armies.has(aid):
		hud_panel.visible = false
		return

	var a: Dictionary = GameState.armies[aid]
	var cid: String = str(a.get("country_id", ""))
	var is_mine: bool = (cid == GameState.player_country_id)
	var sid: String = str(a.get("subprovince_id", ""))
	var sub_name: String = str(GameData.get_subprovince(sid).get("name", sid))
	var moves_l: int = int(a.get("moves_left", 0))
	var max_m: int = int(a.get("max_moves", 2))
	var strength: int = int(a.get("strength", 0))
	var has_route: bool = not (a.get("route_nodes", []) as Array).is_empty()

	hud_panel.visible = true
	if is_mine:
		if hud_label != null:
			hud_label.text = "[b]%s[/b] — %d воинов\nСтоит: %s | Ходы: %d/%d | [color=#e8c97e]ПКМ по карте — марш[/color]" % [
				str(a.get("name", "Армия")), strength, sub_name, moves_l, max_m
			]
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
		var owner_name: String = str(GameData.get_province(cid).get("country_name", cid))
		var rel_tag: String = "[color=#d96b64]Враг[/color]" if GameState.are_at_war(GameState.player_country_id, cid) else ("[color=#5cba86]Союзник[/color]" if GameState.are_allied(GameState.player_country_id, cid) else "Нейтральная")
		if hud_label != null:
			hud_label.text = "[b]%s[/b] (%s • %s)\nСила: [color=#e8c97e]%d[/color] | Позиция: %s" % [
				str(a.get("name", "Армия")), owner_name, rel_tag, strength, sub_name
			]
		split_btn.visible = false
		merge_btn.visible = false
		stop_march_btn.visible = false
		disband_btn.visible = false
