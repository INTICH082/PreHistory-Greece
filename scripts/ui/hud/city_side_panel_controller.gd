class_name CitySidePanelController
extends RefCounted

## Manages SidePanel: province/subprovince info, city dropdown, construction queue cancel,
## building cards (with demolish), and local army recruitment/selection.

var side_panel: PanelContainer
var province_owner_flag: TextureRect
var province_owner_gov: TextureRect
var province_biome_icon: TextureRect
var province_info_label: RichTextLabel
var deposits_row: HBoxContainer
var city_select: OptionButton
var city_summary_label: RichTextLabel
var buildings_list: VBoxContainer
var side_army_box: VBoxContainer

var selected_province_id: String = ""
var selected_subprovince_id: String = ""
var selected_city_id: String = ""

var _emit_toast: Callable
var _on_army_pick: Callable
var _ask_confirm: Callable


func setup(
	nodes: Dictionary,
	emit_toast_cb: Callable,
	on_army_pick_cb: Callable,
	ask_confirm_cb: Callable
) -> void:
	side_panel = nodes.get("side_panel") as PanelContainer
	province_owner_flag = nodes.get("province_owner_flag") as TextureRect
	province_owner_gov = nodes.get("province_owner_gov") as TextureRect
	province_biome_icon = nodes.get("province_biome_icon") as TextureRect
	province_info_label = nodes.get("province_info_label") as RichTextLabel
	deposits_row = nodes.get("deposits_row") as HBoxContainer
	city_select = nodes.get("city_select") as OptionButton
	city_summary_label = nodes.get("city_summary_label") as RichTextLabel
	buildings_list = nodes.get("buildings_list") as VBoxContainer
	_emit_toast = emit_toast_cb
	_on_army_pick = on_army_pick_cb
	_ask_confirm = ask_confirm_cb

	if province_info_label != null:
		var parent_v: Control = province_info_label.get_parent() as Control
		if parent_v != null:
			side_army_box = VBoxContainer.new()
			side_army_box.name = "SideArmyBox"
			side_army_box.add_theme_constant_override("separation", 4)
			parent_v.add_child(side_army_box)
			parent_v.move_child(side_army_box, province_info_label.get_index() + 1)

	if city_select != null and not city_select.item_selected.is_connected(on_city_dropdown_selected):
		city_select.item_selected.connect(on_city_dropdown_selected)


