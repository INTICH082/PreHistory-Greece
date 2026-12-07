class_name ForeignPanelController
extends RefCounted

## Manages ForeignPanel: foreign state info, diplomacy actions, confirm on war, peace shortcut, and army march button.

var foreign_panel: PanelContainer
var foreign_flag: TextureRect
var foreign_country_name: Label
var foreign_prov_sub: Label
var foreign_gov_icon: TextureRect
var close_foreign_btn: Button
var foreign_info_label: RichTextLabel
var btn_embassy: Button
var btn_alliance: Button
var btn_war: Button
var btn_open_dip: Button
var foreign_march_btn: Button

var selected_foreign_id: String = ""
var selected_subprovince_id: String = ""

var _emit_toast: Callable
var _open_dip_modal: Callable
var _issue_march: Callable
var _ask_confirm: Callable
var _has_player_army_selected: Callable


func setup(
	nodes: Dictionary,
	emit_toast_cb: Callable,
	open_dip_cb: Callable,
	issue_march_cb: Callable,
	ask_confirm_cb: Callable,
	has_army_cb: Callable
) -> void:
	foreign_panel = nodes.get("foreign_panel") as PanelContainer
	foreign_flag = nodes.get("foreign_flag") as TextureRect
	foreign_country_name = nodes.get("foreign_country_name") as Label
	foreign_prov_sub = nodes.get("foreign_prov_sub") as Label
	foreign_gov_icon = nodes.get("foreign_gov_icon") as TextureRect
	close_foreign_btn = nodes.get("close_foreign_btn") as Button
	foreign_info_label = nodes.get("foreign_info_label") as RichTextLabel
	btn_embassy = nodes.get("btn_embassy") as Button
	btn_alliance = nodes.get("btn_alliance") as Button
	btn_war = nodes.get("btn_war") as Button
	btn_open_dip = nodes.get("btn_open_dip") as Button
	_emit_toast = emit_toast_cb
	_open_dip_modal = open_dip_cb
	_issue_march = issue_march_cb
	_ask_confirm = ask_confirm_cb
	_has_player_army_selected = has_army_cb

	if close_foreign_btn != null:
		close_foreign_btn.pressed.connect(hide)
	if btn_embassy != null:
		btn_embassy.pressed.connect(func() -> void:
			if selected_foreign_id.is_empty():
				return
			var res: Dictionary = GameState.improve_relations(GameState.player_country_id, selected_foreign_id)
			_emit_toast.call("Отношения улучшены" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
			refresh()
		)
	if btn_alliance != null:
		btn_alliance.pressed.connect(func() -> void:
			if selected_foreign_id.is_empty():
				return
			var res: Dictionary = GameState.toggle_alliance(GameState.player_country_id, selected_foreign_id)
			_emit_toast.call("Союз обновлён" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
			refresh()
		)
	if btn_war != null:
		btn_war.theme_type_variation = &"DangerButton"
		btn_war.pressed.connect(func() -> void:
			if selected_foreign_id.is_empty():
				return
			var cname: String = str(GameData.get_province(selected_foreign_id).get("country_name", selected_foreign_id))
			var on_war := func() -> void:
				var res: Dictionary = GameState.declare_war(GameState.player_country_id, selected_foreign_id)
				_emit_toast.call("Объявлена война!" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
				refresh()
			_ask_confirm.call(
				"Объявление войны",
				"Объявить войну державе [b]%s[/b]? Её союзники могут вступить в войну." % cname,
				on_war,
				"Объявить войну",
				true
			)
		)
	if btn_open_dip != null:
		btn_open_dip.pressed.connect(func() -> void:
			_open_dip_modal.call()
		)
	if foreign_panel != null and btn_open_dip != null:
		var fv: VBoxContainer = btn_open_dip.get_parent() as VBoxContainer
		if fv != null:
			foreign_march_btn = Button.new()
			foreign_march_btn.text = "Марш выбранного отряда сюда"
			foreign_march_btn.theme_type_variation = &"PrimaryButton"
			foreign_march_btn.visible = false
			foreign_march_btn.pressed.connect(func() -> void:
				if not selected_subprovince_id.is_empty():
					_issue_march.call(selected_subprovince_id)
			)
			fv.add_child(foreign_march_btn)


func show_for(owner_id: String, sub_id: String) -> void:
	selected_foreign_id = owner_id
	selected_subprovince_id = sub_id
	refresh()
	if foreign_panel != null:
		foreign_panel.visible = true


func hide() -> void:
	if foreign_panel != null:
		foreign_panel.visible = false


func is_open() -> bool:
	return foreign_panel != null and foreign_panel.visible


func refresh() -> void:
	if foreign_panel == null or selected_foreign_id.is_empty():
		return
	var player_id: String = GameState.player_country_id
	var prov: Dictionary = GameData.get_province(selected_foreign_id)
	var oc: Dictionary = GameState.countries.get(selected_foreign_id, {})
	var gov_id: String = str(oc.get("government", "monarchy"))
	var gov: Dictionary = GameData.get_government(gov_id)
	var rel: int = GameState.get_relation(player_id, selected_foreign_id)
	var allied: bool = GameState.are_allied(player_id, selected_foreign_id)
	var at_war: bool = GameState.are_at_war(player_id, selected_foreign_id)
	var st: Dictionary = GameState.get_country_statistics(selected_foreign_id)

	if foreign_flag != null:
		foreign_flag.texture = GameAssets.get_country_flag(selected_foreign_id)
	if foreign_gov_icon != null:
		foreign_gov_icon.texture = GameAssets.get_government_icon(gov_id)
	if foreign_country_name != null:
		foreign_country_name.text = str(prov.get("country_name", selected_foreign_id))
	if foreign_prov_sub != null:
		foreign_prov_sub.text = "%s • %s" % [str(prov.get("province_name", "")), str(gov.get("name", ""))]

	var status_str: String = "[color=%s]Война (%+d%%)[/color]" % [UiText.COL_DANGER, DiplomacyWarSystem.get_war_score_for(player_id, selected_foreign_id, GameState)] if at_war else ("[color=%s]Союзник[/color]" % UiText.COL_GOOD if allied else "Нейтралитет")
	var rel_col: String = UiText.COL_GOOD if rel >= 20 else (UiText.COL_DANGER if rel <= -20 else UiText.COL_GOLD)
	var sub_txt: String = ""
	if not selected_subprovince_id.is_empty():
		var sub_d: Dictionary = GameData.get_subprovince(selected_subprovince_id)
		var req_t: int = GameState.get_subprovince_capture_required(selected_subprovince_id)
		var cap_st: Dictionary = GameState.get_subprovince_capture_state(selected_subprovince_id)
		var siege_str: String = ""
		if not cap_st.is_empty():
			siege_str = " | [color=%s]Осада: %d/%d ход.[/color]" % [UiText.COL_WARN, int(cap_st.get("turns", 0)), req_t]
		sub_txt = "\nОбласть: [b]%s[/b] (захват: %d х.)%s" % [str(sub_d.get("name", selected_subprovince_id)), req_t, siege_str]

	if foreign_info_label != null:
		foreign_info_label.text = (
			"Статус: %s   |   Отношения: [color=%s]%+d[/color]%s\n" % [status_str, rel_col, rel, sub_txt]
			+ "Провинций: %d  |  Городов: %d  |  Военная мощь: %.1f" % [
				int(st.get("provinces", 1)), int(st.get("cities", 1)), float(st.get("military", 1.0))
			]
		)

	var imp_cost: int = int(round(10.0 * ModifierEngine.get_diplomacy_cost_multiplier(player_id, GameState)))
	var ally_cost: int = int(round(20.0 * ModifierEngine.get_diplomacy_cost_multiplier(player_id, GameState)))
	if btn_embassy != null:
		btn_embassy.text = "Посольство: улучшить (%d Вл.)" % imp_cost
		btn_embassy.disabled = at_war
	if btn_alliance != null:
		btn_alliance.text = "Разорвать союз" if allied else "Заключить союз (%d Вл.)" % ally_cost
		btn_alliance.disabled = at_war
	if btn_war != null:
		btn_war.disabled = at_war
	if btn_open_dip != null:
		btn_open_dip.text = "Мирные переговоры / Дипломатия" if at_war else "Открыть Дипломатию"
	if foreign_march_btn != null:
		foreign_march_btn.visible = bool(_has_player_army_selected.call()) and not selected_subprovince_id.is_empty()
	_refit_panel.call_deferred()


func _refit_panel() -> void:
	if foreign_panel == null or not foreign_panel.visible:
		return
	var min_sz: Vector2 = foreign_panel.get_combined_minimum_size()
	var vp: Vector2 = foreign_panel.get_viewport_rect().size
	var target_w: float = clampf(maxf(360.0, min_sz.x + 8.0), 340.0, maxf(380.0, vp.x - 320.0))
	var target_h: float = clampf(min_sz.y + 4.0, 220.0, maxf(260.0, vp.y - 120.0))
	foreign_panel.offset_left = 196.0
	foreign_panel.offset_right = 196.0 + target_w
	foreign_panel.offset_top = 64.0
	foreign_panel.offset_bottom = 64.0 + target_h
