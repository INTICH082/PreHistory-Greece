class_name GovernmentLawsView
extends RefCounted

## Renders Government and Laws tabs inside GameModals.


static func render_government(body: VBoxContainer, emit_toast: Callable) -> void:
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
		fx_lbl.text = format_modifiers_bbcode(g.get("buffs", {}), g.get("debuffs", {}))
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
				emit_toast.call("Форма правления изменена" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
			)
		hbox.add_child(btn)
		body.add_child(card)


static func render_laws(body: VBoxContainer, emit_toast: Callable) -> void:
	var cid: String = GameState.player_country_id
	var country: Dictionary = GameState.countries.get(cid, {})
	var active_laws: Dictionary = country.get("laws", {})
	var cost_mult: float = ModifierEngine.get_law_cost_multiplier(cid, GameState)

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
			var cost: int = int(round(float(opt.get("influence_cost", 15)) * cost_mult))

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
			fx.text = format_modifiers_bbcode(opt.get("buffs", {}), opt.get("debuffs", {}))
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
					emit_toast.call("Закон принят" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
				)
			ov.add_child(btn)
			opts_h.add_child(opt_card)

		body.add_child(card)


static func format_modifiers_bbcode(buffs: Dictionary, debuffs: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for k in buffs.keys():
		parts.append("[color=#5cba86]+ %s: %s[/color]" % [str(k), _fmt_val(buffs[k])])
	for k in debuffs.keys():
		parts.append("[color=#d96b64]- %s: %s[/color]" % [str(k), _fmt_val(debuffs[k])])
	return "\n".join(parts) if not parts.is_empty() else "[color=#9aa3ad]Без модификаторов[/color]"


static func _fmt_val(v: Variant) -> String:
	if typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT:
		var fv: float = float(v)
		if absf(fv) <= 2.0 and fv != 0.0:
			return "%+.0f%%" % (fv * 100.0)
	return str(v)
