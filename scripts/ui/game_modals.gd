class_name GameModals
extends Control

## Left slide-out drawer system for Country, Government, Laws, Resources & Trade, Techs, Diplomacy, and Statistics.

signal modal_closed()
signal toast_requested(message: String, is_error: bool)

var _drawer_panel: PanelContainer
var _title_icon: TextureRect
var _title_label: Label
var _close_btn: Button
var _body_scroll: ScrollContainer
var _body_container: VBoxContainer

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


func _unhandled_key_input(event: InputEvent) -> void:
	if visible and event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo and ke.keycode == KEY_ESCAPE:
			close_modal()
			get_viewport().set_input_as_handled()


func open_modal(modal_id: String) -> void:
	if visible and _current_modal_id == modal_id:
		close_modal()
		return
	_current_modal_id = modal_id
	visible = true

	var width: float = 740.0 if modal_id in ["statistics", "tech", "laws"] else 560.0
	_drawer_panel.offset_right = 196.0 + width
	_render_current_modal()

	# Smooth slide-in from left without breaking anchors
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


func _render_current_modal() -> void:
	_clear_body()
	var player_id: String = GameState.player_country_id
	_title_icon.texture = GameAssets.get_country_flag(player_id)

	match _current_modal_id:
		"country":
			_title_label.text = "Держава и контроль"
			_render_country()
		"government":
			_title_label.text = "Правительство и строй"
			_render_government()
		"laws":
			_title_label.text = "Законы и политика"
			_render_laws()
		"resources":
			_title_label.text = "Ресурсы и торговля"
			_render_resources()
		"tech":
			_title_label.text = "Дерево исследований"
			_render_techs()
		"diplomacy":
			_title_label.text = "Дипломатия"
			_render_diplomacy()
		"statistics":
			_title_label.text = "Статистика и рейтинги"
			_render_statistics()


