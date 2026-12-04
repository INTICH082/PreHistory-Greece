class_name DiplomacyWarSystem
extends RefCounted

## Handles war scores, peace treaties, vassalization, trade deals, ally call-to-arms, and victory/defeat evaluation.


static func find_war_index(country_a: String, country_b: String, state: Node) -> int:
	var wars: Array = state.get("active_wars")
	for i in range(wars.size()):
		var w: Dictionary = wars[i]
		var atk: String = str(w.get("attacker", ""))
		var def: String = str(w.get("defender", ""))
		if (atk == country_a and def == country_b) or (atk == country_b and def == country_a):
			return i
	return -1


static func get_war_score_for(country_id: String, enemy_id: String, state: Node) -> int:
	var idx: int = find_war_index(country_id, enemy_id, state)
	if idx < 0:
		return 0
	var wars: Array = state.get("active_wars")
	var w: Dictionary = wars[idx]
	var raw: int = int(w.get("war_score", 0)) # positive = attacker winning, negative = defender winning
	return raw if str(w.get("attacker", "")) == country_id else -raw


static func add_war_score(winner_id: String, loser_id: String, points: int, state: Node) -> void:
	var idx: int = find_war_index(winner_id, loser_id, state)
	if idx < 0:
		return
	var wars: Array = state.get("active_wars")
	var w: Dictionary = wars[idx]
	var cur: int = int(w.get("war_score", 0))
	if str(w.get("attacker", "")) == winner_id:
		w["war_score"] = clampi(cur + points, -100, 100)
	else:
		w["war_score"] = clampi(cur - points, -100, 100)
	wars[idx] = w


static func call_allies_on_war(attacker_id: String, defender_id: String, state: Node) -> void:
	var countries: Dictionary = state.get("countries")
	var def_c: Dictionary = countries.get(defender_id, {})
	var def_allies: Array = (def_c.get("allies", []) as Array).duplicate()
	for ally_var in def_allies:
		var ally_id: String = str(ally_var)
		if ally_id == attacker_id or ally_id.is_empty():
			continue
		if state.call("get_owned_provinces", ally_id).is_empty():
			continue
		if not bool(state.call("are_at_war", attacker_id, ally_id)):
			# Defensive ally joins war against attacker unless allied with attacker too
			if bool(state.call("are_allied", attacker_id, ally_id)):
				continue
			var wars: Array = state.get("active_wars")
			wars.append({"attacker": attacker_id, "defender": ally_id, "war_score": 0})
			state.call("_set_symmetric_relation", attacker_id, ally_id, -80)
			var aname: String = str(GameData.get_province(ally_id).get("country_name", ally_id))
			var dname: String = str(GameData.get_province(defender_id).get("country_name", defender_id))
			state.call("_push_turn_event", "diplomacy", "Союзник %s вступил в войну на стороне %s" % [aname, dname])


static func get_available_peace_terms(country_a: String, country_b: String, state: Node) -> Array[Dictionary]:
	var war_cfg: Dictionary = GameData.config.get("war", {})
	var thresholds: Dictionary = war_cfg.get("peace_thresholds", {})
	var rep_pct: int = int(thresholds.get("reparations_percent", 70))
	var vas_pct: int = int(thresholds.get("liberate_or_vassalize_only_percent", 85))
	var anx_pct: int = int(thresholds.get("annex_or_full_vassalize_percent", 100))

	var score: int = get_war_score_for(country_a, country_b, state)
	var b_subs: Array[String] = ModifierEngine.get_owned_subprovinces(country_b, state)
	var can_annex_by_occupation: bool = b_subs.is_empty()

	var terms: Array[Dictionary] = [
		{
			"id": "white_peace",
			"name": "Белый мир",
			"description": "Прекращение огня на текущих границах.",
			"ok": score >= -20,
			"req_score": -20,
		},
		{
			"id": "reparations",
			"name": "Репарации (%d+ счёта)" % rep_pct,
			"description": "Проигравший отдаёт 35% казны и платит дань 10 ходов.",
			"ok": score >= rep_pct or can_annex_by_occupation,
			"req_score": rep_pct,
		},
		{
			"id": "vassalize",
			"name": "Вассализация (%d+ счёта)" % vas_pct,
			"description": "Побеждённая держава становится вашим вассалом.",
			"ok": score >= vas_pct or can_annex_by_occupation,
			"req_score": vas_pct,
		},
		{
			"id": "annex",
			"name": "Полная аннексия (%d счёта)" % anx_pct,
			"description": "Присоединить все оставшиеся земли побеждённого.",
			"ok": score >= anx_pct or can_annex_by_occupation,
			"req_score": anx_pct,
		},
	]
	return terms