func render_province(prov: Dictionary, sub_id: String) -> void:
	if province_info_label == null:
		return
	selected_subprovince_id = sub_id
	if prov.is_empty():
		selected_province_id = ""
		selected_city_id = ""
		province_info_label.text = "[b]Море[/b]\nВыберите одну из 15 провинций Эллады."
		if city_select != null:
			city_select.clear()
		refresh_selected_city_ui()
		return

	var pid: String = str(prov.get("id", ""))
	selected_province_id = pid
	var gp: Dictionary = GameData.get_province(pid)
	var owner_id: String = GameState.get_subprovince_owner(sub_id) if not sub_id.is_empty() else str(GameState.province_owners.get(pid, pid))
	if owner_id.is_empty():
		owner_id = str(GameState.province_owners.get(pid, pid))

	var owner_gp: Dictionary = GameData.get_province(owner_id)
	var stats: Dictionary = prov.get("terrain_stats", {})
	var deposits: Dictionary = gp.get("trade_resource_deposits", {})
	var bio_id: String = str(prov.get("dominant_biome", "mediterranean_hills"))
	var bio: Dictionary = GameData.get_biome(bio_id)
	var bio_fx: Dictionary = bio.get("effects", {})

	var mod_parts: PackedStringArray = PackedStringArray()
	var atk_m: int = int(round(float(bio_fx.get("attacker_mod", 0.0)) * 100.0))
	var def_m: int = int(round(float(bio_fx.get("defender_mod", 0.0)) * 100.0))
	var spd_m: int = int(round(float(bio_fx.get("movement_speed_mod", 0.0)) * 100.0))
	var att_m: int = int(round(float(bio_fx.get("attrition_per_turn", 0.0)) * 100.0))
	if atk_m != 0:
		mod_parts.append("Атака %+d%%" % atk_m)
	if def_m != 0:
		mod_parts.append("Оборона %+d%%" % def_m)
	if spd_m != 0:
		mod_parts.append("Марш %+d%%" % spd_m)
	if att_m > 0:
		mod_parts.append("Истощение %d%%" % att_m)

	var coastal_str: String = "Прибрежная" if bool(prov.get("is_coastal_actual", true)) else "Континентальная"
	var prov_cities: Array = GameData.get_province_cities(pid)
	var owner_c: Dictionary = GameState.countries.get(owner_id, {})
	var owner_gov_id: String = str(owner_c.get("government", "monarchy"))
	var gov_data: Dictionary = GameData.get_government(owner_gov_id)

	if province_owner_flag != null:
		province_owner_flag.texture = GameAssets.get_country_flag(owner_id)
	if province_owner_gov != null:
		province_owner_gov.texture = GameAssets.get_government_icon(owner_gov_id)
		province_owner_gov.tooltip_text = str(gov_data.get("name", owner_gov_id))
	if province_biome_icon != null:
		province_biome_icon.texture = GameAssets.get_biome_icon(bio_id)
		province_biome_icon.tooltip_text = GameAssets.format_biome_tooltip(bio_id)

	if deposits_row != null:
		for ch in deposits_row.get_children():
			ch.queue_free()
		for k_var in deposits.keys():
			var rk: String = str(k_var)
			var box := HBoxContainer.new()
			box.add_theme_constant_override("separation", 4)
			var r_ico := TextureRect.new()
			r_ico.custom_minimum_size = Vector2(22, 22)
			r_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			r_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			r_ico.texture = GameAssets.get_resource_icon(rk)
			box.add_child(r_ico)
			var r_lbl := Label.new()
			r_lbl.theme_type_variation = &"MutedLabel"
			r_lbl.text = "%s" % str(deposits[k_var])
			box.add_child(r_lbl)
			box.tooltip_text = "Залежи: %s (%s)" % [UiText.get_resource_name(rk), str(deposits[k_var])]
			deposits_row.add_child(box)

	province_info_label.text = (
		"[b]%s[/b] — %s (%s)\n" % [
			str(prov.get("province_name", pid)),
			str(owner_gp.get("country_name", owner_id)),
			str(gov_data.get("name", ""))
		]
		+ "%s | Городов: %d | Плодородие: %.0f%%\n" % [coastal_str, prov_cities.size(), float(stats.get("fertility", 0.0)) * 100.0]
		+ "Биом: [b]%s[/b] (%s)" % [
			str(bio.get("name", bio_id)),
			", ".join(mod_parts) if not mod_parts.is_empty() else "без штрафов"
		]
	)
	if not sub_id.is_empty():
		var sub_d: Dictionary = GameData.get_subprovince(sub_id)
		var req_t: int = GameState.get_subprovince_capture_required(sub_id)
		var cap_st: Dictionary = GameState.get_subprovince_capture_state(sub_id)
		var cap_tag: String = "Столица (%d х.)" % req_t if bool(sub_d.get("is_capital", false)) else "Область (%d х.)" % req_t
		var siege_line: String = ""
		if not cap_st.is_empty():
			siege_line = " • [color=%s]Осада %d/%d[/color]" % [UiText.COL_WARN, int(cap_st.get("turns", 0)), req_t]
		province_info_label.text += "\nМини-провинция: [b]%s[/b] [%s]%s" % [str(sub_d.get("name", sub_id)), cap_tag, siege_line]

	refresh_side_army_box()
	_populate_city_dropdown(pid)


func _populate_city_dropdown(province_id: String) -> void:
	if city_select == null:
		return
	city_select.clear()
	var player_id: String = GameState.player_country_id
	var all_prov_cities: Array = GameData.get_province_cities(province_id)
	var own_cities: Array = []
	for c_var in all_prov_cities:
		var c: Dictionary = c_var
		if GameState.get_city_owner(str(c["id"])) == player_id:
			own_cities.append(c)

	# Also include any cities owned by player inside selected subprovince even if province_owners differs
	if not selected_subprovince_id.is_empty():
		for c_var in GameData.get_subprovince_cities(selected_subprovince_id):
			var c: Dictionary = c_var
			if GameState.get_city_owner(str(c["id"])) == player_id and not own_cities.has(c):
				own_cities.append(c)

	var cap_idx: int = 0
	for i in range(own_cities.size()):
		var c: Dictionary = own_cities[i]
		var cid: String = str(c["id"])
		city_select.add_item(_format_city_dropdown_label(c), i)
		city_select.set_item_metadata(i, cid)
		if bool(c.get("is_capital", false)):
			cap_idx = i

	if own_cities.size() > 0:
		city_select.select(cap_idx)
		selected_city_id = str(city_select.get_item_metadata(cap_idx))
	else:
		selected_city_id = ""
	refresh_selected_city_ui()


