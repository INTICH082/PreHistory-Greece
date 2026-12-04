class_name ResourcesTradeView
extends RefCounted

## Renders Resources, Trade Production, Market Share, and Trade Deals tab inside GameModals.


static func render(body: VBoxContainer, emit_toast: Callable, refresh_cb: Callable) -> void:
	var cid: String = GameState.player_country_id
	var country: Dictionary = GameState.countries.get(cid, {})
	var res_map: Dictionary = country.get("resources", {})
	var inc_map: Dictionary = GameState.get_turn_income_preview(cid)
	var stock: Dictionary = country.get("trade_stock", {})
	var tprod: Dictionary = inc_map.get("trade_production", {})
	var shares: Dictionary = ModifierEngine.compute_market_shares(GameState)
	var my_share_pct: float = float(shares.get(cid, 0.0)) * 100.0

	var p_hdr := Label.new()
	p_hdr.theme_type_variation = &"SectionHeader"
	p_hdr.text = "Основные ресурсы (5)"
	body.add_child(p_hdr)

	var p_grid := GridContainer.new()
	p_grid.columns = 3
	p_grid.add_theme_constant_override("h_separation", 8)
	p_grid.add_theme_constant_override("v_separation", 8)
	body.add_child(p_grid)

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

	# Market share & active export deals card
	var deal_card := PanelContainer.new()
	deal_card.theme_type_variation = &"CardPanel"
	var d_vb := VBoxContainer.new()
	d_vb.add_theme_constant_override("separation", 8)
	deal_card.add_child(d_vb)

	var d_hdr := Label.new()
	d_hdr.theme_type_variation = &"SectionHeader"
	d_hdr.text = "Торговые сделки и доля рынка (%.1f%% / 90%% для монополии)" % my_share_pct
	d_vb.add_child(d_hdr)

	var share_pb := ProgressBar.new()
	share_pb.max_value = 90.0
	share_pb.value = minf(90.0, my_share_pct)
	share_pb.custom_minimum_size = Vector2(0, 14)
	d_vb.add_child(share_pb)

	var deal_row := HBoxContainer.new()
	deal_row.add_theme_constant_override("separation", 8)
	d_vb.add_child(deal_row)

	var res_opt := OptionButton.new()
	res_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for tr_var in GameData.trade_resources:
		var tr: Dictionary = tr_var
		var tid: String = str(tr["id"])
		var amt: int = int(stock.get(tid, 0))
		res_opt.add_item("%s (склад: %d)" % [str(tr["name"]), amt])
		res_opt.set_item_metadata(res_opt.item_count - 1, tid)
	deal_row.add_child(res_opt)

	var partner_opt := OptionButton.new()
	partner_opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for p_var in GameData.provinces:
		var p: Dictionary = p_var
		var oid: String = str(p["id"])
		if oid == cid or ModifierEngine.get_owned_subprovinces(oid, GameState).is_empty():
			continue
		if GameState.are_at_war(cid, oid):
			continue
		partner_opt.add_item("%s (%+d)" % [str(p["country_name"]), GameState.get_relation(cid, oid)])
		partner_opt.set_item_metadata(partner_opt.item_count - 1, oid)
	deal_row.add_child(partner_opt)

	var export_btn := Button.new()
	export_btn.theme_type_variation = &"PrimaryButton"
	export_btn.text = "Экспорт (2 ед.)"
	export_btn.disabled = (partner_opt.item_count == 0)
	export_btn.pressed.connect(func() -> void:
		if res_opt.selected < 0 or partner_opt.selected < 0:
			return
		var rid: String = str(res_opt.get_item_metadata(res_opt.selected))
		var pid: String = str(partner_opt.get_item_metadata(partner_opt.selected))
		var dres: Dictionary = DiplomacyWarSystem.create_trade_deal(cid, pid, rid, 2, GameState)
		if bool(dres.get("ok", false)):
			emit_toast.call("Сделка заключена (+%d казны/ход)" % int(dres.get("price_per_turn", 0)), false)
			refresh_cb.call()
		else:
			emit_toast.call(str(dres.get("reason", "Ошибка сделки")), true)
	)
	deal_row.add_child(export_btn)

	# Active deals list
	var has_my_deals: bool = false
	for d_var in GameState.trade_deals:
		var d: Dictionary = d_var
		if str(d.get("from", "")) == cid or str(d.get("to", "")) == cid:
			has_my_deals = true
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 8)
			var is_exp: bool = str(d.get("from", "")) == cid
			var other_id: String = str(d.get("to", "")) if is_exp else str(d.get("from", ""))
			var other_name: String = str(GameData.get_province(other_id).get("country_name", other_id))
			var tr_name: String = str(GameData.get_trade_resource(str(d.get("resource_id", ""))).get("name", d.get("resource_id", "")))
			var lbl := Label.new()
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lbl.text = "%s %s (%s): %+d казны/ход • ост. %d х." % [
				"Экспорт в" if is_exp else "Импорт из",
				other_name,
				tr_name,
				int(d.get("price_per_turn", 0)) if is_exp else -int(round(float(d.get("price_per_turn", 0)) * 0.5)),
				int(d.get("turns_left", 0))
			]
			row.add_child(lbl)
			var cancel_b := Button.new()
			cancel_b.text = "Разорвать"
			cancel_b.pressed.connect(func() -> void:
				DiplomacyWarSystem.cancel_trade_deal(str(d.get("id", "")), GameState)
				refresh_cb.call()
			)
			row.add_child(cancel_b)
			d_vb.add_child(row)

	if not has_my_deals:
		var none_lbl := Label.new()
		none_lbl.theme_type_variation = &"MutedLabel"
		none_lbl.text = "Нет активных торговых сделок. Накапливайте товары добычей или мастерскими и экспортируйте."
		d_vb.add_child(none_lbl)

	body.add_child(deal_card)

	var t_hdr := Label.new()
	t_hdr.theme_type_variation = &"SectionHeader"
	t_hdr.text = "Рынок Эллады по всем 12 товарам (порог монополии: 90%)"
	body.add_child(t_hdr)

	var per_shares: Dictionary = ModifierEngine.compute_per_resource_market_shares(GameState)
	var mono_count: int = 0
	for k_var in per_shares.keys():
		if bool((per_shares[k_var] as Dictionary).get("monopoly", false)):
			mono_count += 1
	var mono_info := RichTextLabel.new()
	mono_info.bbcode_enabled = true
	mono_info.fit_content = true
	mono_info.scroll_active = false
	var mono_col: String = UiText.COL_GOOD if mono_count >= 12 else (UiText.COL_GOLD if mono_count > 0 else UiText.COL_MUTED)
	mono_info.text = "Ваших монополий (>=90%% рынка): [color=%s][b]%d / %d[/b][/color]  •  [color=%s]Общая доля рассчитывается по добыче, запасам и экспорту[/color]" % [
		mono_col, mono_count, GameData.trade_resources.size(), UiText.COL_MUTED
	]
	body.add_child(mono_info)

	var t_grid := GridContainer.new()
	var est_w: float = body.get_parent_control().size.x if body.get_parent_control() != null else 800.0
	t_grid.columns = 1 if (est_w > 100.0 and est_w < 540.0) else 2
	t_grid.add_theme_constant_override("h_separation", 8)
	t_grid.add_theme_constant_override("v_separation", 8)
	body.add_child(t_grid)

	var owned_provs: Array[String] = GameState.get_owned_provinces(cid)
	for tr_var in GameData.trade_resources:
		var tr: Dictionary = tr_var
		var tid: String = str(tr.get("id", ""))
		var dep_total: int = 0
		for pid in owned_provs:
			dep_total += int(GameData.get_province(pid).get("trade_resource_deposits", {}).get(tid, 0))

		var m_info: Dictionary = per_shares.get(tid, {})
		var my_pct: float = float(m_info.get("player_pct", 0.0))
		var leader_id: String = str(m_info.get("leader_id", ""))
		var leader_pct: float = float(m_info.get("leader_pct", 0.0))
		var is_mono: bool = bool(m_info.get("monopoly", false))
		var leader_name: String = str(GameData.get_province(leader_id).get("country_name", leader_id)) if not leader_id.is_empty() else "—"

		var card := PanelContainer.new()
		card.theme_type_variation = &"SubtlePanel" if is_mono else &"CardPanel"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 4)
		card.add_child(cv)

		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		cv.add_child(hb)

		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(36, 36)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.texture = GameAssets.get_resource_icon(tid)
		hb.add_child(icon)

		var prod_val: int = int(tprod.get(tid, 0))
		var prod_col: String = UiText.COL_GOOD if prod_val > 0 else UiText.COL_MUTED
		var pct_col: String = UiText.COL_GOOD if is_mono else (UiText.COL_GOLD if my_pct >= 50.0 else UiText.COL_IVORY)
		var badge: String = "  [color=%s][МОНОПОЛИЯ][/color]" % UiText.COL_GOOD if is_mono else ""
		var rt := RichTextLabel.new()
		rt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rt.bbcode_enabled = true
		rt.fit_content = true
		rt.scroll_active = false
		rt.text = "[b]%s[/b]%s\nЗапас: [color=%s]%d[/color] ([color=%s]%+d/ход[/color]) • Цена: %d • Залежи: %d\nВаша доля: [color=%s][b]%.1f%%[/b][/color]" % [
			str(tr.get("name", tid)), badge,
			UiText.COL_GOLD, int(stock.get(tid, 0)),
			prod_col, prod_val,
			int(tr.get("base_price", 10)), dep_total,
			pct_col, my_pct
		]
		hb.add_child(rt)

		# Progress bar + 90% threshold marker + leader flag
		var bar_h := HBoxContainer.new()
		bar_h.add_theme_constant_override("separation", 6)
		cv.add_child(bar_h)

		var bar_wrap := Control.new()
		bar_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar_wrap.custom_minimum_size = Vector2(0, 14)
		var pb := ProgressBar.new()
		pb.set_anchors_preset(Control.PRESET_FULL_RECT)
		pb.max_value = 100.0
		pb.value = clampf(my_pct, 0.0, 100.0)
		pb.show_percentage = false
		bar_wrap.add_child(pb)

		var thr_line := ColorRect.new()
		thr_line.color = Color(0.95, 0.85, 0.45, 0.88)
		thr_line.anchor_left = 0.90
		thr_line.anchor_right = 0.90
		thr_line.anchor_top = 0.0
		thr_line.anchor_bottom = 1.0
		thr_line.offset_left = -1.0
		thr_line.offset_right = 1.0
		thr_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar_wrap.add_child(thr_line)
		bar_h.add_child(bar_wrap)

		if not leader_id.is_empty():
			var l_flag := TextureRect.new()
			l_flag.custom_minimum_size = Vector2(18, 13)
			l_flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			l_flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			l_flag.texture = GameAssets.get_country_flag(leader_id)
			bar_h.add_child(l_flag)

		var l_lbl := Label.new()
		l_lbl.theme_type_variation = &"MutedLabel"
		l_lbl.add_theme_font_size_override("font_size", 11)
		l_lbl.text = "Лидер: %s (%.0f%%)" % [leader_name, leader_pct]
		bar_h.add_child(l_lbl)

		t_grid.add_child(card)
