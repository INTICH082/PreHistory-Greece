class_name DiplomacyModalView
extends RefCounted

## Renders Diplomacy & Peace Treaties tab inside GameModals.


static func render(body: VBoxContainer, emit_toast: Callable, confirm_cb: Callable, refresh_cb: Callable) -> void:
	var pid: String = GameState.player_country_id
	var imp_cost: int = int(round(10.0 * ModifierEngine.get_diplomacy_cost_multiplier(pid, GameState)))
	var ally_cost: int = int(round(20.0 * ModifierEngine.get_diplomacy_cost_multiplier(pid, GameState)))

	for p_var in GameData.provinces:
		var p: Dictionary = p_var
		var other_id: String = str(p.get("id", ""))
		if other_id == pid:
			continue
		var oc: Dictionary = GameState.countries.get(other_id, {})
		var alive: bool = not ModifierEngine.get_owned_subprovinces(other_id, GameState).is_empty()
		var rel: int = GameState.get_relation(pid, other_id)
		var allied: bool = GameState.are_allied(pid, other_id)
		var at_war: bool = GameState.are_at_war(pid, other_id)
		var vassal_of: String = str(oc.get("vassal_of", ""))
		var gov: Dictionary = GameData.get_government(str(oc.get("government", "monarchy")))

		var card := PanelContainer.new()
		card.theme_type_variation = &"SubtlePanel" if not alive else &"CardPanel"
		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 6)
		card.add_child(vb)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		vb.add_child(hb)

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
		info.scroll_active = false
		var status_str: String = "[color=%s]Покорена[/color]" % UiText.COL_MUTED
		if alive:
			if at_war:
				var wscore: int = DiplomacyWarSystem.get_war_score_for(pid, other_id, GameState)
				status_str = "[color=%s]Война (счёт: %+d%%)[/color]" % [UiText.COL_DANGER, wscore]
			elif vassal_of == pid:
				status_str = "[color=%s]Ваш вассал[/color]" % UiText.COL_PURPLE
			elif not vassal_of.is_empty():
				var ov_name: String = str(GameData.get_province(vassal_of).get("country_name", vassal_of))
				status_str = "[color=%s]Вассал (%s)[/color]" % [UiText.COL_PURPLE, ov_name]
			elif allied:
				status_str = "[color=%s]Союз[/color]" % UiText.COL_GOOD
			else:
				status_str = "Мир"
		var rel_col: String = UiText.COL_GOOD if rel >= 20 else (UiText.COL_DANGER if rel <= -20 else UiText.COL_GOLD)
		info.text = "[b]%s[/b] (%s)\n%s • [color=%s]%+d[/color]" % [
			str(p.get("country_name", other_id)), str(gov.get("name", "")), status_str, rel_col, rel
		]
		hb.add_child(info)

		if alive:
			var imp_btn := Button.new()
			imp_btn.text = "+Отнош. (%d)" % imp_cost
			imp_btn.tooltip_text = "Улучшить отношения (%d Вл.)" % imp_cost
			imp_btn.disabled = at_war
			imp_btn.pressed.connect(func() -> void:
				var res: Dictionary = GameState.improve_relations(pid, other_id)
				emit_toast.call("Отношения улучшены" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
			)
			hb.add_child(imp_btn)

			var ally_btn := Button.new()
			ally_btn.text = "Разрыв" if allied else "Союз (%d)" % ally_cost
			ally_btn.disabled = at_war
			ally_btn.pressed.connect(func() -> void:
				var res: Dictionary = GameState.toggle_alliance(pid, other_id)
				emit_toast.call("Союз обновлён" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
			)
			hb.add_child(ally_btn)

			var war_btn := Button.new()
			war_btn.theme_type_variation = &"DangerButton"
			war_btn.text = "Война"
			war_btn.disabled = at_war or vassal_of == pid
			war_btn.pressed.connect(func() -> void:
				var cname: String = str(p.get("country_name", other_id))
				var on_war := func() -> void:
					var res: Dictionary = GameState.declare_war(pid, other_id)
					emit_toast.call("Объявлена война!" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
					refresh_cb.call()
				confirm_cb.call(
					"Объявление войны",
					"Вы уверены, что хотите объявить войну державе [b]%s[/b]? Её союзники могут вступить в конфликт!" % cname,
					on_war,
					"Объявить войну"
				)
			)
			hb.add_child(war_btn)

		# Peace negotiation bar when at war
		if alive and at_war:
			var peace_row := HBoxContainer.new()
			peace_row.add_theme_constant_override("separation", 6)
			vb.add_child(peace_row)
			var terms: Array[Dictionary] = DiplomacyWarSystem.get_available_peace_terms(pid, other_id, GameState)
			for t in terms:
				var tid: String = str(t["id"])
				var pb := Button.new()
				pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				pb.add_theme_font_size_override("font_size", 11)
				pb.text = str(t["name"])
				pb.tooltip_text = str(t["description"])
				pb.disabled = not bool(t.get("ok", false))
				pb.pressed.connect(func() -> void:
					var pres: Dictionary = DiplomacyWarSystem.conclude_peace(pid, other_id, tid, GameState)
					emit_toast.call("Мирный договор заключён!" if bool(pres.get("ok", false)) else str(pres.get("reason", "")), not bool(pres.get("ok", false)))
					refresh_cb.call()
				)
				peace_row.add_child(pb)

		body.add_child(card)