static func conclude_peace(requester_id: String, target_id: String, term_id: String, state: Node) -> Dictionary:
	var idx: int = find_war_index(requester_id, target_id, state)
	if idx < 0:
		return {"ok": false, "reason": "Между державами нет войны"}

	var available: Array[Dictionary] = get_available_peace_terms(requester_id, target_id, state)
	var chosen: Dictionary = {}
	for t in available:
		if str(t["id"]) == term_id:
			chosen = t
			break
	if chosen.is_empty():
		return {"ok": false, "reason": "Неизвестные условия мира"}
	if not bool(chosen.get("ok", false)):
		return {"ok": false, "reason": "Нужен военный счёт ≥ %d%% (сейчас %d%%)" % [int(chosen.get("req_score", 0)), get_war_score_for(requester_id, target_id, state)]}

	var wars: Array = state.get("active_wars")
	wars.remove_at(idx)

	var countries: Dictionary = state.get("countries")
	var req_c: Dictionary = countries.get(requester_id, {})
	var tgt_c: Dictionary = countries.get(target_id, {})

	# Clear active marches into former enemy territory
	var armies: Dictionary = state.get("armies")
	for aid_var in armies.keys():
		var a: Dictionary = armies[aid_var]
		var acid: String = str(a.get("country_id", ""))
		if acid == requester_id or acid == target_id:
			a["route_nodes"] = []

	var req_name: String = str(GameData.get_province(requester_id).get("country_name", requester_id))
	var tgt_name: String = str(GameData.get_province(target_id).get("country_name", target_id))

	match term_id:
		"white_peace":
			state.call("_set_symmetric_relation", requester_id, target_id, -15)
			state.call("_push_turn_event", "diplomacy", "Заключён белый мир: %s и %s" % [req_name, tgt_name])
		"reparations":
			var tgt_res: Dictionary = tgt_c.get("resources", {})
			var req_res: Dictionary = req_c.get("resources", {})
			var lump: float = floor(float(tgt_res.get("treasury", 0.0)) * 0.35)
			tgt_res["treasury"] = float(tgt_res.get("treasury", 0.0)) - lump
			req_res["treasury"] = float(req_res.get("treasury", 0.0)) + lump
			tgt_c["reparations_to"] = requester_id
			tgt_c["reparations_amount"] = 18
			tgt_c["reparations_turns"] = 10
			state.call("_set_symmetric_relation", requester_id, target_id, -30)
			state.call("_push_turn_event", "diplomacy", "%s выплачивает репарации %s (%d казны + 18/ход)" % [tgt_name, req_name, int(lump)])
		"vassalize":
			tgt_c["vassal_of"] = requester_id
			var vlist: Array = req_c.get("vassals", [])
			if not vlist.has(target_id):
				vlist.append(target_id)
			req_c["vassals"] = vlist
			state.call("_set_symmetric_relation", requester_id, target_id, 15)
			state.call("_push_turn_event", "diplomacy", "%s стал вассалом державы %s" % [tgt_name, req_name])
		"annex":
			var mo: Dictionary = state.get("mini_province_owners")
			for sid_var in mo.keys():
				if str(mo[sid_var]) == target_id:
					mo[sid_var] = requester_id
					var sub: Dictionary = GameData.get_subprovince(str(sid_var))
					state.call("_sync_macro_province_ownership", str(sub.get("parent_province_id", "")), requester_id)
			var po: Dictionary = state.get("province_owners")
			for pid_var in po.keys():
				if str(po[pid_var]) == target_id:
					po[pid_var] = requester_id
			# Disband annexed armies & absorb part of population as slaves/foreigners
			for aid_var in armies.keys():
				if str((armies[aid_var] as Dictionary).get("country_id", "")) == target_id:
					armies.erase(aid_var)
			var tgt_pop: Dictionary = tgt_c.get("population", {})
			var req_pop: Dictionary = req_c.get("population", {})
			req_pop["slaves_foreigners"] = int(req_pop.get("slaves_foreigners", 0)) + int(float(tgt_pop.get("citizens", 0)) * 0.45)
			tgt_pop["citizens"] = 0
			tgt_pop["senators"] = 0
			tgt_pop["slaves_foreigners"] = 0
			# Remove vassal/alliance links of annexed country
			_clear_country_pacts(target_id, state)
			state.call("_push_turn_event", "diplomacy", "%s полностью аннексировал державу %s!" % [req_name, tgt_name])

	state.emit_signal("armies_updated")
	state.emit_signal("country_updated", requester_id)
	state.emit_signal("country_updated", target_id)
	return {"ok": true, "term": term_id}


