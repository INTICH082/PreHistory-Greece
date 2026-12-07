class_name StatisticsModalView
extends RefCounted

## Renders Rankings, Victory Progress, and Sortable Leaderboard tab inside GameModals.


static func render(
	body: VBoxContainer,
	stats_tab: String,
	sort_key: String,
	sort_desc: bool,
	on_tab_selected: Callable
) -> void:
	var pid: String = GameState.player_country_id
	var ranks: Dictionary = GameState.get_country_ranks(pid)
	var vp: Dictionary = GameState.get_victory_progress(pid)

	var r_hdr := Label.new()
	r_hdr.theme_type_variation = &"SectionHeader"
	r_hdr.text = "Ваши позиции в рейтинге Эллады (из 15)"
	body.add_child(r_hdr)

	var r_grid := GridContainer.new()
	r_grid.columns = 3
	r_grid.add_theme_constant_override("h_separation", 8)
	r_grid.add_theme_constant_override("v_separation", 8)
	body.add_child(r_grid)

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
		rlbl.scroll_active = false
		var rk: int = int(ranks.get(str(ri["key"]), 1))
		var rcol: String = "#e8c97e" if rk <= 3 else ("#5cba86" if rk <= 7 else "#9aa3ad")
		rlbl.text = "[color=#9aa3ad]%s[/color]\n[b][color=%s]#%d место[/color][/b]" % [str(ri["label"]), rcol, rk]
		rc.add_child(rlbl)
		r_grid.add_child(rc)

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
	body.add_child(v_card)

	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 6)
	body.add_child(tab_bar)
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
		tb.theme_type_variation = &"PrimaryButton" if stats_tab == tid else &"Button"
		tb.pressed.connect(func() -> void:
			on_tab_selected.call(tid, str(tdef["sort"]))
		)
		tab_bar.add_child(tb)

	var rows: Array[Dictionary] = []
	for p_var in GameData.provinces:
		var st: Dictionary = GameState.get_country_statistics(str((p_var as Dictionary).get("id", "")))
		if not st.is_empty():
			rows.append(st)

	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var va: float = float(a.get(sort_key, 0))
		var vb: float = float(b.get(sort_key, 0))
		return va > vb if sort_desc else va < vb
	)

	var max_val: float = 1.0
	for r in rows:
		max_val = maxf(max_val, float(r.get(sort_key, 1)))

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
		nm.text = str(r["name"]) + (" (Вы)" if is_player else "")
		if is_player:
			nm.modulate = Color(0.95, 0.85, 0.55)
		hb.add_child(nm)

		var bar := ProgressBar.new()
		bar.custom_minimum_size = Vector2(90, 12)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.max_value = max_val
		bar.value = float(r.get(sort_key, 0))
		bar.show_percentage = false
		hb.add_child(bar)

		var metrics := Label.new()
		metrics.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		metrics.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		metrics.text = "Пров: %d | Города: %d | Мощь: %.1f | Казна: %d | Гражд: %d | Наука: %d" % [
			int(r["provinces"]), int(r["cities"]), float(r["military"]),
			int(r["treasury"]), int(r["citizens"]), int(r["techs"])
		]
		hb.add_child(metrics)
		body.add_child(card)


static func _add_victory_bar(parent: GridContainer, title: String, cur: int, target: int) -> void:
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
