class_name SenateModalView
extends RefCounted

## Renders the Senate (Boule / Gerousia) political chamber, seat hemicycle, mood, and decrees.


class SenateHemicycleCanvas extends Control:
	var counts := {"aristocrats": 60, "polemarchs": 60, "philosophers": 60}
	var total_seats: int = 180

	func _draw() -> void:
		var w: float = size.x
		var h: float = size.y
		if w < 40.0 or h < 40.0:
			return

		var center := Vector2(w * 0.5, h - 18.0)
		var max_r: float = minf(w * 0.44, h - 30.0)
		var min_r: float = max_r * 0.38

		# Concentric marble bench arcs
		for row_i in range(5):
			var r: float = lerpf(min_r, max_r, float(row_i) / 4.0)
			draw_arc(center, r, PI + 0.08, TAU - 0.08, 48, Color(0.75, 0.64, 0.40, 0.22), 1.4, true)

		# Central rostrum podium
		draw_arc(center, min_r * 0.58, PI, TAU, 32, Color(0.88, 0.76, 0.48, 0.42), 2.0, true)

		# Distribute visual seat medallions across 5 concentric semicircular rows (left -> right)
		var visual_total: int = clampi(total_seats, 36, 120)
		var slot_angles: Array[Dictionary] = []
		var row_weights := [0.13, 0.17, 0.21, 0.24, 0.25]
		var assigned_sum: int = 0
		var row_counts: Array[int] = []
		for r_idx in range(5):
			var cnt: int = int(round(float(visual_total) * float(row_weights[r_idx])))
			if r_idx == 4:
				cnt = maxi(1, visual_total - assigned_sum)
			row_counts.append(cnt)
			assigned_sum += cnt

		for r_idx in range(5):
			var r: float = lerpf(min_r, max_r, float(r_idx) / 4.0)
			var cnt: int = int(row_counts[r_idx])
			for k in range(cnt):
				var t: float = 0.5 if cnt <= 1 else float(k) / float(cnt - 1)
				var ang: float = lerpf(PI + 0.09, TAU - 0.09, t)
				slot_angles.append({
					"t": t,
					"pos": center + Vector2(cos(ang), sin(ang)) * r,
				})

		# Sort seats cleanly left-to-right by angle progress t so factions form contiguous wedges
		slot_angles.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a["t"]) < float(b["t"])
		)

		var a_raw: float = float(counts.get("aristocrats", 0))
		var p_raw: float = float(counts.get("polemarchs", 0))
		var ph_raw: float = float(counts.get("philosophers", 0))
		var raw_sum: float = maxf(1.0, a_raw + p_raw + ph_raw)

		var n_slots: int = slot_angles.size()
		var a_cut: int = int(round((a_raw / raw_sum) * float(n_slots)))
		var p_cut: int = a_cut + int(round((p_raw / raw_sum) * float(n_slots)))

		var col_a := Color(0.86, 0.72, 0.36, 0.96)
		var col_p := Color(0.84, 0.35, 0.32, 0.96)
		var col_ph := Color(0.35, 0.66, 0.87, 0.96)

		var dot_r: float = clampf(max_r / 30.0, 3.4, 5.8)
		for idx in range(n_slots):
			var col: Color = col_a if idx < a_cut else (col_p if idx < p_cut else col_ph)
			var pos: Vector2 = slot_angles[idx]["pos"]
			draw_circle(pos, dot_r + 1.0, Color(0.06, 0.07, 0.09, 0.72))
			draw_circle(pos, dot_r, col)