func select_city_by_id(city_id: String) -> bool:
	if city_select == null:
		return false
	for i in range(city_select.item_count):
		if str(city_select.get_item_metadata(i)) == city_id:
			city_select.select(i)
			selected_city_id = city_id
			refresh_selected_city_ui()
			return true
	return false


func _format_city_dropdown_label(city: Dictionary) -> String:
	var cid: String = str(city["id"])
	var used: int = GameState.get_city_used_slots(cid)
	var max_s: int = GameState.get_city_max_slots(cid)
	var tag: String = "Столица" if bool(city.get("is_capital", false)) else "Город"
	return "%s (%s, %d/%d)" % [str(city.get("name", cid)), tag, used, max_s]


func refresh_city_dropdown_labels() -> void:
	if city_select == null:
		return
	for i in range(city_select.item_count):
		var cid: String = str(city_select.get_item_metadata(i))
		var city: Dictionary = GameData.get_city(cid)
		if not city.is_empty():
			city_select.set_item_text(i, _format_city_dropdown_label(city))


func on_city_dropdown_selected(index: int) -> void:
	if city_select == null or index < 0:
		return
	selected_city_id = str(city_select.get_item_metadata(index))
	refresh_selected_city_ui()


func refresh_selected_city_ui() -> void:
	if buildings_list == null or city_summary_label == null:
		return

	for child in buildings_list.get_children():
		child.queue_free()

	if selected_city_id.is_empty():
		city_summary_label.text = "Нет доступных городов под вашим контролем."
		return

	var city: Dictionary = GameData.get_city(selected_city_id)
	var used_slots: int = GameState.get_city_used_slots(selected_city_id)
	var max_slots: int = GameState.get_city_max_slots(selected_city_id)
	var coast_txt: String = "Прибрежный порт" if bool(city.get("is_coastal", false)) else "Внутренний город"
	var role_txt: String = "[b]Столица[/b]" if bool(city.get("is_capital", false)) else "[b]Полис / Город[/b]"

	var queue: Dictionary = GameState.city_construction_queue.get(selected_city_id, {})
	var queue_bid: String = str(queue.get("building_id", ""))
	var queue_txt: String = ""
	if not queue.is_empty():
		var qb: Dictionary = GameData.get_building(queue_bid)
		queue_txt = "\n[color=%s]Очередь: %s (ур. %d, ост. %d х.)[/color]" % [
			UiText.COL_GOLD,
			str(qb.get("name", "")),
			int(queue.get("target_level", 1)),
			int(queue.get("turns_left", 1))
		]

	city_summary_label.text = "%s: [b]%s[/b] (%s)\nСлоты застройки: [b]%d / %d[/b]%s" % [
		role_txt,
		str(city.get("name", selected_city_id)),
		coast_txt,
		used_slots,
		max_slots,
		queue_txt
	]

	# Multi-city construction strip across player empire
	var player_id: String = GameState.player_country_id
	var active_queues: Array[Dictionary] = []
	for q_cid_var in GameState.city_construction_queue.keys():
		var q_cid: String = str(q_cid_var)
		if GameState.get_city_owner(q_cid) == player_id:
			var q_data: Dictionary = GameState.city_construction_queue[q_cid]
			if not q_data.is_empty():
				active_queues.append({"city_id": q_cid, "queue": q_data})
	if not active_queues.is_empty():
		var strip := VBoxContainer.new()
		strip.add_theme_constant_override("separation", 3)
		var s_lbl := Label.new()
		s_lbl.theme_type_variation = &"MutedLabel"
		s_lbl.add_theme_font_size_override("font_size", 11)
		s_lbl.text = "Стройки державы (%d):" % active_queues.size()
		strip.add_child(s_lbl)
		var flow := HFlowContainer.new()
		flow.add_theme_constant_override("h_separation", 4)
		flow.add_theme_constant_override("v_separation", 4)
		for aq in active_queues:
			var aq_cid: String = str(aq["city_id"])
			var aq_q: Dictionary = aq["queue"]
			var aq_city: Dictionary = GameData.get_city(aq_cid)
			var aq_bld: Dictionary = GameData.get_building(str(aq_q.get("building_id", "")))
			var pill := Button.new()
			pill.add_theme_font_size_override("font_size", 11)
			pill.theme_type_variation = &"PrimaryButton" if aq_cid == selected_city_id else &"Button"
			pill.text = "%s: %s (%d х.)" % [str(aq_city.get("name", aq_cid)), str(aq_bld.get("name", "")), int(aq_q.get("turns_left", 1))]
			pill.pressed.connect(func() -> void:
				var aq_pid: String = str(aq_city.get("province_id", ""))
				if not aq_pid.is_empty() and aq_pid != selected_province_id:
					render_province(GameData.get_province(aq_pid), str(aq_city.get("subprovince_id", "")))
				select_city_by_id(aq_cid)
			)
			flow.add_child(pill)
		strip.add_child(flow)
		buildings_list.add_child(strip)

	# Visual ActiveConstructionCard for the current city
	if not queue.is_empty():
		var q_bld: Dictionary = GameData.get_building(queue_bid)
		var q_lvl: int = int(queue.get("target_level", 1))
		var left_t: int = maxi(0, int(queue.get("turns_left", 1)))
		var total_t: int = maxi(left_t, int(queue.get("total_turns", left_t)))
		var done_t: int = maxi(0, total_t - left_t)
		var pct: float = (float(done_t) / float(maxi(1, total_t))) * 100.0
		if done_t == 0 and total_t > 0:
			pct = maxf(pct, 12.0)

		var q_card := PanelContainer.new()
		q_card.theme_type_variation = &"SubtlePanel"
		var q_vb := VBoxContainer.new()
		q_vb.add_theme_constant_override("separation", 6)
		q_card.add_child(q_vb)

		var q_hb := HBoxContainer.new()
		q_hb.add_theme_constant_override("separation", 10)
		q_vb.add_child(q_hb)

		var q_ico := TextureRect.new()
		q_ico.custom_minimum_size = Vector2(46, 40)
		q_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		q_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		q_ico.texture = GameAssets.get_building_icon(queue_bid, clampi(q_lvl, 1, 3))
		q_hb.add_child(q_ico)

		var q_info := VBoxContainer.new()
		q_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		q_info.add_theme_constant_override("separation", 3)
		q_hb.add_child(q_info)

		var q_title := RichTextLabel.new()
		q_title.bbcode_enabled = true
		q_title.fit_content = true
		q_title.scroll_active = false
		q_title.text = "[color=%s][b]В процессе: %s[/b][/color] (Ур. %d)\n[color=%s]Прогресс: %d / %d х. (осталось %d х.)[/color]" % [
			UiText.COL_GOLD, str(q_bld.get("name", queue_bid)), q_lvl,
			UiText.COL_IVORY, done_t, total_t, left_t
		]
		q_info.add_child(q_title)

		var q_pb := ProgressBar.new()
		q_pb.max_value = 100.0
		q_pb.value = pct
		q_pb.show_percentage = false
		q_pb.custom_minimum_size = Vector2(0, 10)
		q_info.add_child(q_pb)

		var cancel_btn := Button.new()
		cancel_btn.theme_type_variation = &"DangerButton"
		cancel_btn.add_theme_font_size_override("font_size", 11)
		cancel_btn.text = "Отменить (75% возврат)"
		cancel_btn.pressed.connect(func() -> void:
			var cres: Dictionary = GameState.cancel_construction_in_city(GameState.player_country_id, selected_city_id)
			if bool(cres.get("ok", false)):
				_emit_toast.call("Строительство отменено, ресурсы возвращены", false)
				refresh_city_dropdown_labels()
				refresh_selected_city_ui()
		)
		q_vb.add_child(cancel_btn)
		buildings_list.add_child(q_card)

	var cost_mult: float = ModifierEngine.get_building_cost_multiplier(GameState.player_country_id, GameState)
	var speed_bonus: float = ModifierEngine.get_building_speed_bonus(GameState.player_country_id, GameState)
	var c_res: Dictionary = GameState.countries.get(player_id, {}).get("resources", {})
	var have_treas: float = float(c_res.get("treasury", 0.0))
	var have_prod: float = float(c_res.get("production", 0.0))

	for b_var in GameData.buildings:
		var bld: Dictionary = b_var
		var bid: String = str(bld["id"])
		var lvl: int = GameState.get_city_building_level(selected_city_id, bid)
		var max_lvl: int = int(bld.get("max_level", 3))
		var is_queued_here: bool = (not queue_bid.is_empty() and queue_bid == bid)
		var check: Dictionary = GameState.can_build_in_city(GameState.player_country_id, selected_city_id, bid)
		var can_build: bool = bool(check.get("ok", false))

		var card := PanelContainer.new()
		card.theme_type_variation = &"SubtlePanel" if (lvl > 0 or is_queued_here) else &"CardPanel"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.tooltip_text = str(bld.get("description", ""))

		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var icon_tier: int = clampi(lvl if lvl > 0 else 1, 1, 3)
		var b_icon := TextureRect.new()
		b_icon.custom_minimum_size = Vector2(54, 46)
		b_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		b_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		b_icon.texture = GameAssets.get_building_icon(bid, icon_tier)
		row.add_child(b_icon)

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 2)
		row.add_child(info_v)

		var name_lbl := Label.new()
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_lbl.text = "%s  [Ур. %d/%d]%s" % [str(bld["name"]), lvl, max_lvl, "  (Строится)" if is_queued_here else ""]
		if is_queued_here:
			name_lbl.modulate = Color(0.95, 0.85, 0.50)
		info_v.add_child(name_lbl)

		if lvl >= max_lvl:
			var max_lbl := Label.new()
			max_lbl.theme_type_variation = &"MutedLabel"
			max_lbl.text = "Максимальный уровень"
			info_v.add_child(max_lbl)
		else:
			var levels: Array = bld.get("levels", [])
			var next_lvl: Dictionary = levels[lvl] if lvl < levels.size() else {}
			var cost_t: int = int(round(float(next_lvl.get("cost_treasury", 0)) * cost_mult))
			var cost_p: int = int(round(float(next_lvl.get("cost_production", 0)) * cost_mult))
			var base_t: int = maxi(1, int(next_lvl.get("build_turns", 1)))
			var turns: int = maxi(1, int(round(float(base_t) / (1.0 + speed_bonus))))
			var cost_h := HBoxContainer.new()
			cost_h.add_theme_constant_override("separation", 8)
			info_v.add_child(cost_h)

			var t_ico := TextureRect.new()
			t_ico.custom_minimum_size = Vector2(16, 16)
			t_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			t_ico.texture = GameAssets.get_resource_icon("treasury")
			cost_h.add_child(t_ico)

			var t_lbl := Label.new()
			t_lbl.theme_type_variation = &"MutedLabel"
			t_lbl.modulate = Color(0.92, 0.45, 0.42) if have_treas < float(cost_t) else Color.WHITE
			t_lbl.text = "%d" % cost_t
			cost_h.add_child(t_lbl)

			var p_ico := TextureRect.new()
			p_ico.custom_minimum_size = Vector2(16, 16)
			p_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			p_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			p_ico.texture = GameAssets.get_resource_icon("production")
			cost_h.add_child(p_ico)

			var p_lbl := Label.new()
			p_lbl.theme_type_variation = &"MutedLabel"
			p_lbl.modulate = Color(0.92, 0.45, 0.42) if have_prod < float(cost_p) else Color.WHITE
			p_lbl.text = "%d  •  %d х." % [cost_p, turns]
			cost_h.add_child(p_lbl)

			if not can_build and not is_queued_here:
				var reason_lbl := Label.new()
				reason_lbl.theme_type_variation = &"MutedLabel"
				reason_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				reason_lbl.modulate = Color(0.85, 0.42, 0.39, 1.0)
				reason_lbl.text = str(check.get("reason", ""))
				info_v.add_child(reason_lbl)

		var act_v := VBoxContainer.new()
		act_v.add_theme_constant_override("separation", 4)
		row.add_child(act_v)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(88, 30)
		if is_queued_here:
			btn.text = "%d х." % int(queue.get("turns_left", 1))
			btn.disabled = true
		elif lvl >= max_lvl:
			btn.text = "Макс"
			btn.disabled = true
		else:
			btn.text = "Улучш." if lvl > 0 else "Постр."
			btn.disabled = not can_build
		btn.pressed.connect(_on_build_button_pressed.bind(bid))
		act_v.add_child(btn)

		if lvl > 0:
			var dem_btn := Button.new()
			dem_btn.theme_type_variation = &"DangerButton"
			dem_btn.custom_minimum_size = Vector2(88, 24)
			dem_btn.add_theme_font_size_override("font_size", 11)
			dem_btn.text = "Снести"
			dem_btn.pressed.connect(func() -> void:
				var on_demolish := func() -> void:
					var dres: Dictionary = GameState.demolish_building_in_city(GameState.player_country_id, selected_city_id, bid)
					if bool(dres.get("ok", false)):
						_emit_toast.call("Постройка снесена", false)
						refresh_city_dropdown_labels()
						refresh_selected_city_ui()
				_ask_confirm.call(
					"Снос постройки",
					"Снести [b]%s[/b] в этом городе? Слот освободится." % str(bld["name"]),
					on_demolish,
					"Снести"
				)
			)
			act_v.add_child(dem_btn)

		buildings_list.add_child(card)


