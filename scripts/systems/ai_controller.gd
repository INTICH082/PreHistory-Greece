class_name AIController
extends RefCounted

## Turn-by-turn AI for the 14 non-player Hellenic states: research, construction, trade, diplomacy, and armies.


static func process_ai_turn(country_id: String, state: Node) -> void:
	var countries: Dictionary = state.get("countries")
	var country: Dictionary = countries.get(country_id, {})
	if country.is_empty():
		return
	var owned_subs: Array[String] = ModifierEngine.get_owned_subprovinces(country_id, state)
	if owned_subs.is_empty():
		return

	_ai_pick_research(country_id, country, state)
	_ai_build_in_cities(country_id, state)
	_ai_manage_politics(country_id, country, state)
	_ai_manage_trade(country_id, country, state)
	_ai_manage_diplomacy(country_id, country, state)
	_ai_manage_armies(country_id, country, owned_subs, state)


static func _ai_pick_research(country_id: String, country: Dictionary, state: Node) -> void:
	if not str(country.get("current_tech_id", "")).is_empty():
		return
	var candidates: Array[Dictionary] = []
	for branch_var in GameData.tech_branches.values():
		var branch: Dictionary = branch_var
		for t_var in branch.get("technologies", []):
			var t: Dictionary = t_var
			var tid: String = str(t.get("id", ""))
			var chk: Dictionary = state.call("can_research_tech", country_id, tid)
			if bool(chk.get("ok", false)):
				candidates.append(t)
	if candidates.is_empty():
		return
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return GameData.get_tech_cost(a) < GameData.get_tech_cost(b)
	)
	var pick_idx: int = mini(candidates.size() - 1, randi() % mini(3, candidates.size()))
	state.call("set_research_tech", country_id, str(candidates[pick_idx]["id"]))


static func _ai_build_in_cities(country_id: String, state: Node) -> void:
	var cities: Array[Dictionary] = ModifierEngine.get_owned_cities(country_id, state)
	if cities.is_empty():
		return
	var queue: Dictionary = state.get("city_construction_queue")
	var priority := ["farm", "workshop", "market", "mine", "lumber_mill", "barracks", "fortifications", "harbor", "academy", "temple", "granary", "council_hall"]
	for c in cities:
		var cid: String = str(c["id"])
		if not (queue.get(cid, {}) as Dictionary).is_empty():
			continue
		for bid in priority:
			var chk: Dictionary = state.call("can_build_in_city", country_id, cid, bid)
			if bool(chk.get("ok", false)):
				state.call("start_construction_in_city", country_id, cid, bid)
				return
		# Fallback to any available building
		for b_var in GameData.buildings:
			var bid: String = str((b_var as Dictionary)["id"])
			var chk: Dictionary = state.call("can_build_in_city", country_id, cid, bid)
			if bool(chk.get("ok", false)):
				state.call("start_construction_in_city", country_id, cid, bid)
				return


static func _ai_manage_politics(country_id: String, country: Dictionary, state: Node) -> void:
	var res: Dictionary = country.get("resources", {})
	if float(res.get("influence", 0.0)) < 55.0:
		return
	# Consider upgrading government if unlocked
	for g_id in ["democracy", "federation", "oligarchy"]:
		var chk: Dictionary = state.call("can_change_government", country_id, g_id)
		if bool(chk.get("ok", false)) and randi() % 5 == 0:
			state.call("change_government", country_id, g_id)
			return
	# Consider switching military law if at war
	var at_war_any: bool = false
	for w_var in state.get("active_wars"):
		var w: Dictionary = w_var
		if str(w.get("attacker", "")) == country_id or str(w.get("defender", "")) == country_id:
			at_war_any = true
			break
	var laws: Dictionary = country.get("laws", {})
	if at_war_any and str(laws.get("military_service", "")) == "citizen_militia":
		state.call("change_law", country_id, "military_service", "professional_army")


static func _ai_manage_trade(country_id: String, country: Dictionary, state: Node) -> void:
	var deals: Array = state.get("trade_deals")
	var my_exports: int = 0
	for d_var in deals:
		if str((d_var as Dictionary).get("from", "")) == country_id:
			my_exports += 1
	if my_exports >= 2:
		return

	var stock: Dictionary = country.get("trade_stock", {})
	var best_res: String = ""
	var best_amt: int = 3
	for rid_var in stock.keys():
		var amt: int = int(stock[rid_var])
		if amt >= best_amt:
			best_amt = amt
			best_res = str(rid_var)
	if best_res.is_empty():
		return

	var countries: Dictionary = state.get("countries")
	for other_var in countries.keys():
		var oid: String = str(other_var)
		if oid == country_id or ModifierEngine.get_owned_subprovinces(oid, state).is_empty():
			continue
		if not bool(state.call("are_at_war", country_id, oid)) and int(state.call("get_relation", country_id, oid)) >= 0:
			var dres: Dictionary = DiplomacyWarSystem.create_trade_deal(country_id, oid, best_res, 2, state)
			if bool(dres.get("ok", false)):
				return


