class_name GameModals
extends Control

## Manages all in-game modal windows: Government, Laws, Resources & Trade, Techs, Diplomacy, Statistics, and Endgame.

signal modal_closed()
signal toast_requested(message: String, is_error: bool)

var _backdrop: ColorRect
var _modal_panel: PanelContainer
var _title_icon: TextureRect
var _title_label: Label
var _close_btn: Button
var _body_scroll: ScrollContainer
var _body_container: VBoxContainer

var _current_modal_id: String = ""
var _stats_sort_key: String = "provinces"
var _stats_sort_desc: bool = true
var _selected_tech_branch: String = "army"


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_build_shell()
	GameState.country_updated.connect(_on_state_changed)
	GameState.turn_changed.connect(func(_t: int, _y: int) -> void: _refresh_if_open())
	GameState.game_ended.connect(_on_game_ended)


func _build_shell() -> void:
	_backdrop = ColorRect.new()
	_backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	_backdrop.color = Color(0.02, 0.03, 0.04, 0.72)
	_backdrop.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and (ev as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			close_modal()
	)
	add_child(_backdrop)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	_modal_panel = PanelContainer.new()
	_modal_panel.custom_minimum_size = Vector2(1060, 720)
	_modal_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(_modal_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 18)
	_modal_panel.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	vbox.add_child(header)

	_title_icon = TextureRect.new()
	_title_icon.custom_minimum_size = Vector2(36, 36)
	_title_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_title_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	header.add_child(_title_icon)

	_title_label = Label.new()
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_label.theme_type_variation = &"TitleLabel"
	_title_label.text = "Раздел"
	header.add_child(_title_label)

	_close_btn = Button.new()
	_close_btn.text = "✕ Закрыть"
	_close_btn.pressed.connect(close_modal)
	header.add_child(_close_btn)

	var sep := HSeparator.new()
	vbox.add_child(sep)

	_body_scroll = ScrollContainer.new()
	_body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(_body_scroll)

	_body_container = VBoxContainer.new()
	_body_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_container.add_theme_constant_override("separation", 12)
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
	_render_current_modal()
	UIAnimator.animate_panel_in.call_deferred(_modal_panel, Vector2(0.0, 16.0), 0.24)


func close_modal() -> void:
	visible = false
	_current_modal_id = ""
	modal_closed.emit()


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
		"government":
			_title_label.text = "Правительство и строй"
			_render_government()
		"laws":
			_title_label.text = "Законы и внутренняя политика"
			_render_laws()
		"resources":
			_title_label.text = "Ресурсы и торговля Эллады"
			_render_resources()
		"tech":
			_title_label.text = "Дерево исследований"
			_render_techs()
		"diplomacy":
			_title_label.text = "Дипломатия и внешняя политика"
			_render_diplomacy()
		"statistics":
			_title_label.text = "Статистика держав и прогресс победы"
			_render_statistics()