func _render_country() -> void:
	var cid: String = GameState.player_country_id
	var prov: Dictionary = GameData.get_province(cid)
	var country: Dictionary = GameState.countries.get(cid, {})
	var st: Dictionary = GameState.get_country_statistics(cid)
	var inc: Dictionary = GameState.get_turn_income_preview(cid)
	var gov_id: String = str(country.get("government", "monarchy"))
	var gov: Dictionary = GameData.get_government(gov_id)

	# Header card
	var h_card := PanelContainer.new()
	h_card.theme_type_variation = &"CardPanel"
	var h_hb := HBoxContainer.new()
	h_hb.add_theme_constant_override("separation", 12)
	h_card.add_child(h_hb)

	var fl := TextureRect.new()
	fl.custom_minimum_size = Vector2(64, 64)
	fl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	fl.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	fl.texture = GameAssets.get_country_flag(cid)
	h_hb.add_child(fl)

	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.alignment = BoxContainer.ALIGNMENT_CENTER
	h_hb.add_child(hv)

	var cname := Label.new()
	cname.theme_type_variation = &"SectionHeader"
	cname.text = "%s  (Столица: %s)" % [str(prov.get("country_name", cid)), str(prov.get("capital", ""))]
	hv.add_child(cname)

	var g_hb := HBoxContainer.new()
	g_hb.add_theme_constant_override("separation", 6)
	hv.add_child(g_hb)
	var gi := TextureRect.new()
	gi.custom_minimum_size = Vector2(22, 22)
	gi.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	gi.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	gi.texture = GameAssets.get_government_icon(gov_id)
	g_hb.add_child(gi)
	var gl := Label.new()
	gl.theme_type_variation = &"MutedLabel"
	gl.text = str(gov.get("name", gov_id))
	g_hb.add_child(gl)
	_body_container.add_child(h_card)

	# Territory control & population
	var ctrl_card := PanelContainer.new()
	ctrl_card.theme_type_variation = &"CardPanel"
	var ctrl_vb := VBoxContainer.new()
	ctrl_vb.add_theme_constant_override("separation", 6)
	ctrl_card.add_child(ctrl_vb)

	var owned: Array[String] = GameState.get_owned_provinces(cid)
	var explored_cnt: int = (GameState.explored_provinces.get(cid, []) as Array).size()
	var total_provs: int = maxi(1, GameData.provinces.size())

	var ctrl_lbl := RichTextLabel.new()
	ctrl_lbl.bbcode_enabled = true
	ctrl_lbl.fit_content = true
	ctrl_lbl.text = (
		"[b]Контроль территорий[/b]\n"
		+ "Провинций под контролем: [color=#e8c97e]%d / %d[/color]   •   Разведано: [color=#759bd6]%d / %d[/color]\n" % [
			owned.size(), total_provs, explored_cnt, total_provs
		]
		+ "Городов: [color=#e8c97e]%d[/color]  (слотов застройки: %d / %d)   •   Военная мощь: [color=#5cba86]%.1f[/color]\n" % [
			int(st.get("cities", 1)), int(st.get("used_slots", 0)), int(st.get("total_slots", 0)), float(st.get("military", 0.0))
		]
		+ "Население: Граждане [color=#e8c97e]%d[/color] | Сенаторы [color=#759bd6]%d[/color] | Рабы %d" % [
			int(st.get("citizens", 0)), int(st.get("senators", 0)), int(st.get("slaves", 0))
		]
	)
	ctrl_vb.add_child(ctrl_lbl)

	var pb := ProgressBar.new()
	pb.max_value = float(total_provs)
	pb.value = float(owned.size())
	pb.custom_minimum_size = Vector2(0, 14)
	ctrl_vb.add_child(pb)
	_body_container.add_child(ctrl_card)

	# Income preview
	var inc_card := PanelContainer.new()
	inc_card.theme_type_variation = &"CardPanel"
	var inc_vb := VBoxContainer.new()
	inc_vb.add_theme_constant_override("separation", 6)
	inc_card.add_child(inc_vb)
	var inc_hdr := Label.new()
	inc_hdr.theme_type_variation = &"SectionHeader"
	inc_hdr.text = "Доход за ход"
	inc_vb.add_child(inc_hdr)
	var inc_hb := HBoxContainer.new()
	inc_hb.add_theme_constant_override("separation", 14)
	inc_vb.add_child(inc_hb)
	for r_var in GameData.primary_resources:
		var r: Dictionary = r_var
		var rid: String = str(r.get("id", ""))
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 4)
		var ri := TextureRect.new()
		ri.custom_minimum_size = Vector2(22, 22)
		ri.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ri.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ri.texture = GameAssets.get_resource_icon(rid)
		item.add_child(ri)
		var rl := Label.new()
		rl.text = "%+d" % int(inc.get(rid, 0))
		item.add_child(rl)
		inc_hb.add_child(item)
	_body_container.add_child(inc_card)

	# Allies & Enemies with flags
	var allies: Array = country.get("allies", [])
	var enemies: Array[String] = []
	for p_var in GameData.provinces:
		var oid: String = str((p_var as Dictionary).get("id", ""))
		if oid != cid and GameState.are_at_war(cid, oid):
			enemies.append(oid)

	_add_flag_list_card("Союзники (%d)" % allies.size(), allies, "Пока нет союзников", Color(0.36, 0.73, 0.53))
	_add_flag_list_card("Враги / Война (%d)" % enemies.size(), enemies, "Войн нет", Color(0.85, 0.42, 0.39))


func _add_flag_list_card(title: String, ids: Array, empty_txt: String, accent: Color) -> void:
	var card := PanelContainer.new()
	card.theme_type_variation = &"CardPanel"
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	card.add_child(vb)

	var hdr := Label.new()
	hdr.theme_type_variation = &"SectionHeader"
	hdr.modulate = accent
	hdr.text = title
	vb.add_child(hdr)

	if ids.is_empty():
		var el := Label.new()
		el.theme_type_variation = &"MutedLabel"
		el.text = empty_txt
		vb.add_child(el)
	else:
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 6)
		vb.add_child(grid)
		for id_var in ids:
			var oid: String = str(id_var)
			var op: Dictionary = GameData.get_province(oid)
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 6)
			var fl := TextureRect.new()
			fl.custom_minimum_size = Vector2(28, 28)
			fl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			fl.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			fl.texture = GameAssets.get_country_flag(oid)
			hb.add_child(fl)
			var nl := Label.new()
			nl.text = str(op.get("country_name", oid))
			hb.add_child(nl)
			grid.add_child(hb)
	_body_container.add_child(card)