static func _clear_country_pacts(cid: String, state: Node) -> void:
	var countries: Dictionary = state.get("countries")
	for oc_var in countries.values():
		var oc: Dictionary = oc_var
		var al: Array = oc.get("allies", [])
		al.erase(cid)
		var vs: Array = oc.get("vassals", [])
		vs.erase(cid)
		if str(oc.get("vassal_of", "")) == cid:
			oc["vassal_of"] = ""
	var deals: Array = state.get("trade_deals")
	for i in range(deals.size() - 1, -1, -1):
		var d: Dictionary = deals[i]
		if str(d.get("from", "")) == cid or str(d.get("to", "")) == cid:
			deals.remove_at(i)


static func check_instant_capitulation(attacker_id: String, defender_id: String, state: Node) -> void:
	var cap_cfg: Dictionary = GameData.config.get("war", {}).get("instant_capitulation", {})
	if not bool(cap_cfg.get("enabled", true)):
		return
	var def_armies: Array = state.call("get_country_armies", defender_id)
	if not def_armies.is_empty():
		return
	var countries: Dictionary = state.get("countries")
	var def_c: Dictionary = countries.get(defender_id, {})
	var res: Dictionary = def_c.get("resources", {})
	if float(res.get("treasury", 0)) >= 120.0 and float(res.get("food", 0)) >= 40.0:
		return
	# Check if defender's home capital subprovince is already captured by attacker
	var cap_sub_id: String = ""
	for s_var in GameData.get_province_subprovinces(defender_id):
		var s: Dictionary = s_var
		if bool(s.get("is_capital", false)):
			cap_sub_id = str(s["id"])
			break
	if not cap_sub_id.is_empty() and str(state.call("get_subprovince_owner", cap_sub_id)) == attacker_id:
		add_war_score(attacker_id, defender_id, 100, state)
		if defender_id != str(state.get("player_country_id")):
			conclude_peace(attacker_id, defender_id, "vassalize", state)


static func create_trade_deal(from_id: String, to_id: String, resource_id: String, amount: int, state: Node) -> Dictionary:
	if from_id == to_id:
		return {"ok": false, "reason": "Нельзя торговать с самим собой"}
	if bool(state.call("are_at_war", from_id, to_id)):
		return {"ok": false, "reason": "Торговля невозможна во время войны"}
	if int(state.call("get_relation", from_id, to_id)) < -20:
		return {"ok": false, "reason": "Слишком враждебные отношения (< -20)"}
	var tr: Dictionary = GameData.get_trade_resource(resource_id)
	if tr.is_empty():
		return {"ok": false, "reason": "Неизвестный ресурс"}
	var countries: Dictionary = state.get("countries")
	var from_c: Dictionary = countries.get(from_id, {})
	var stock: Dictionary = from_c.get("trade_stock", {})
	if int(stock.get(resource_id, 0)) < amount:
		return {"ok": false, "reason": "Недостаточно запаса товара на складе (нужно %d)" % amount}

	var deals: Array = state.get("trade_deals")
	for d_var in deals:
		var d: Dictionary = d_var
		if str(d.get("from", "")) == from_id and str(d.get("to", "")) == to_id and str(d.get("resource_id", "")) == resource_id:
			return {"ok": false, "reason": "Такая торговая сделка уже действует"}

	var base_p: float = float(tr.get("base_price", 12))
	var price_per_turn: int = maxi(4, int(round(base_p * float(amount) * 0.45)))
	var deal_id: String = "deal_%s_%s_%s_%d" % [from_id, to_id, resource_id, int(state.get("current_turn"))]
	deals.append({
		"id": deal_id,
		"from": from_id,
		"to": to_id,
		"resource_id": resource_id,
		"amount": amount,
		"price_per_turn": price_per_turn,
		"turns_left": 15,
	})
	stock[resource_id] = int(stock.get(resource_id, 0)) - amount
	from_c["trade_stock"] = stock

	var fname: String = str(GameData.get_province(from_id).get("country_name", from_id))
	var tname: String = str(GameData.get_province(to_id).get("country_name", to_id))
	if from_id == str(state.get("player_country_id")) or to_id == str(state.get("player_country_id")):
		state.call("_push_turn_event", "trade", "Торговый договор: %s → %s (%s, +%d казны/ход)" % [fname, tname, str(tr.get("name", resource_id)), price_per_turn])
	state.emit_signal("country_updated", from_id)
	return {"ok": true, "price_per_turn": price_per_turn}


