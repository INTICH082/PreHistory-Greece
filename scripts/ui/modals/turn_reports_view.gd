class_name TurnReportsView
extends RefCounted

## Renders Battle Reports and Turn Events Log inside GameModals.


static func render(body: VBoxContainer) -> void:
	var b_hdr := Label.new()
	b_hdr.theme_type_variation = &"SectionHeader"
	b_hdr.text = "Отчёты о битвах (%d)" % GameState.battle_reports.size()
	body.add_child(b_hdr)

	if GameState.battle_reports.is_empty():
		var empty_b := Label.new()
		empty_b.theme_type_variation = &"MutedLabel"
		empty_b.text = "В минувший ход сражений не было."
		body.add_child(empty_b)
	else:
		for rep_var in GameState.battle_reports:
			var rep: Dictionary = rep_var
			var atk_id: String = str(rep.get("attacker_id", ""))
			var def_id: String = str(rep.get("defender_id", ""))
			var win_id: String = str(rep.get("winner_id", ""))
			var atk_name: String = str(GameData.get_province(atk_id).get("country_name", atk_id))
			var def_name: String = str(GameData.get_province(def_id).get("country_name", def_id))
			var win_name: String = str(GameData.get_province(win_id).get("country_name", win_id))
			var bio: Dictionary = GameData.get_biome(str(rep.get("biome", "")))

			var card := PanelContainer.new()
			card.theme_type_variation = &"CardPanel"
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 10)
			card.add_child(hb)

			var fl_a := TextureRect.new()
			fl_a.custom_minimum_size = Vector2(36, 36)
			fl_a.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			fl_a.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			fl_a.texture = GameAssets.get_country_flag(atk_id)
			hb.add_child(fl_a)

			var info := RichTextLabel.new()
			info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			info.bbcode_enabled = true
			info.fit_content = true
			info.scroll_active = false
			info.text = (
				"[b]Сражение при «%s»[/b] (%s)\n" % [str(rep.get("subprovince_name", "")), str(bio.get("name", ""))]
				+ "Атака (%s): %d → [color=#e8c97e]%d[/color]  |  Оборона (%s): %d → [color=#e8c97e]%d[/color]\n" % [
					atk_name, int(rep.get("attacker_pre", 0)), int(rep.get("attacker_post", 0)),
					def_name, int(rep.get("defender_pre", 0)), int(rep.get("defender_post", 0))
				]
				+ "Победитель: [color=#5cba86][b]%s[/b][/color]" % win_name
			)
			hb.add_child(info)

			var fl_d := TextureRect.new()
			fl_d.custom_minimum_size = Vector2(36, 36)
			fl_d.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			fl_d.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			fl_d.texture = GameAssets.get_country_flag(def_id)
			hb.add_child(fl_d)

			body.add_child(card)

	var e_hdr := Label.new()
	e_hdr.theme_type_variation = &"SectionHeader"
	e_hdr.text = "События хода (%d)" % GameState.turn_events_log.size()
	body.add_child(e_hdr)

	if GameState.turn_events_log.is_empty():
		var empty_e := Label.new()
		empty_e.theme_type_variation = &"MutedLabel"
		empty_e.text = "Новых событий за ход нет."
		body.add_child(empty_e)
	else:
		for ev_var in GameState.turn_events_log:
			var ev: Dictionary = ev_var
			var cat: String = str(ev.get("category", "info"))
			var tag: String = "[Ход]"
			var col: Color = Color(0.92, 0.90, 0.84)
			match cat:
				"battle":
					tag = "[Бой]"
					col = Color(0.95, 0.52, 0.48)
				"capture":
					tag = "[Захват]"
					col = Color(0.95, 0.80, 0.42)
				"building":
					tag = "[Стройка]"
					col = Color(0.45, 0.82, 0.58)
				"tech":
					tag = "[Наука]"
					col = Color(0.48, 0.72, 0.95)
				"diplomacy", "war":
					tag = "[Совет]"
					col = Color(0.88, 0.68, 0.95)
				"trade":
					tag = "[Торговля]"
					col = Color(0.95, 0.85, 0.45)

			var card := PanelContainer.new()
			card.theme_type_variation = &"SubtlePanel"
			var lbl := Label.new()
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lbl.modulate = col
			lbl.text = "%s  %s" % [tag, str(ev.get("text", ""))]
			card.add_child(lbl)
			body.add_child(card)