static func render(body: VBoxContainer, emit_toast: Callable, refresh_cb: Callable) -> void:
	var cid: String = GameState.player_country_id
	var country: Dictionary = GameState.countries.get(cid, {})
	var sen: Dictionary = GameState.ensure_country_senate(cid)
	var facs: Dictionary = sen.get("factions", {})
	var mood: float = float(sen.get("mood", 65.0))
	var mods: Dictionary = ModifierEngine.compute_country_modifiers(cid, GameState)

	var a_cnt: int = int(facs.get("aristocrats", 60))
	var p_cnt: int = int(facs.get("polemarchs", 60))
	var ph_cnt: int = int(facs.get("philosophers", 60))
	var tot: int = maxi(1, a_cnt + p_cnt + ph_cnt)

	# 1. Hemicycle chamber card
	var hemi_card := PanelContainer.new()
	hemi_card.theme_type_variation = &"CardPanel"
	var hv := VBoxContainer.new()
	hv.add_theme_constant_override("separation", 6)
	hemi_card.add_child(hv)

	var title_h := HBoxContainer.new()
	title_h.add_theme_constant_override("separation", 8)
	hv.add_child(title_h)

	var hdr := Label.new()
	hdr.theme_type_variation = &"SectionHeader"
	hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.text = "Зал Буле и Герусии — всего сенаторов: %d" % tot
	title_h.add_child(hdr)

	var mood_col: String = UiText.COL_GOOD if mood >= 60.0 else (UiText.COL_WARN if mood >= 40.0 else UiText.COL_DANGER)
	var mood_rt := RichTextLabel.new()
	mood_rt.bbcode_enabled = true
	mood_rt.fit_content = true
	mood_rt.scroll_active = false
	mood_rt.custom_minimum_size = Vector2(210, 0)
	mood_rt.text = "[right]Согласие: [color=%s][b]%.0f%%[/b][/color][/right]" % [mood_col, mood]
	title_h.add_child(mood_rt)

	var hemi := SenateHemicycleCanvas.new()
	hemi.custom_minimum_size = Vector2(0, 175)
	hemi.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hemi.counts = {"aristocrats": a_cnt, "polemarchs": p_cnt, "philosophers": ph_cnt}
	hemi.total_seats = tot
	hv.add_child(hemi)

	# Legend & effective bonus
	var eff_bonus: float = float(mods.get("senator_effective_bonus", 0.0)) * 100.0
	var mood_pb := ProgressBar.new()
	mood_pb.max_value = 100.0
	mood_pb.value = mood
	mood_pb.custom_minimum_size = Vector2(0, 14)
	hv.add_child(mood_pb)

	var bonus_col: String = UiText.COL_GOOD if eff_bonus >= 0.0 else UiText.COL_DANGER
	var dom_id: String = "aristocrats"
	if p_cnt >= a_cnt and p_cnt >= ph_cnt:
		dom_id = "polemarchs"
	elif ph_cnt >= a_cnt and ph_cnt >= p_cnt:
		dom_id = "philosophers"
	var dom_fx: String = (
		"Эвпатриды (+доход торговли)" if dom_id == "aristocrats"
		else ("Полемархи (+боевой дух армии)" if dom_id == "polemarchs" else "Философы (+приток знаний)")
	)
	var sum_rt := RichTextLabel.new()
	sum_rt.bbcode_enabled = true
	sum_rt.fit_content = true
	sum_rt.scroll_active = false
	sum_rt.text = "Отдача совета на экономику и управление: [color=%s]%+.1f%%[/color]\nВедущая партия: [color=%s]%s[/color]" % [
		bonus_col, eff_bonus, UiText.COL_GOLD, dom_fx
	]
	hv.add_child(sum_rt)

	var notes: Array = sen.get("mood_notes", [])
	if not notes.is_empty():
		var notes_lbl := Label.new()
		notes_lbl.theme_type_variation = &"MutedLabel"
		notes_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var packed_notes: PackedStringArray = PackedStringArray()
		for n in notes:
			packed_notes.append(str(n))
		notes_lbl.text = "Факторы за последний ход: " + " • ".join(packed_notes)
		hv.add_child(notes_lbl)

	body.add_child(hemi_card)

	# 2. Three political factions
	var fac_defs := [
		{
			"id": "aristocrats",
			"name": "Эвпатриды",
			"count": a_cnt,
			"col": UiText.COL_GOLD,
			"role": "Землевладельцы и купцы. При преобладании повышают доход от торговли до +8%.",
			"wish": "Ценят полную казну и низкое перенаселение.",
		},
		{
			"id": "polemarchs",
			"name": "Полемархи",
			"count": p_cnt,
			"col": UiText.COL_DANGER,
			"role": "Военачальники и гарнизоны. При преобладании укрепляют боевой дух армий до +8%.",
			"wish": "Ценят победы в войнах и решительность в походах.",
		},
		{
			"id": "philosophers",
			"name": "Философы",
			"count": ph_cnt,
			"col": UiText.COL_INFO,
			"role": "Учёные и ораторы полиса. При преобладании ускоряют прирост знаний до +10%.",
			"wish": "Ценят активные исследования и достаток продовольствия.",
		},
	]

	var fac_grid := HBoxContainer.new()
	fac_grid.add_theme_constant_override("separation", 8)
	body.add_child(fac_grid)

	var sub_cd: int = int(sen.get("subsidy_cooldown", 0))
	var cur_treas: float = float(country.get("resources", {}).get("treasury", 0.0))

	for fd in fac_defs:
		var fid: String = str(fd["id"])
		var fcnt: int = int(fd["count"])
		var pct: float = 100.0 * float(fcnt) / float(tot)
		var is_dom: bool = (fid == dom_id)

		var fc := PanelContainer.new()
		fc.theme_type_variation = &"SubtlePanel" if is_dom else &"CardPanel"
		fc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var fv := VBoxContainer.new()
		fv.add_theme_constant_override("separation", 6)
		fc.add_child(fv)

		var f_rt := RichTextLabel.new()
		f_rt.bbcode_enabled = true
		f_rt.fit_content = true
		f_rt.scroll_active = false
		var dom_badge: String = " [color=%s][Ведущая][/color]" % UiText.COL_GOLD if is_dom else ""
		f_rt.text = "[color=%s][b]%s[/b][/color]%s\nМест: [b]%d[/b] (%.0f%%)\n[color=%s]%s\n%s[/color]" % [
			str(fd["col"]), str(fd["name"]), dom_badge,
			fcnt, pct,
			UiText.COL_MUTED, str(fd["role"]), str(fd["wish"])
		]
		fv.add_child(f_rt)

		var sup_btn := Button.new()
		sup_btn.custom_minimum_size = Vector2(0, 32)
		if sub_cd > 0:
			sup_btn.text = "Субсидия (кд: %d х.)" % sub_cd
			sup_btn.disabled = true
		else:
			sup_btn.text = "Поддержать (45 Казны)"
			sup_btn.disabled = cur_treas < 45.0
			sup_btn.tooltip_text = "Увеличить число мест партии и поднять согласие совета на 8%"
		sup_btn.pressed.connect(func() -> void:
			var res: Dictionary = GameState.senate_support_faction(cid, fid)
			emit_toast.call("Партия %s получила поддержку в Буле" % str(fd["name"]) if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
			refresh_cb.call()
		)
		fv.add_child(sup_btn)
		fac_grid.add_child(fc)

	# 3. Decrees & Actions
	var act_card := PanelContainer.new()
	act_card.theme_type_variation = &"CardPanel"
	var av := VBoxContainer.new()
	av.add_theme_constant_override("separation", 8)
	act_card.add_child(av)

	var act_hdr := Label.new()
	act_hdr.theme_type_variation = &"SectionHeader"
	act_hdr.text = "Политические действия в Буле"
	av.add_child(act_hdr)

	var act_row := HBoxContainer.new()
	act_row.add_theme_constant_override("separation", 10)
	av.add_child(act_row)

	var sp_cd: int = int(sen.get("speech_cooldown", 0))
	var cur_inf: float = float(country.get("resources", {}).get("influence", 0.0))
	var speech_btn := Button.new()
	speech_btn.theme_type_variation = &"PrimaryButton"
	speech_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speech_btn.custom_minimum_size = Vector2(0, 36)
	if sp_cd > 0:
		speech_btn.text = "Речь перед Буле (кд: %d х.)" % sp_cd
		speech_btn.disabled = true
	else:
		speech_btn.text = "Произнести речь (15 Влияния, +16% согласия)"
		speech_btn.disabled = cur_inf < 15.0
	speech_btn.pressed.connect(func() -> void:
		var res: Dictionary = GameState.senate_deliver_speech(cid)
		emit_toast.call("Речь укрепила доверие Буле" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
		refresh_cb.call()
	)
	act_row.add_child(speech_btn)

	var has_census_tech: bool = (country.get("researched_techs", []) as Array).has("pol_03_census")
	var cur_cit: int = int(country.get("population", {}).get("citizens", 0))
	var census_btn := Button.new()
	census_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	census_btn.custom_minimum_size = Vector2(0, 36)
	census_btn.text = "Созвать ценз (+25 сенаторов, 20 Вл.)"
	census_btn.disabled = (not has_census_tech) or cur_inf < 20.0 or cur_cit < 2000
	if not has_census_tech:
		census_btn.tooltip_text = "Требуется технология «Учёт населения и ценз»"
	elif cur_cit < 2000:
		census_btn.tooltip_text = "Требуется не менее 2 000 граждан"
	census_btn.pressed.connect(func() -> void:
		var res: Dictionary = GameState.senate_summon_census(cid)
		emit_toast.call("Совет пополнен новыми сенаторами (+25)" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
		refresh_cb.call()
	)
	act_row.add_child(census_btn)

	body.add_child(act_card)
