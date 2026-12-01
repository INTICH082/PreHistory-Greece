class_name TechModalView
extends RefCounted

## Renders the 4-branch Technology Tree tab inside GameModals (fixed cost, order, and effect labels).


static func render(body: VBoxContainer, selected_branch: String, on_branch_changed: Callable, emit_toast: Callable) -> void:
	var cid: String = GameState.player_country_id
	var country: Dictionary = GameState.countries.get(cid, {})
	var researched: Array = country.get("researched_techs", [])
	var cur_tech: String = str(country.get("current_tech_id", ""))
	var cur_prog: int = int(country.get("current_tech_progress", 0))

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	body.add_child(tabs)

	var branch_names := {"army": "Армия", "infrastructure": "Инфраструктура", "culture": "Культура", "politics": "Политика"}
	for b_id in ["army", "infrastructure", "culture", "politics"]:
		var tb := Button.new()
		tb.text = str(branch_names[b_id])
		tb.toggle_mode = true
		tb.button_pressed = (b_id == selected_branch)
		tb.theme_type_variation = &"PrimaryButton" if b_id == selected_branch else &"Button"
		tb.pressed.connect(func() -> void:
			on_branch_changed.call(b_id)
		)
		tabs.add_child(tb)

	var branch: Dictionary = GameData.tech_branches.get(selected_branch, {})
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	body.add_child(grid)

	for t_var in branch.get("technologies", []):
		var t: Dictionary = t_var
		var tid: String = str(t.get("id", ""))
		var is_done: bool = researched.has(tid)
		var is_cur: bool = (tid == cur_tech)
		var cost: int = GameData.get_tech_cost(t)
		var order_num: int = GameData.get_tech_order(t)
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
			order_num, str(t.get("name", tid)), status_tag, _format_tech_effects(t.get("effects", {}))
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
				emit_toast.call("Выбрано исследование" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
			)
		hb.add_child(btn)
		grid.add_child(card)


static func _format_tech_effects(effects: Dictionary) -> String:
	if effects.is_empty():
		return ""
	var parts: PackedStringArray = PackedStringArray()
	for k_var in effects.keys():
		var k: String = str(k_var)
		var v: Variant = effects[k_var]
		if k == "unlock_building":
			var b: Dictionary = GameData.get_building(str(v))
			parts.append("Открывает: %s" % str(b.get("name", str(v))))
		elif k == "unlock_buildings" and typeof(v) == TYPE_ARRAY:
			var names: PackedStringArray = PackedStringArray()
			for bv in (v as Array):
				names.append(str(GameData.get_building(str(bv)).get("name", str(bv))))
			parts.append("Открывает: %s" % ", ".join(names))
		elif typeof(v) == TYPE_BOOL:
			if bool(v):
				parts.append(k)
		elif typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
			var fv: float = float(v)
			if absf(fv) <= 2.0:
				parts.append("%s %+.0f%%" % [k, fv * 100.0])
			else:
				parts.append("%s %+d" % [k, int(fv)])
		else:
			parts.append("%s: %s" % [k, str(v)])
	return " • ".join(parts)