func _on_build_button_pressed(building_id: String) -> void:
	if selected_city_id.is_empty():
		return
	var res: Dictionary = GameState.start_construction_in_city(GameState.player_country_id, selected_city_id, building_id)
	if bool(res.get("ok", false)):
		var bld: Dictionary = GameData.get_building(building_id)
		_emit_toast.call("Начато строительство: %s (ур. %d)" % [str(bld.get("name", building_id)), int(res.get("target_level", 1))], false)
		refresh_city_dropdown_labels()
		refresh_selected_city_ui()
	else:
		_emit_toast.call(str(res.get("reason", "Нельзя построить")), true)


func refresh_side_army_box() -> void:
	if side_army_box == null:
		return
	for ch in side_army_box.get_children():
		ch.queue_free()

	var target_sub_id: String = selected_subprovince_id
	if target_sub_id.is_empty() and not selected_province_id.is_empty():
		var subs: Array = GameData.get_province_subprovinces(selected_province_id)
		if not subs.is_empty():
			target_sub_id = str((subs[0] as Dictionary).get("id", ""))
	if target_sub_id.is_empty():
		return

	var sub_owner: String = GameState.get_subprovince_owner(target_sub_id)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	side_army_box.add_child(hb)

	var local_armies: Array[Dictionary] = GameState.get_armies_in_subprovince(target_sub_id)
	for a in local_armies:
		if str(a.get("country_id", "")) == GameState.player_country_id:
			var aid: String = str(a["id"])
			var btn := Button.new()
			btn.text = "Отряд %d" % int(a.get("strength", 0))
			btn.tooltip_text = "%s (нажмите, затем ПКМ по цели марша)" % str(a.get("name", ""))
			btn.pressed.connect(func() -> void:
				_on_army_pick.call(aid)
			)
			hb.add_child(btn)

	if sub_owner == GameState.player_country_id:
		var cost_mult: float = ModifierEngine.get_recruit_cost_multiplier(GameState.player_country_id, GameState)
		var req_t: int = int(round(120.0 * cost_mult))
		var rec_btn := Button.new()
		rec_btn.text = "+ Нанять (500 | %d Каз., 40 Еды)" % req_t
		rec_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rec_btn.pressed.connect(func() -> void:
			var res: Dictionary = GameState.recruit_army(GameState.player_country_id, target_sub_id)
			if bool(res.get("ok", false)):
				_emit_toast.call("Набран отряд (+500 воинов)", false)
				refresh_side_army_box()
			else:
				_emit_toast.call(str(res.get("reason", "Нельзя нанять")), true)
		)
		hb.add_child(rec_btn)