func _render_government() -> void:
	var cid: String = GameState.player_country_id
	var country: Dictionary = GameState.countries.get(cid, {})
	var cur_gov: String = str(country.get("government", "monarchy"))
	var pop: Dictionary = country.get("population", {})

	var sen_card := PanelContainer.new()
	sen_card.theme_type_variation = &"CardPanel"
	var sen_lbl := RichTextLabel.new()
	sen_lbl.bbcode_enabled = true
	sen_lbl.fit_content = true
	sen_lbl.text = (
		"[b]Население державы:[/b] Граждане: [color=#e8c97e]%d[/color]  •  "
		+ "Сенаторы (Парламент): [color=#759bd6]%d[/color]  •  "
		+ "Рабы и иноземцы: [color=#d98a64]%d[/color]\n"
		+ "[color=#9aa3ad]Смена формы правления требует затрат Влияния и выполнения политических условий.[/color]"
	) % [int(pop.get("citizens", 0)), int(pop.get("senators", 0)), int(pop.get("slaves_foreigners", 0))]
	sen_card.add_child(sen_lbl)
	_body_container.add_child(sen_card)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_container.add_child(grid)

	for g_var in GameData.governments:
		var g: Dictionary = g_var
		var gid: String = str(g.get("id", ""))
		var is_active: bool = (gid == cur_gov)
		var check: Dictionary = GameState.can_change_government(cid, gid)

		var card := PanelContainer.new()
		card.theme_type_variation = &"CardPanel"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 12)
		card.add_child(hbox)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(72, 72)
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
		btn.custom_minimum_size = Vector2(140, 34)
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
				if bool(res.get("ok", false)):
					toast_requested.emit("Форма правления изменена: %s" % str(g.get("name", gid)), false)
				else:
					toast_requested.emit(str(res.get("reason", "Ошибка")), true)
			)
		info_v.add_child(btn)
		grid.add_child(card)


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
		var main_h := HBoxContainer.new()
		main_h.add_theme_constant_override("separation", 14)
		card.add_child(main_h)

		var cat_v := VBoxContainer.new()
		cat_v.custom_minimum_size = Vector2(210, 0)
		cat_v.alignment = BoxContainer.ALIGNMENT_CENTER
		main_h.add_child(cat_v)

		var cat_icon := TextureRect.new()
		cat_icon.custom_minimum_size = Vector2(64, 52)
		cat_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		cat_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		cat_icon.texture = GameAssets.get_law_category_icon(lid)
		cat_v.add_child(cat_icon)

		var cat_lbl := Label.new()
		cat_lbl.theme_type_variation = &"SectionHeader"
		cat_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cat_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cat_lbl.text = str(law.get("name", lid))
		cat_v.add_child(cat_lbl)

		var opts_h := HBoxContainer.new()
		opts_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		opts_h.add_theme_constant_override("separation", 10)
		main_h.add_child(opts_h)

		for opt_var in law.get("options", []):
			var opt: Dictionary = opt_var
			var oid: String = str(opt.get("id", ""))
			var is_cur: bool = (oid == cur_opt)
			var cost: int = int(opt.get("influence_cost", 15))

			var opt_card := PanelContainer.new()
			opt_card.theme_type_variation = &"SubtlePanel" if is_cur else &"CardPanel"
			opt_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var ov := VBoxContainer.new()
			ov.add_theme_constant_override("separation", 6)
			opt_card.add_child(ov)

			var top_h := HBoxContainer.new()
			top_h.add_theme_constant_override("separation", 8)
			ov.add_child(top_h)

			var oicon := TextureRect.new()
			oicon.custom_minimum_size = Vector2(36, 36)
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
				var has_inf: bool = float(country.get("resources", {}).get("influence", 0)) >= float(cost)
				btn.disabled = not has_inf
				btn.pressed.connect(func() -> void:
					var res: Dictionary = GameState.change_law(cid, lid, oid)
					if bool(res.get("ok", false)):
						toast_requested.emit("Закон принят: %s" % str(opt.get("name", oid)), false)
					else:
						toast_requested.emit(str(res.get("reason", "Ошибка")), true)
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
	p_hdr.text = "Основные ресурсы государства (5)"
	_body_container.add_child(p_hdr)

	var p_grid := GridContainer.new()
	p_grid.columns = 5
	p_grid.add_theme_constant_override("h_separation", 10)
	p_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_container.add_child(p_grid)

	for r_var in GameData.primary_resources:
		var r: Dictionary = r_var
		var rid: String = str(r.get("id", ""))
		var card := PanelContainer.new()
		card.theme_type_variation = &"CardPanel"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var vb := VBoxContainer.new()
		vb.alignment = BoxContainer.ALIGNMENT_CENTER
		vb.add_theme_constant_override("separation", 4)
		card.add_child(vb)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(44, 44)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = GameAssets.get_resource_icon(rid)
		vb.add_child(icon)

		var lbl := Label.new()
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.text = "%s\n%d (%+d/ход)" % [str(r.get("name", rid)), int(res_map.get(rid, 0)), int(inc_map.get(rid, 0))]
		vb.add_child(lbl)
		card.tooltip_text = str(r.get("description", ""))
		p_grid.add_child(card)

	var t_hdr := Label.new()
	t_hdr.theme_type_variation = &"SectionHeader"
	t_hdr.text = "Торговые ресурсы Эллады (12) — Монополия ≥ 90% приносит экономическую победу"
	_body_container.add_child(t_hdr)

	var t_grid := GridContainer.new()
	t_grid.columns = 3
	t_grid.add_theme_constant_override("h_separation", 10)
	t_grid.add_theme_constant_override("v_separation", 10)
	t_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_container.add_child(t_grid)

	var owned_provs: Array[String] = GameState.get_owned_provinces(cid)
	for tr_var in GameData.trade_resources:
		var tr: Dictionary = tr_var
		var tid: String = str(tr.get("id", ""))
		var dep_total: int = 0
		for pid in owned_provs:
			var prov: Dictionary = GameData.get_province(pid)
			dep_total += int(prov.get("trade_resource_deposits", {}).get(tid, 0))

		var card := PanelContainer.new()
		card.theme_type_variation = &"CardPanel"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		card.add_child(hb)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(46, 46)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = GameAssets.get_resource_icon(tid)
		hb.add_child(icon)

		var rt := RichTextLabel.new()
		rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rt.bbcode_enabled = true
		rt.fit_content = true
		var cat_ru: String = "Добыча" if str(tr.get("category", "")) == "extracted" else "Ремесло"
		rt.text = "[b]%s[/b] [color=#9aa3ad](%s)[/color]\nЗапас: [color=#e8c97e]%d[/color] | Цена: %d | Залежи: %d" % [
			str(tr.get("name", tid)), cat_ru, int(stock.get(tid, 0)), int(tr.get("base_price", 10)), dep_total
		]
		hb.add_child(rt)
		card.tooltip_text = str(tr.get("description", ""))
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
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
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
		hb.add_theme_constant_override("separation", 10)
		card.add_child(hb)

		var vb := VBoxContainer.new()
		vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		vb.add_theme_constant_override("separation", 3)
		hb.add_child(vb)

		var status_tag: String = " [color=#5cba86]✓ Изучено[/color]" if is_done else (" [color=#e8c97e]⏳ %d/%d[/color]" % [cur_prog, cost] if is_cur else " [color=#9aa3ad](%d Зн.)[/color]" % cost)
		var tl := RichTextLabel.new()
		tl.bbcode_enabled = true
		tl.fit_content = true
		tl.text = "[b]%d. %s[/b]%s\n[color=#9aa3ad]%s[/color]" % [
			int(t.get("tier", 1)), str(t.get("name", tid)), status_tag, str(t.get("description", ""))
		]
		vb.add_child(tl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(115, 32)
		if is_done:
			btn.text = "Изучено"
			btn.disabled = true
		elif is_cur:
			btn.text = "В процессе"
			btn.disabled = true
		else:
			btn.text = "Изучать"
			btn.disabled = not bool(check.get("ok", false))
			btn.tooltip_text = str(check.get("reason", "")) if btn.disabled else "Начать исследование"
			btn.pressed.connect(func() -> void:
				var res: Dictionary = GameState.set_research_tech(cid, tid)
				if bool(res.get("ok", false)):
					toast_requested.emit("Выбрано исследование: %s" % str(t.get("name", tid)), false)
				else:
					toast_requested.emit(str(res.get("reason", "Ошибка")), true)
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
		hb.add_theme_constant_override("separation", 12)
		card.add_child(hb)

		var flag := TextureRect.new()
		flag.custom_minimum_size = Vector2(44, 44)
		flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		flag.texture = GameAssets.get_country_flag(other_id)
		hb.add_child(flag)

		var gov_ico := TextureRect.new()
		gov_ico.custom_minimum_size = Vector2(30, 30)
		gov_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		gov_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		gov_ico.texture = GameAssets.get_government_icon(str(oc.get("government", "monarchy")))
		hb.add_child(gov_ico)

		var info := RichTextLabel.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.bbcode_enabled = true
		info.fit_content = true
		var status_str: String = "[color=#d96b64]⚔ Война[/color]" if at_war else ("[color=#5cba86]★ Союзник[/color]" if allied else "Нейтралитет")
		var rel_col: String = "#5cba86" if rel >= 20 else ("#d96b64" if rel <= -20 else "#e8c97e")
		info.text = "[b]%s[/b] (%s) — %s\nОтношения: [color=%s]%+d[/color]" % [
			str(p.get("country_name", other_id)), str(gov.get("name", "")), status_str, rel_col, rel
		]
		hb.add_child(info)

		var imp_btn := Button.new()
		imp_btn.text = "Посольство (10 Вл.)"
		imp_btn.pressed.connect(func() -> void:
			var res: Dictionary = GameState.improve_relations(pid, other_id)
			toast_requested.emit("Отношения улучшены" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
		)
		hb.add_child(imp_btn)

		var ally_btn := Button.new()
		ally_btn.text = "Разорвать союз" if allied else "Союз (20 Вл.)"
		ally_btn.disabled = at_war
		ally_btn.pressed.connect(func() -> void:
			var res: Dictionary = GameState.toggle_alliance(pid, other_id)
			toast_requested.emit(("Союз обновлён" if bool(res.get("ok", false)) else str(res.get("reason", ""))), not bool(res.get("ok", false)))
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
	var vp: Dictionary = GameState.get_victory_progress(pid)

	var v_card := PanelContainer.new()
	v_card.theme_type_variation = &"CardPanel"
	var v_box := VBoxContainer.new()
	v_box.add_theme_constant_override("separation", 8)
	v_card.add_child(v_box)

	var v_hdr := Label.new()
	v_hdr.theme_type_variation = &"SectionHeader"
	v_hdr.text = "Прогресс к условиям победы"
	v_box.add_child(v_hdr)

	var v_grid := GridContainer.new()
	v_grid.columns = 2
	v_grid.add_theme_constant_override("h_separation", 16)
	v_grid.add_theme_constant_override("v_separation", 8)
	v_box.add_child(v_grid)

	_add_victory_bar(v_grid, "Военная победа (провинции)", int(vp["military_current"]), int(vp["military_target"]))
	_add_victory_bar(v_grid, "Контроль (провинции + вассалы)", int(vp["control_current"]), int(vp["control_target"]))
	_add_victory_bar(v_grid, "Дипломатическая победа (союзы)", int(vp["diplomatic_current"]), int(vp["diplomatic_target"]))
	_add_victory_bar(v_grid, "Экономическая монополия (%)", int(round(float(vp["economic_pct"]))), 90)
	_body_container.add_child(v_card)

	var t_hdr := Label.new()
	t_hdr.theme_type_variation = &"SectionHeader"
	t_hdr.text = "Сравнение всех 15 государств Эллады"
	_body_container.add_child(t_hdr)

	var rows: Array[Dictionary] = []
	for p_var in GameData.provinces:
		var p: Dictionary = p_var
		var st: Dictionary = GameState.get_country_statistics(str(p.get("id", "")))
		if not st.is_empty():
			rows.append(st)

	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var va: float = float(a.get(_stats_sort_key, 0))
		var vb: float = float(b.get(_stats_sort_key, 0))
		return va > vb if _stats_sort_desc else va < vb
	)

	var sort_bar := HBoxContainer.new()
	sort_bar.add_theme_constant_override("separation", 6)
	_body_container.add_child(sort_bar)
	var cols := [
		{"key": "provinces", "label": "Провинции"},
		{"key": "cities", "label": "Города"},
		{"key": "citizens", "label": "Граждане"},
		{"key": "treasury", "label": "Казна"},
		{"key": "military", "label": "Армия"},
		{"key": "techs", "label": "Наука"},
	]
	var sort_lbl := Label.new()
	sort_lbl.theme_type_variation = &"MutedLabel"
	sort_lbl.text = "Сортировка:"
	sort_bar.add_child(sort_lbl)
	for c_def in cols:
		var sb := Button.new()
		var k: String = str(c_def["key"])
		var arrow: String = (" ▼" if _stats_sort_desc else " ▲") if _stats_sort_key == k else ""
		sb.text = str(c_def["label"]) + arrow
		sb.pressed.connect(func() -> void:
			if _stats_sort_key == k:
				_stats_sort_desc = not _stats_sort_desc
			else:
				_stats_sort_key = k
				_stats_sort_desc = true
			_render_current_modal()
		)
		sort_bar.add_child(sb)

	for r in rows:
		var cid: String = str(r["id"])
		var is_player: bool = (cid == pid)
		var card := PanelContainer.new()
		card.theme_type_variation = &"SubtlePanel" if is_player else &"CardPanel"
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 10)
		card.add_child(hb)

		var fl := TextureRect.new()
		fl.custom_minimum_size = Vector2(30, 30)
		fl.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		fl.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		fl.texture = GameAssets.get_country_flag(cid)
		hb.add_child(fl)

		var gi := TextureRect.new()
		gi.custom_minimum_size = Vector2(24, 24)
		gi.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		gi.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		gi.texture = GameAssets.get_government_icon(str(r["government"]))
		hb.add_child(gi)

		var nm := Label.new()
		nm.custom_minimum_size = Vector2(180, 0)
		nm.text = str(r["name"]) + (" ★" if is_player else "")
		hb.add_child(nm)

		var metrics := Label.new()
		metrics.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		metrics.text = "Пров.: %d  |  Города: %d (%d/%d сл.)  |  Граждане: %d  |  Казна: %d  |  Мощь: %.1f  |  Наука: %d" % [
			int(r["provinces"]), int(r["cities"]), int(r["used_slots"]), int(r["total_slots"]),
			int(r["citizens"]), int(r["treasury"]), float(r["military"]), int(r["techs"])
		]
		hb.add_child(metrics)
		_body_container.add_child(card)


func _add_victory_bar(parent: GridContainer, title: String, cur: int, target: int) -> void:
	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 3)
	var lbl := Label.new()
	lbl.text = "%s: %d / %d" % [title, cur, target]
	vb.add_child(lbl)
	var pb := ProgressBar.new()
	pb.max_value = maxf(1.0, float(target))
	pb.value = float(cur)
	pb.custom_minimum_size = Vector2(0, 16)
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