func _render_government() -> void:
	var cid: String = GameState.player_country_id
	var country: Dictionary = GameState.countries.get(cid, {})
	var cur_gov: String = str(country.get("government", "monarchy"))

	for g_var in GameData.governments:
		var g: Dictionary = g_var
		var gid: String = str(g.get("id", ""))
		var is_active: bool = (gid == cur_gov)
		var check: Dictionary = GameState.can_change_government(cid, gid)

		var card := PanelContainer.new()
		card.theme_type_variation = &"SubtlePanel" if is_active else &"CardPanel"
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 12)
		card.add_child(hbox)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(60, 60)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = GameAssets.get_government_icon(gid)
		hbox.add_child(icon)

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 4)
		hbox.add_child(info_v)

		var hdr := Label.new()
		hdr.theme_type_variation = &"SectionHeader"
		hdr.text = str(g.get("name", gid)) + ("  [Действует]" if is_active else "")
		info_v.add_child(hdr)

		var fx_lbl := RichTextLabel.new()
		fx_lbl.bbcode_enabled = true
		fx_lbl.fit_content = true
		fx_lbl.text = _format_modifiers_bbcode(g.get("buffs", {}), g.get("debuffs", {}))
		info_v.add_child(fx_lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(130, 32)
		if is_active:
			btn.text = "Действует"
			btn.disabled = true
		else:
			var cost: int = int(g.get("influence_cost", 0))
			btn.text = "Принять (%d Вл.)" % cost
			btn.disabled = not bool(check.get("ok", false))
			btn.tooltip_text = str(check.get("reason", "")) if btn.disabled else "Утвердить форму правления"
			btn.pressed.connect(func() -> void:
				var res: Dictionary = GameState.change_government(cid, gid)
				toast_requested.emit("Форма правления изменена" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
			)
		hbox.add_child(btn)
		_body_container.add_child(card)


func _render_laws() -> void:
	var cid: String = GameState.player_country_id
	var country: Dictionary = GameState.countries.get(cid, {})
	var active_laws: Dictionary = country.get("laws", {})

	for law_var in GameData.laws:
		var law: Dictionary = law_var
		var lid: String = str(law.get("id", ""))
		var cur_opt: String = str(active_laws.get(lid, ""))

		var card := PanelContainer.new()
		card.theme_type_variation = &"CardPanel"
		var main_v := VBoxContainer.new()
		main_v.add_theme_constant_override("separation", 8)
		card.add_child(main_v)

		var cat_h := HBoxContainer.new()
		cat_h.add_theme_constant_override("separation", 10)
		main_v.add_child(cat_h)

		var cat_icon := TextureRect.new()
		cat_icon.custom_minimum_size = Vector2(36, 30)
		cat_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cat_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cat_icon.texture = GameAssets.get_law_category_icon(lid)
		cat_h.add_child(cat_icon)

		var cat_lbl := Label.new()
		cat_lbl.theme_type_variation = &"SectionHeader"
		cat_lbl.text = str(law.get("name", lid))
		cat_h.add_child(cat_lbl)

		var opts_h := HBoxContainer.new()
		opts_h.add_theme_constant_override("separation", 8)
		main_v.add_child(opts_h)

		for opt_var in law.get("options", []):
			var opt: Dictionary = opt_var
			var oid: String = str(opt.get("id", ""))
			var is_cur: bool = (oid == cur_opt)
			var cost: int = int(opt.get("influence_cost", 15))

			var opt_card := PanelContainer.new()
			opt_card.theme_type_variation = &"SubtlePanel" if is_cur else &"CardPanel"
			opt_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var ov := VBoxContainer.new()
			ov.add_theme_constant_override("separation", 4)
			opt_card.add_child(ov)

			var top_h := HBoxContainer.new()
			top_h.add_theme_constant_override("separation", 6)
			ov.add_child(top_h)

			var oicon := TextureRect.new()
			oicon.custom_minimum_size = Vector2(28, 28)
			oicon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			oicon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			oicon.texture = GameAssets.get_law_option_icon(oid)
			top_h.add_child(oicon)

			var olbl := Label.new()
			olbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			olbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			olbl.text = str(opt.get("name", oid))
			top_h.add_child(olbl)

			var fx := RichTextLabel.new()
			fx.bbcode_enabled = true
			fx.fit_content = true
			fx.text = _format_modifiers_bbcode(opt.get("buffs", {}), opt.get("debuffs", {}))
			ov.add_child(fx)

			var btn := Button.new()
			if is_cur:
				btn.text = "✓ Принято"
				btn.disabled = true
			else:
				btn.text = "Принять (%d Вл.)" % cost
				btn.disabled = float(country.get("resources", {}).get("influence", 0)) < float(cost)
				btn.pressed.connect(func() -> void:
					var res: Dictionary = GameState.change_law(cid, lid, oid)
					toast_requested.emit("Закон принят" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
				)
			ov.add_child(btn)
			opts_h.add_child(opt_card)

		_body_container.add_child(card)


func _render_resources() -> void:
	var cid: String = GameState.player_country_id
	var country: Dictionary = GameState.countries.get(cid, {})
	var res_map: Dictionary = country.get("resources", {})
	var inc_map: Dictionary = GameState.get_turn_income_preview(cid)
	var stock: Dictionary = country.get("trade_stock", {})

	var p_hdr := Label.new()
	p_hdr.theme_type_variation = &"SectionHeader"
	p_hdr.text = "Основные ресурсы (5)"
	_body_container.add_child(p_hdr)

	var p_grid := GridContainer.new()
	p_grid.columns = 3
	p_grid.add_theme_constant_override("h_separation", 8)
	p_grid.add_theme_constant_override("v_separation", 8)
	_body_container.add_child(p_grid)

	for r_var in GameData.primary_resources:
		var r: Dictionary = r_var
		var rid: String = str(r.get("id", ""))
		var card := PanelContainer.new()
		card.theme_type_variation = &"CardPanel"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		card.add_child(hb)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(34, 34)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = GameAssets.get_resource_icon(rid)
		hb.add_child(icon)

		var lbl := Label.new()
		lbl.text = "%s\n%d (%+d/ход)" % [str(r.get("name", rid)), int(res_map.get(rid, 0)), int(inc_map.get(rid, 0))]
		hb.add_child(lbl)
		p_grid.add_child(card)

	var t_hdr := Label.new()
	t_hdr.theme_type_variation = &"SectionHeader"
	t_hdr.text = "Торговые ресурсы Эллады (12)"
	_body_container.add_child(t_hdr)

	var t_grid := GridContainer.new()
	t_grid.columns = 2
	t_grid.add_theme_constant_override("h_separation", 8)
	t_grid.add_theme_constant_override("v_separation", 8)
	_body_container.add_child(t_grid)

	var owned_provs: Array[String] = GameState.get_owned_provinces(cid)
	for tr_var in GameData.trade_resources:
		var tr: Dictionary = tr_var
		var tid: String = str(tr.get("id", ""))
		var dep_total: int = 0
		for pid in owned_provs:
			dep_total += int(GameData.get_province(pid).get("trade_resource_deposits", {}).get(tid, 0))

		var card := PanelContainer.new()
		card.theme_type_variation = &"CardPanel"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		card.add_child(hb)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(36, 36)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = GameAssets.get_resource_icon(tid)
		hb.add_child(icon)

		var rt := RichTextLabel.new()
		rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rt.bbcode_enabled = true
		rt.fit_content = true
		rt.text = "[b]%s[/b]\nЗапас: [color=#e8c97e]%d[/color] | Цена: %d | Залежи: %d" % [
			str(tr.get("name", tid)), int(stock.get(tid, 0)), int(tr.get("base_price", 10)), dep_total
		]
		hb.add_child(rt)
		t_grid.add_child(card)


func _render_techs() -> void:
	var cid: String = GameState.player_country_id
	var country: Dictionary = GameState.countries.get(cid, {})
	var researched: Array = country.get("researched_techs", [])
	var cur_tech: String = str(country.get("current_tech_id", ""))
	var cur_prog: int = int(country.get("current_tech_progress", 0))

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	_body_container.add_child(tabs)

	var branch_names := {"army": "Армия", "infrastructure": "Инфраструктура", "culture": "Культура", "politics": "Политика"}
	for b_id in ["army", "infrastructure", "culture", "politics"]:
		var tb := Button.new()
		tb.text = str(branch_names[b_id])
		tb.toggle_mode = true
		tb.button_pressed = (b_id == _selected_tech_branch)
		tb.theme_type_variation = &"PrimaryButton" if b_id == _selected_tech_branch else &"Button"
		tb.pressed.connect(func() -> void:
			_selected_tech_branch = b_id
			_render_current_modal()
		)
		tabs.add_child(tb)

	var branch: Dictionary = GameData.tech_branches.get(_selected_tech_branch, {})
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	_body_container.add_child(grid)

	for t_var in branch.get("technologies", []):
		var t: Dictionary = t_var
		var tid: String = str(t.get("id", ""))
		var is_done: bool = researched.has(tid)
		var is_cur: bool = (tid == cur_tech)
		var cost: int = int(t.get("cost_knowledge", 50))
		var check: Dictionary = GameState.can_research_tech(cid, tid)

		var card := PanelContainer.new()
		card.theme_type_variation = &"SubtlePanel" if (is_done or is_cur) else &"CardPanel"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		card.add_child(hb)

		var status_tag: String = " [color=#5cba86]✓[/color]" if is_done else (" [color=#e8c97e](%d/%d)[/color]" % [cur_prog, cost] if is_cur else " [color=#9aa3ad](%d Зн.)[/color]" % cost)
		var tl := RichTextLabel.new()
		tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tl.bbcode_enabled = true
		tl.fit_content = true
		tl.text = "[b]%d. %s[/b]%s\n[color=#9aa3ad]%s[/color]" % [
			int(t.get("tier", 1)), str(t.get("name", tid)), status_tag, str(t.get("description", ""))
		]
		hb.add_child(tl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(96, 30)
		if is_done:
			btn.text = "Изучено"
			btn.disabled = true
		elif is_cur:
			btn.text = "Изуч..."
			btn.disabled = true
		else:
			btn.text = "Изучать"
			btn.disabled = not bool(check.get("ok", false))
			btn.tooltip_text = str(check.get("reason", "")) if btn.disabled else "Начать исследование"
			btn.pressed.connect(func() -> void:
				var res: Dictionary = GameState.set_research_tech(cid, tid)
				toast_requested.emit("Выбрано исследование" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
			)
		hb.add_child(btn)
		grid.add_child(card)


func _render_diplomacy() -> void:
	var pid: String = GameState.player_country_id
	for p_var in GameData.provinces:
		var p: Dictionary = p_var
		var other_id: String = str(p.get("id", ""))
		if other_id == pid:
			continue
		var oc: Dictionary = GameState.countries.get(other_id, {})
		var rel: int = GameState.get_relation(pid, other_id)
		var allied: bool = GameState.are_allied(pid, other_id)
		var at_war: bool = GameState.are_at_war(pid, other_id)
		var gov: Dictionary = GameData.get_government(str(oc.get("government", "monarchy")))

		var card := PanelContainer.new()
		card.theme_type_variation = &"CardPanel"
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		card.add_child(hb)

		var flag := TextureRect.new()
		flag.custom_minimum_size = Vector2(38, 38)
		flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		flag.texture = GameAssets.get_country_flag(other_id)
		hb.add_child(flag)

		var info := RichTextLabel.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.bbcode_enabled = true
		info.fit_content = true
		var status_str: String = "[color=#d96b64]⚔ Война[/color]" if at_war else ("[color=#5cba86]★ Союз[/color]" if allied else "Мир")
		var rel_col: String = "#5cba86" if rel >= 20 else ("#d96b64" if rel <= -20 else "#e8c97e")
		info.text = "[b]%s[/b] (%s)\n%s • [color=%s]%+d[/color]" % [
			str(p.get("country_name", other_id)), str(gov.get("name", "")), status_str, rel_col, rel
		]
		hb.add_child(info)

		var imp_btn := Button.new()
		imp_btn.text = "+Отнош."
		imp_btn.tooltip_text = "Улучшить отношения (10 Вл.)"
		imp_btn.pressed.connect(func() -> void:
			var res: Dictionary = GameState.improve_relations(pid, other_id)
			toast_requested.emit("Отношения улучшены" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
		)
		hb.add_child(imp_btn)

		var ally_btn := Button.new()
		ally_btn.text = "Разрыв" if allied else "Союз"
		ally_btn.disabled = at_war
		ally_btn.pressed.connect(func() -> void:
			var res: Dictionary = GameState.toggle_alliance(pid, other_id)
			toast_requested.emit("Союз обновлён" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
		)
		hb.add_child(ally_btn)

		var war_btn := Button.new()
		war_btn.text = "Война"
		war_btn.disabled = at_war
		war_btn.pressed.connect(func() -> void:
			var res: Dictionary = GameState.declare_war(pid, other_id)
			toast_requested.emit("Объявлена война!" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
		)
		hb.add_child(war_btn)
		_body_container.add_child(card)


func _render_statistics() -> void:
	var pid: String = GameState.player_country_id
	var ranks: Dictionary = GameState.get_country_ranks(pid)
	var vp: Dictionary = GameState.get_victory_progress(pid)

	# Player Ratings Overview Grid
	var r_hdr := Label.new()
	r_hdr.theme_type_variation = &"SectionHeader"
	r_hdr.text = "Ваши позиции в рейтинге Эллады (из 15)"
	_body_container.add_child(r_hdr)

	var r_grid := GridContainer.new()
	r_grid.columns = 3
	r_grid.add_theme_constant_override("h_separation", 8)
	r_grid.add_theme_constant_override("v_separation", 8)
	_body_container.add_child(r_grid)

	var rank_items := [
		{"key": "provinces", "label": "Территории"},
		{"key": "military", "label": "Армия и мощь"},
		{"key": "treasury", "label": "Казна и ресурсы"},
		{"key": "citizens", "label": "Население"},
		{"key": "techs", "label": "Наука"},
		{"key": "cities", "label": "Города"},
	]
	for ri in rank_items:
		var rc := PanelContainer.new()
		rc.theme_type_variation = &"CardPanel"
		rc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var rlbl := RichTextLabel.new()
		rlbl.bbcode_enabled = true
		rlbl.fit_content = true
		var rk: int = int(ranks.get(str(ri["key"]), 1))
		var rcol: String = "#e8c97e" if rk <= 3 else ("#5cba86" if rk <= 7 else "#9aa3ad")
		rlbl.text = "[color=#9aa3ad]%s[/color]\n[b][color=%s]#%d место[/color][/b]" % [str(ri["label"]), rcol, rk]
		rc.add_child(rlbl)
		r_grid.add_child(rc)

	# Victory progress
	var v_card := PanelContainer.new()
	v_card.theme_type_variation = &"CardPanel"
	var v_box := VBoxContainer.new()
	v_box.add_theme_constant_override("separation", 6)
	v_card.add_child(v_box)
	var v_hdr := Label.new()
	v_hdr.theme_type_variation = &"SectionHeader"
	v_hdr.text = "Прогресс к победе"
	v_box.add_child(v_hdr)
	var v_grid := GridContainer.new()
	v_grid.columns = 2
	v_grid.add_theme_constant_override("h_separation", 12)
	v_grid.add_theme_constant_override("v_separation", 6)
	v_box.add_child(v_grid)
	_add_victory_bar(v_grid, "Военная победа", int(vp["military_current"]), int(vp["military_target"]))
	_add_victory_bar(v_grid, "Контроль Эллады", int(vp["control_current"]), int(vp["control_target"]))
	_add_victory_bar(v_grid, "Дипломатическая (союзы)", int(vp["diplomatic_current"]), int(vp["diplomatic_target"]))
	_add_victory_bar(v_grid, "Монополия (%)", int(round(float(vp["economic_pct"]))), 90)
	_body_container.add_child(v_card)

	# Category tabs + Sortable Leaderboard
	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 6)
	_body_container.add_child(tab_bar)
	var tabs := [
		{"id": "all", "label": "Общий", "sort": "provinces"},
		{"id": "territory", "label": "Территории", "sort": "provinces"},
		{"id": "army", "label": "Армия", "sort": "military"},
		{"id": "economy", "label": "Ресурсы", "sort": "treasury"},
		{"id": "people", "label": "Население и наука", "sort": "citizens"},
	]
	for tdef in tabs:
		var tb := Button.new()
		var tid: String = str(tdef["id"])
		tb.text = str(tdef["label"])
		tb.theme_type_variation = &"PrimaryButton" if _stats_tab == tid else &"Button"
		tb.pressed.connect(func() -> void:
			_stats_tab = tid
			_stats_sort_key = str(tdef["sort"])
			_stats_sort_desc = true
			_render_current_modal()
		)
		tab_bar.add_child(tb)

	var rows: Array[Dictionary] = []
	for p_var in GameData.provinces:
		var st: Dictionary = GameState.get_country_statistics(str((p_var as Dictionary).get("id", "")))
		if not st.is_empty():
			rows.append(st)

	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var va: float = float(a.get(_stats_sort_key, 0))
		var vb: float = float(b.get(_stats_sort_key, 0))
		return va > vb if _stats_sort_desc else va < vb
	)

	var max_val: float = 1.0
	for r in rows:
		max_val = maxf(max_val, float(r.get(_stats_sort_key, 1)))

	for idx in range(rows.size()):
		var r: Dictionary = rows[idx]
		var cid: String = str(r["id"])
		var is_player: bool = (cid == pid)
		var card := PanelContainer.new()
		card.theme_type_variation = &"SubtlePanel" if is_player else &"CardPanel"
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		card.add_child(hb)

		var pos_lbl := Label.new()
		pos_lbl.custom_minimum_size = Vector2(28, 0)
		pos_lbl.text = "#%d" % (idx + 1)
		hb.add_child(pos_lbl)

		var fl := TextureRect.new()
		fl.custom_minimum_size = Vector2(28, 28)
		fl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fl.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		fl.texture = GameAssets.get_country_flag(cid)
		hb.add_child(fl)

		var nm := Label.new()
		nm.custom_minimum_size = Vector2(150, 0)
		nm.text = str(r["name"]) + (" ★" if is_player else "")
		hb.add_child(nm)

		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(90, 12)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.max_value = max_val
		bar.value = float(r.get(_stats_sort_key, 0))
		bar.show_percentage = false
		hb.add_child(bar)

		var metrics := Label.new()
		metrics.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		metrics.text = "Пров: %d | Города: %d | Мощь: %.1f | Казна: %d | Гражд: %d | Наука: %d" % [
			int(r["provinces"]), int(r["cities"]), float(r["military"]),
			int(r["treasury"]), int(r["citizens"]), int(r["techs"])
		]
		hb.add_child(metrics)
		_body_container.add_child(card)


func _add_victory_bar(parent: GridContainer, title: String, cur: int, target: int) -> void:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 2)
	var lbl := Label.new()
	lbl.text = "%s: %d / %d" % [title, cur, target]
	vb.add_child(lbl)
	var pb := ProgressBar.new()
	pb.max_value = maxf(1.0, float(target))
	pb.value = float(cur)
	pb.custom_minimum_size = Vector2(0, 14)
	vb.add_child(pb)
	parent.add_child(vb)


func _format_modifiers_bbcode(buffs: Dictionary, debuffs: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for k in buffs.keys():
		parts.append("[color=#5cba86]+ %s: %s[/color]" % [str(k), str(buffs[k])])
	for k in debuffs.keys():
		parts.append("[color=#d96b64]- %s: %s[/color]" % [str(k), str(debuffs[k])])
	return "\n".join(parts) if not parts.is_empty() else "[color=#9aa3ad]Без модификаторов[/color]"


func _on_game_ended(result_type: String, details: Dictionary) -> void:
	_current_modal_id = "endgame"
	visible = true
	_clear_body()
	_title_icon.texture = GameAssets.get_country_flag(GameState.player_country_id)
	_title_label.text = "Итог кампании" if result_type != "victory" else "Победа!"
	var lbl := RichTextLabel.new()
	lbl.bbcode_enabled = true
	lbl.fit_content = true
	lbl.text = "[b]%s[/b]" % str(details.get("reason", "Кампания завершена."))
	_body_container.add_child(lbl)
