class_name CountryModalView
extends RefCounted

## Renders the Country & Control tab inside GameModals.


static func render(body: VBoxContainer) -> void:
	var cid: String = GameState.player_country_id
	var prov: Dictionary = GameData.get_province(cid)
	var country: Dictionary = GameState.countries.get(cid, {})
	var st: Dictionary = GameState.get_country_statistics(cid)
	var inc: Dictionary = GameState.get_turn_income_preview(cid)
	var gov_id: String = str(country.get("government", "monarchy"))
	var gov: Dictionary = GameData.get_government(gov_id)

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
	cname.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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
	body.add_child(h_card)

	var ctrl_card := PanelContainer.new()
	ctrl_card.theme_type_variation = &"CardPanel"
	var ctrl_vb := VBoxContainer.new()
	ctrl_vb.add_theme_constant_override("separation", 6)
	ctrl_card.add_child(ctrl_vb)

	var owned: Array[String] = GameState.get_owned_provinces(cid)
	var owned_subs: int = int(st.get("subprovinces", 0))
	var explored_cnt: int = (GameState.explored_provinces.get(cid, []) as Array).size()
	var total_provs: int = maxi(1, GameData.provinces.size())
	var total_subs: int = maxi(1, GameData.subprovinces.size())
	var slave_pen: float = float(inc.get("slave_penalty", 0.0))
	var slave_warn: String = ""
	if slave_pen > 0.01:
		slave_warn = "\n[color=%s]Внимание: избыток рабов снижает эффективность: -%.0f%%[/color]" % [UiText.COL_DANGER, slave_pen * 100.0]

	var ctrl_lbl := RichTextLabel.new()
	ctrl_lbl.bbcode_enabled = true
	ctrl_lbl.fit_content = true
	ctrl_lbl.scroll_active = false
	ctrl_lbl.text = (
		"[b]Контроль территорий и население[/b]\n"
		+ "Провинции: [color=%s]%d / %d[/color]   •   Области: [color=%s]%d / %d[/color]   •   Разведано: [color=%s]%d / %d[/color]\n" % [
			UiText.COL_GOLD, owned.size(), total_provs, UiText.COL_GOLD, owned_subs, total_subs, UiText.COL_INFO, explored_cnt, total_provs
		]
		+ "Городов: [color=%s]%d[/color] (слотов: %d / %d)   •   Военная мощь: [color=%s]%.1f[/color]\n" % [
			UiText.COL_GOLD, int(st.get("cities", 1)), int(st.get("used_slots", 0)), int(st.get("total_slots", 0)), UiText.COL_GOOD, float(st.get("military", 0.0))
		]
		+ "Граждане: [color=%s]%d[/color] (%+d/х.) | Сенаторы: [color=%s]%d[/color] | Рабы: %d (ассим. %d/х.)%s" % [
			UiText.COL_GOLD, int(st.get("citizens", 0)), int(inc.get("citizen_growth", 0)),
			UiText.COL_INFO, int(st.get("senators", 0)), int(st.get("slaves", 0)), int(inc.get("assimilated", 0)), slave_warn
		]
	)
	ctrl_vb.add_child(ctrl_lbl)

	var pb := ProgressBar.new()
	pb.max_value = float(total_provs)
	pb.value = float(owned.size())
	pb.custom_minimum_size = Vector2(0, 14)
	ctrl_vb.add_child(pb)
	body.add_child(ctrl_card)

	var inc_card := PanelContainer.new()
	inc_card.theme_type_variation = &"CardPanel"
	var inc_vb := VBoxContainer.new()
	inc_vb.add_theme_constant_override("separation", 6)
	inc_card.add_child(inc_vb)
	var inc_hdr := Label.new()
	inc_hdr.theme_type_variation = &"SectionHeader"
	inc_hdr.text = "Экономика за ход (с учётом строя, законов и науки)"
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

	var det := Label.new()
	det.theme_type_variation = &"MutedLabel"
	det.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	det.text = "Торговля: +%d  |  Содержание армии: -%d  |  Постройки: -%d" % [
		int(inc.get("trade_income", 0)), int(inc.get("army_upkeep", 0)), int(inc.get("buildings_upkeep", 0))
	]
	inc_vb.add_child(det)
	body.add_child(inc_card)

	# Senate & Generals quick overview card
	var sen: Dictionary = GameState.ensure_country_senate(cid)
	var facs: Dictionary = sen.get("factions", {})
	var sen_mood: float = float(sen.get("mood", 65.0))
	var mods: Dictionary = ModifierEngine.compute_country_modifiers(cid, GameState)
	var gen_cnt: int = GameState.get_country_generals(cid).size()
	var sg_card := PanelContainer.new()
	sg_card.theme_type_variation = &"CardPanel"
	var sg_rt := RichTextLabel.new()
	sg_rt.bbcode_enabled = true
	sg_rt.fit_content = true
	sg_rt.scroll_active = false
	var mood_col: String = UiText.COL_GOOD if sen_mood >= 60.0 else (UiText.COL_WARN if sen_mood >= 40.0 else UiText.COL_DANGER)
	sg_rt.text = "[b]Буле и командование[/b]\nСогласие совета: [color=%s]%.0f%%[/color] (Эвпатриды: %d | Полемархи: %d | Философы: %d) • Отдача: %+.1f%%\nНа службе полководцев: [color=%s]%d[/color]" % [
		mood_col, sen_mood, int(facs.get("aristocrats", 0)), int(facs.get("polemarchs", 0)), int(facs.get("philosophers", 0)),
		float(mods.get("senator_effective_bonus", 0.0)) * 100.0, UiText.COL_GOLD, gen_cnt
	]
	sg_card.add_child(sg_rt)
	body.add_child(sg_card)

	var allies: Array = country.get("allies", [])
	var vassals: Array = country.get("vassals", [])
	var enemies: Array[String] = []
	for p_var in GameData.provinces:
		var oid: String = str((p_var as Dictionary).get("id", ""))
		if oid != cid and GameState.are_at_war(cid, oid):
			enemies.append(oid)

	_add_flag_list_card(body, "Союзники (%d)" % allies.size(), allies, "Пока нет союзников", Color(0.36, 0.73, 0.53))
	if not vassals.is_empty():
		_add_flag_list_card(body, "Вассалы (%d)" % vassals.size(), vassals, "", Color(0.66, 0.55, 0.96))
	_add_flag_list_card(body, "Враги / Война (%d)" % enemies.size(), enemies, "Войн нет", Color(0.85, 0.42, 0.39))


static func _add_flag_list_card(body: VBoxContainer, title: String, ids: Array, empty_txt: String, accent: Color) -> void:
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
	body.add_child(card)
