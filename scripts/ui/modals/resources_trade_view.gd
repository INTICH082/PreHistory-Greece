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
	t_hdr.text = "Торговые ресурсы Эллады (12)"
	body.add_child(t_hdr)

	var t_grid := GridContainer.new()
	t_grid.columns = 2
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
		rt.text = "[b]%s[/b]\nЗапас: [color=#e8c97e]%d[/color] (%+d/ход) | Цена: %d | Залежи: %d" % [
			str(tr.get("name", tid)), int(stock.get(tid, 0)), int(tprod.get(tid, 0)), int(tr.get("base_price", 10)), dep_total
		]
		hb.add_child(rt)
		t_grid.add_child(card)