static func cancel_trade_deal(deal_id: String, state: Node) -> bool:
	var deals: Array = state.get("trade_deals")
	for i in range(deals.size()):
		if str((deals[i] as Dictionary).get("id", "")) == deal_id:
			deals.remove_at(i)
			state.emit_signal("country_updated", str(state.get("player_country_id")))
			return true
	return false


static func evaluate_victory_defeat(state: Node) -> void:
	if not bool(state.get("is_game_active")):
		return
	var player_id: String = str(state.get("player_country_id"))
	if player_id.is_empty():
		return

	var vc: Dictionary = GameData.config.get("victory_conditions", {})
	var dc: Dictionary = GameData.config.get("defeat_conditions", {})
	var total_provs: int = maxi(1, GameData.provinces.size())
	var countries: Dictionary = state.get("countries")
	var player_c: Dictionary = countries.get(player_id, {})

	# Check Defeat conditions first
	var owned_provs: Array = state.call("get_owned_provinces", player_id)
	var owned_subs: Array = ModifierEngine.get_owned_subprovinces(player_id, state)
	if bool(dc.get("all_provinces_lost", true)) and owned_provs.is_empty() and owned_subs.is_empty():
		state.set("is_game_active", false)
		state.emit_signal("game_ended", "defeat", {"reason": "Вы потеряли все свои провинции и земли в Элладе."})
		return

	if bool(dc.get("player_vassalized", true)) and not str(player_c.get("vassal_of", "")).is_empty():
		var overlord: String = str(GameData.get_province(str(player_c["vassal_of"])).get("country_name", player_c["vassal_of"]))
		state.set("is_game_active", false)
		state.emit_signal("game_ended", "defeat", {"reason": "Ваша держава стала вассалом %s." % overlord})
		return

	var shares: Dictionary = ModifierEngine.compute_market_shares(state)
	var enemy_monopoly: float = float(dc.get("enemy_trade_monopoly_min_share", 0.90))
	for cid_var in shares.keys():
		var cid: String = str(cid_var)
		if cid != player_id and float(shares[cid]) >= enemy_monopoly:
			var ename: String = str(GameData.get_province(cid).get("country_name", cid))
			state.set("is_game_active", false)
			state.emit_signal("game_ended", "defeat", {"reason": "%s захватил торговую монополию Эллады (%.0f%% рынка)." % [ename, float(shares[cid]) * 100.0]})
			return

	# Check Victory conditions
	var conquer_req: int = int(vc.get("conquer_all_provinces", total_provs))
	if owned_provs.size() >= conquer_req:
		state.set("is_game_active", false)
		state.emit_signal("game_ended", "victory", {"reason": "Военная победа! Вы завоевали все %d провинций Эллады." % total_provs})
		return

	var vassals: Array = player_c.get("vassals", [])
	var control_req: int = int(vc.get("control_all_provinces", total_provs))
	if owned_provs.size() + vassals.size() >= control_req:
		state.set("is_game_active", false)
		state.emit_signal("game_ended", "victory", {"reason": "Гегемония! Вся Эллада под вашим прямым или вассальным контролем."})
		return

	var allied_req: int = int(vc.get("allied_countries_required", total_provs - 1))
	var allies: Array = player_c.get("allies", [])
	# Count living non-player countries; victory if allied with all living rivals (or >= allied_req)
	var living_rivals: int = 0
	for cid_var in countries.keys():
		var cid: String = str(cid_var)
		if cid != player_id and not ModifierEngine.get_owned_subprovinces(cid, state).is_empty():
			living_rivals += 1
	if allies.size() >= mini(allied_req, living_rivals) and living_rivals > 0 and allies.size() >= 6:
		if allies.size() >= living_rivals:
			state.set("is_game_active", false)
			state.emit_signal("game_ended", "victory", {"reason": "Дипломатическая победа! Все державы Эллады объединены союзом с вами."})
			return

	var mono_req: float = float(vc.get("trade_monopoly_min_share", 0.90))
	if float(shares.get(player_id, 0.0)) >= mono_req:
		state.set("is_game_active", false)
		state.emit_signal("game_ended", "victory", {"reason": "Торговая монополия! Вы контролируете %.0f%% торговли Эллады." % (float(shares.get(player_id, 0.0)) * 100.0)})
		return