static func _ai_manage_diplomacy(country_id: String, country: Dictionary, state: Node) -> void:
	var turn: int = int(state.get("current_turn"))
	var player_id: String = str(state.get("player_country_id"))
	var countries: Dictionary = state.get("countries")

	# Check existing wars for AI-vs-AI peace
	var wars: Array = (state.get("active_wars") as Array).duplicate()
	for w_var in wars:
		var w: Dictionary = w_var
		var atk: String = str(w.get("attacker", ""))
		var def: String = str(w.get("defender", ""))
		if atk != country_id and def != country_id:
			continue
		var enemy: String = def if atk == country_id else atk
		if enemy == player_id:
			continue
		var score: int = DiplomacyWarSystem.get_war_score_for(country_id, enemy, state)
		if score >= 100:
			DiplomacyWarSystem.conclude_peace(country_id, enemy, "annex", state)
		elif score >= 85 and randi() % 2 == 0:
			DiplomacyWarSystem.conclude_peace(country_id, enemy, "vassalize", state)
		elif score >= 70 and randi() % 3 == 0:
			DiplomacyWarSystem.conclude_peace(country_id, enemy, "reparations", state)

	# Avoid AI wars during early turns (keeps early gameplay & tests calm)
	if turn < 8:
		return

	# Count own active wars
	var war_cnt: int = 0
	for w_var in state.get("active_wars"):
		var w: Dictionary = w_var
		if str(w.get("attacker", "")) == country_id or str(w.get("defender", "")) == country_id:
			war_cnt += 1
	if war_cnt > 0:
		return

	var res: Dictionary = country.get("resources", {})
	var inf: float = float(res.get("influence", 0.0))
	var prov: Dictionary = GameData.get_province(country_id)
	var neighbors: Array = prov.get("neighbors", [])

	# Try alliance with friendly neighbor
	if inf >= 30.0 and (country.get("allies", []) as Array).size() < 2:
		for n_var in neighbors:
			var nid: String = str(n_var)
			if not countries.has(nid) or ModifierEngine.get_owned_subprovinces(nid, state).is_empty():
				continue
			if not bool(state.call("are_allied", country_id, nid)) and int(state.call("get_relation", country_id, nid)) >= 25:
				if randi() % 4 == 0:
					state.call("toggle_alliance", country_id, nid)
					return

	# Occasionally declare war on a weaker hated neighbor
	if str(country.get("vassal_of", "")).is_empty() and randi() % 12 == 0:
		var my_str: int = _get_total_army_strength(country_id, state)
		for n_var in neighbors:
			var nid: String = str(n_var)
			if ModifierEngine.get_owned_subprovinces(nid, state).is_empty():
				continue
			if bool(state.call("are_allied", country_id, nid)) or bool(state.call("are_at_war", country_id, nid)):
				continue
			if int(state.call("get_relation", country_id, nid)) <= -25:
				var their_str: int = _get_total_army_strength(nid, state)
				if my_str >= int(float(their_str) * 1.25) and my_str >= 800:
					state.call("declare_war", country_id, nid)
					return


static func _ai_manage_armies(country_id: String, country: Dictionary, owned_subs: Array[String], state: Node) -> void:
	var pop: Dictionary = country.get("population", {})
	var citizens: int = int(pop.get("citizens", 20000))
	var target_str: int = clampi(int(float(citizens) * 0.075), 1000, 4500)
	var cur_str: int = _get_total_army_strength(country_id, state)
	var res: Dictionary = country.get("resources", {})

	if cur_str < target_str and float(res.get("treasury", 0.0)) >= 220.0 and float(res.get("food", 0.0)) >= 80.0:
		var spawn_sub: String = owned_subs[0]
		for sid in owned_subs:
			if bool(GameData.get_subprovince(sid).get("is_capital", false)):
				spawn_sub = sid
				break
		state.call("recruit_army", country_id, spawn_sub)

	var road_net: RoadNetwork = state.call("get_road_network") as RoadNetwork
	if road_net == null:
		return

	var enemies: Array[String] = []
	for w_var in state.get("active_wars"):
		var w: Dictionary = w_var
		var atk: String = str(w.get("attacker", ""))
		var def: String = str(w.get("defender", ""))
		if atk == country_id:
			enemies.append(def)
		elif def == country_id:
			enemies.append(atk)

	var my_armies: Array = state.call("get_country_armies", country_id)
	if my_armies.is_empty():
		return

	if enemies.is_empty():
		# Peace: recall armies standing abroad
		var home_sub: String = owned_subs[0]
		for a_var in my_armies:
			var a: Dictionary = a_var
			var cur_sub: String = str(a.get("subprovince_id", ""))
			if str(state.call("get_subprovince_owner", cur_sub)) != country_id and (a.get("route_nodes", []) as Array).is_empty():
				state.call("order_army_move", str(a["id"]), home_sub, road_net)
		return

	# War: gather enemy subprovince targets
	var targets: Array[String] = []
	for eid in enemies:
		for esub in ModifierEngine.get_owned_subprovinces(eid, state):
			targets.append(esub)
	# Also defend own besieged subprovinces
	var capture_prog: Dictionary = state.get("mini_province_capture_progress")
	for sid in owned_subs:
		if capture_prog.has(sid):
			targets.insert(0, sid)
	if targets.is_empty():
		return

	for a_var in my_armies:
		var a: Dictionary = a_var
		if int(a.get("moves_left", 0)) <= 0:
			continue
		if not (a.get("route_nodes", []) as Array).is_empty():
			continue
		var from_sub: String = str(a.get("subprovince_id", ""))
		var best_target: String = ""
		var best_cost: float = 1e9
		for t_sub in targets:
			if t_sub == from_sub:
				best_target = ""
				break
			var p: Dictionary = road_net.find_shortest_path(from_sub, t_sub)
			if bool(p.get("ok", false)):
				var c: float = float(p.get("total_cost", 1e9))
				if c < best_cost:
					best_cost = c
					best_target = t_sub
		if not best_target.is_empty():
			state.call("order_army_move", str(a["id"]), best_target, road_net)


static func _get_total_army_strength(country_id: String, state: Node) -> int:
	var total: int = 0
	for a_var in state.call("get_country_armies", country_id):
		total += int((a_var as Dictionary).get("strength", 0))
	return total
