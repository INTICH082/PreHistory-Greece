extends Node

## Глобальное состояние текущей игровой партии.

const RoadNetworkType = preload("res://scripts/world/road_network.gd")

signal turn_changed(turn: int, year: int)
signal city_updated(city_id: String)
signal country_updated(country_id: String)
signal mini_province_captured(sub_id: String, old_owner: String, new_owner: String)
signal armies_updated()
signal fog_updated()
signal game_ended(result_type: String, details: Dictionary)

var current_turn: int = 1
var current_year: int = -800
var player_country_id: String = ""
var is_game_active: bool = false

## Словарь состояний всех 15 стран: country_id -> Dictionary
var countries: Dictionary = {}
## Владение провинциями: province_id -> owner_country_id
var province_owners: Dictionary = {}
## Владение мини-провинциями: subprovince_id -> owner_country_id
var mini_province_owners: Dictionary = {}
## Прогресс захвата мини-провинций: subprovince_id -> { "attacker_id": String, "turns": int, "required": int }
var mini_province_capture_progress: Dictionary = {}
## Войска (Total War-модели армий с разделением): army_id -> Dictionary
var armies: Dictionary = {}
var _next_army_seq: int = 1
## Постройки в городах: city_id -> { building_id -> level }
var city_buildings: Dictionary = {}
## Очередь строительства в городах: city_id -> { "building_id": String, "target_level": int, "turns_left": int }
var city_construction_queue: Dictionary = {}
## Агрегат построек по провинциям (для совместимости): province_id -> { building_id -> max_level }
var province_buildings: Dictionary = {}
## Активные войны: Array of Dictionary
var active_wars: Array = []
## Исследованные провинции (туман войны): country_id -> Array[String]
var explored_provinces: Dictionary = {}


func start_new_game(chosen_country_id: String) -> void:
	var timeline: Dictionary = GameData.config.get("timeline", {})
	current_turn = 1
	current_year = int(timeline.get("start_year", -800))
	player_country_id = chosen_country_id
	is_game_active = true
	countries.clear()
	province_owners.clear()
	mini_province_owners.clear()
	mini_province_capture_progress.clear()
	armies.clear()
	_next_army_seq = 1
	city_buildings.clear()
	city_construction_queue.clear()
	province_buildings.clear()
	active_wars.clear()
	explored_provinces.clear()

	for prov_var in GameData.provinces:
		var prov: Dictionary = prov_var
		var cid: String = str(prov["id"])
		province_owners[cid] = cid
		province_buildings[cid] = {}
		countries[cid] = _create_initial_country_state(prov)
		var exp_list: Array[String] = [cid]
		for n_var in prov.get("neighbors", []):
			var nid: String = str(n_var)
			if not exp_list.has(nid):
				exp_list.append(nid)
		explored_provinces[cid] = exp_list

	for sub_var in GameData.subprovinces:
		var sub: Dictionary = sub_var
		var sid: String = str(sub.get("id", ""))
		var parent_pid: String = str(sub.get("parent_province_id", ""))
		if not sid.is_empty():
			mini_province_owners[sid] = parent_pid

	_init_starting_diplomacy()
	_init_starting_armies()

	for city_var in GameData.cities:
		var city: Dictionary = city_var
		var city_id: String = str(city["id"])
		city_buildings[city_id] = {}
		city_construction_queue[city_id] = {}

	armies_updated.emit()
	turn_changed.emit(current_turn, current_year)


func _init_starting_diplomacy() -> void:
	# Исторические стартовые симпатии и соперничества для карты Отношений
	_set_symmetric_relation("attica", "ionia", 40)
	_set_symmetric_relation("attica", "sparta", -25)
	_set_symmetric_relation("attica", "boeotia", -20)
	_set_symmetric_relation("attica", "corinthia", -15)
	_set_symmetric_relation("sparta", "laconia", 45)
	_set_symmetric_relation("sparta", "corinthia", 30)
	_set_symmetric_relation("sparta", "messenia", -45)
	_set_symmetric_relation("sparta", "argolis", -30)
	_set_symmetric_relation("macedonia", "chalcidice_thrace", -20)
	_set_symmetric_relation("macedonia", "thessaly", 20)
	_set_symmetric_relation("ionia", "rhodes", 30)
	_set_symmetric_relation("crete", "rhodes", 25)
	_set_symmetric_relation("phocis", "corinthia", 25)

	# Несколько стартовых политических отличий форм правления для карты Правления
	if countries.has("sparta"):
		countries["sparta"]["government"] = "oligarchy"
	if countries.has("corinthia"):
		countries["corinthia"]["government"] = "oligarchy"
	if countries.has("ionia"):
		countries["ionia"]["government"] = "democracy"
	if countries.has("phocis"):
		countries["phocis"]["government"] = "federation"


func _set_symmetric_relation(a: String, b: String, value: int) -> void:
	if not countries.has(a) or not countries.has(b):
		return
	var ca: Dictionary = countries[a]
	var cb: Dictionary = countries[b]
	var ra: Dictionary = ca.get("relations", {})
	var rb: Dictionary = cb.get("relations", {})
	ra[b] = value
	rb[a] = value
	ca["relations"] = ra
	cb["relations"] = rb


func _create_initial_country_state(prov: Dictionary) -> Dictionary:
	var pop: Dictionary = prov.get("starting_population", {})
	var initial_trade_stock: Dictionary = {}
	for res_var in GameData.trade_resources:
		var res: Dictionary = res_var
		initial_trade_stock[str(res["id"])] = 0

	return {
		"id": prov["id"],
		"name": prov["country_name"],
		"capital": prov["capital"],
		"is_player": prov["id"] == player_country_id,
		"vassal_of": "",
		"vassals": [],
		"allies": [],
		"government": "monarchy",
		"laws": {
			"taxation": "balanced_taxes",
			"military_service": "citizen_militia",
			"citizenship_assimilation": "closed_polis",
			"trade_policy": "protectionism",
			"labor_land": "agrarian_focus",
			"judiciary": "strict_order"
		},
		"resources": {
			"food": 420,
			"treasury": 550,
			"production": 160,
			"knowledge": 15,
			"influence": 40
		},
		"trade_stock": initial_trade_stock,
		"population": {
			"citizens": int(pop.get("citizens", 20000)),
			"senators": int(pop.get("senators", 180)),
			"slaves_foreigners": int(pop.get("slaves_foreigners", 5000))
		},
		"researched_techs": [],
		"current_tech_id": "",
		"current_tech_progress": 0,
		"relations": {}
	}


func end_player_turn() -> void:
	if not is_game_active:
		return

	# Ход 14 ИИ-противников
	for cid_var in countries.keys():
		var cid: String = str(cid_var)
		if cid != player_country_id:
			_process_ai_turn(cid)

	_apply_turn_economy()
	_advance_city_constructions()
	_advance_army_marches_and_captures()

	var timeline: Dictionary = GameData.config.get("timeline", {})
	var max_turns: int = int(timeline.get("total_turns", 200))
	var years_per_turn: int = int(timeline.get("years_per_turn", 2))

	if current_turn >= max_turns:
		is_game_active = false
		game_ended.emit("neutral", {"reason": "Прожиты все 400 лет (200 ходов) до 400 г. до н.э."})
		return

	current_turn += 1
	current_year += years_per_turn
	turn_changed.emit(current_turn, current_year)


func _advance_city_constructions() -> void:
	for city_id_var in city_construction_queue.keys():
		var city_id: String = str(city_id_var)
		var q: Dictionary = city_construction_queue.get(city_id, {})
		if q.is_empty():
			continue
		var turns_left: int = int(q.get("turns_left", 1)) - 1
		if turns_left <= 0:
			var bld_id: String = str(q.get("building_id", ""))
			var target_lvl: int = int(q.get("target_level", 1))
			var bmap: Dictionary = city_buildings.get(city_id, {})
			bmap[bld_id] = target_lvl
			city_buildings[city_id] = bmap
			city_construction_queue[city_id] = {}
			_sync_province_building_aggregate(city_id, bld_id, target_lvl)
			city_updated.emit(city_id)
		else:
			q["turns_left"] = turns_left
			city_construction_queue[city_id] = q
			city_updated.emit(city_id)


func _sync_province_building_aggregate(city_id: String, bld_id: String, level: int) -> void:
	var city: Dictionary = GameData.get_city(city_id)
	var pid: String = str(city.get("province_id", ""))
	if pid.is_empty():
		return
	var pmap: Dictionary = province_buildings.get(pid, {})
	pmap[bld_id] = maxi(int(pmap.get(bld_id, 0)), level)
	province_buildings[pid] = pmap


func _process_ai_turn(_country_id: String) -> void:
	# Заглушка для логики ИИ (экономика, исследования, политика, дипломатия, война)
	pass


func format_year(year: int) -> String:
	if year < 0:
		return "%d г. до н.э." % abs(year)
	return "%d г. н.э." % year


func get_city_building_level(city_id: String, building_id: String) -> int:
	var bmap: Dictionary = city_buildings.get(city_id, {})
	return int(bmap.get(building_id, 0))


func get_city_max_slots(city_id: String) -> int:
	var city: Dictionary = GameData.get_city(city_id)
	return int(city.get("slots", 3))


func get_city_used_slots(city_id: String) -> int:
	var bmap: Dictionary = city_buildings.get(city_id, {})
	var count: int = 0
	for k_var in bmap.keys():
		if int(bmap[k_var]) > 0:
			count += 1
	var q: Dictionary = city_construction_queue.get(city_id, {})
	if not q.is_empty():
		var q_bld: String = str(q.get("building_id", ""))
		if int(bmap.get(q_bld, 0)) == 0:
			count += 1
	return count


func get_city_free_slots(city_id: String) -> int:
	return maxi(0, get_city_max_slots(city_id) - get_city_used_slots(city_id))


func can_build_in_city(country_id: String, city_id: String, building_id: String) -> Dictionary:
	var city: Dictionary = GameData.get_city(city_id)
	if city.is_empty():
		return {"ok": false, "reason": "Неизвестный город"}

	var province_id: String = str(city.get("province_id", ""))
	if str(province_owners.get(province_id, "")) != country_id:
		return {"ok": false, "reason": "Город принадлежит другой державе"}

	var bld: Dictionary = GameData.get_building(building_id)
	if bld.is_empty():
		return {"ok": false, "reason": "Неизвестный тип постройки"}

	var queue: Dictionary = city_construction_queue.get(city_id, {})
	if not queue.is_empty():
		return {"ok": false, "reason": "В городе уже идёт строительство"}

	var current_level: int = get_city_building_level(city_id, building_id)
	var max_level: int = int(bld.get("max_level", 3))
	if current_level >= max_level:
		return {"ok": false, "reason": "Достигнут максимальный уровень (3)"}

	if current_level == 0 and get_city_free_slots(city_id) <= 0:
		return {"ok": false, "reason": "Нет свободных слотов в городе"}

	var country: Dictionary = countries.get(country_id, {})
	var req_tech: Variant = bld.get("required_tech", null)
	if req_tech != null and str(req_tech) != "":
		var researched: Array = country.get("researched_techs", [])
		if not researched.has(str(req_tech)):
			var tech_data: Dictionary = GameData.get_technology(str(req_tech))
			var tech_name: String = str(tech_data.get("name", str(req_tech)))
			return {"ok": false, "reason": "Требуется технология: %s" % tech_name}

	if bool(bld.get("requires_coastal", false)) and not bool(city.get("is_coastal", false)):
		return {"ok": false, "reason": "Доступно только в прибрежном городе"}

	var prov: Dictionary = GameData.get_province(province_id)
	var req_deposits: Array = bld.get("requires_deposits", [])
	if not req_deposits.is_empty():
		var deposits: Dictionary = prov.get("trade_resource_deposits", {})
		var has_deposit: bool = false
		for dep_var in req_deposits:
			if int(deposits.get(dep_var, 0)) > 0:
				has_deposit = true
				break
		if not has_deposit:
			return {"ok": false, "reason": "В провинции нет нужных месторождений"}

	var levels: Array = bld.get("levels", [])
	if current_level >= levels.size():
		return {"ok": false, "reason": "Нет данных уровня"}

	var next_lvl: Dictionary = levels[current_level]
	var res: Dictionary = country.get("resources", {})
	if float(res.get("treasury", 0)) < float(next_lvl.get("cost_treasury", 0)):
		return {"ok": false, "reason": "Недостаточно Казны"}
	if float(res.get("production", 0)) < float(next_lvl.get("cost_production", 0)):
		return {"ok": false, "reason": "Недостаточно Производства"}

	return {"ok": true, "next_level": current_level + 1, "level_data": next_lvl}


func start_construction_in_city(country_id: String, city_id: String, building_id: String) -> Dictionary:
	var check: Dictionary = can_build_in_city(country_id, city_id, building_id)
	if not bool(check.get("ok", false)):
		return check

	var next_lvl: Dictionary = check["level_data"]
	var target_level: int = int(check["next_level"])
	var country: Dictionary = countries[country_id]
	var res: Dictionary = country["resources"]
	res["treasury"] = float(res.get("treasury", 0)) - float(next_lvl.get("cost_treasury", 0))
	res["production"] = float(res.get("production", 0)) - float(next_lvl.get("cost_production", 0))

	var build_turns: int = maxi(1, int(next_lvl.get("build_turns", 1)))
	city_construction_queue[city_id] = {
		"building_id": building_id,
		"target_level": target_level,
		"turns_left": build_turns
	}
	city_updated.emit(city_id)
	return {"ok": true, "target_level": target_level, "turns_left": build_turns}


func get_building_level(province_id: String, building_id: String) -> int:
	var prov_bld: Dictionary = province_buildings.get(province_id, {})
	return int(prov_bld.get(building_id, 0))


func can_build_in_province(country_id: String, province_id: String, building_id: String) -> Dictionary:
	var prov_cities: Array = GameData.get_province_cities(province_id)
	for c_var in prov_cities:
		var c: Dictionary = c_var
		var res: Dictionary = can_build_in_city(country_id, str(c["id"]), building_id)
		if bool(res.get("ok", false)):
			res["city_id"] = str(c["id"])
			return res
	if not prov_cities.is_empty():
		var first_city: Dictionary = prov_cities[0]
		return can_build_in_city(country_id, str(first_city["id"]), building_id)
	return {"ok": false, "reason": "В провинции нет городов"}


func get_relation(country_a: String, country_b: String) -> int:
	if country_a == country_b:
		return 100
	var ca: Dictionary = countries.get(country_a, {})
	var rels: Dictionary = ca.get("relations", {})
	return int(rels.get(country_b, 0))


func are_allied(country_a: String, country_b: String) -> bool:
	var ca: Dictionary = countries.get(country_a, {})
	var allies: Array = ca.get("allies", [])
	return allies.has(country_b)


func are_at_war(country_a: String, country_b: String) -> bool:
	for w_var in active_wars:
		var w: Dictionary = w_var
		var atk: String = str(w.get("attacker", ""))
		var def: String = str(w.get("defender", ""))
		if (atk == country_a and def == country_b) or (atk == country_b and def == country_a):
			return true
	return false


func get_biome_modifiers(biome_id: String) -> Dictionary:
	var bio: Dictionary = GameData.get_biome(biome_id)
	return bio.get("effects", {})


func get_province_military_score(province_id: String) -> float:
	var prov: Dictionary = GameData.get_province(province_id)
	var pop: Dictionary = prov.get("starting_population", {})
	var citizens: float = float(pop.get("citizens", 20000))
	var score: float = citizens / 10000.0
	for c_var in GameData.get_province_cities(province_id):
		var c: Dictionary = c_var
		var cid: String = str(c["id"])
		score += float(get_city_building_level(cid, "barracks")) * 0.45
		score += float(get_city_building_level(cid, "fortifications")) * 0.45
		score += float(get_city_building_level(cid, "armory")) * 0.35
	return score


func _apply_turn_economy() -> void:
	for cid_var in countries.keys():
		var cid: String = str(cid_var)
		var country: Dictionary = countries[cid]
		var inc: Dictionary = get_turn_income_preview(cid)
		var res: Dictionary = country.get("resources", {})
		res["food"] = maxf(0.0, float(res.get("food", 0)) + float(inc.get("food", 0)))
		res["treasury"] = maxf(0.0, float(res.get("treasury", 0)) + float(inc.get("treasury", 0)))
		res["production"] = maxf(0.0, float(res.get("production", 0)) + float(inc.get("production", 0)))
		res["knowledge"] = maxf(0.0, float(res.get("knowledge", 0)) + float(inc.get("knowledge", 0)))
		res["influence"] = maxf(0.0, float(res.get("influence", 0)) + float(inc.get("influence", 0)))
		country["resources"] = res

		var cur_tech: String = str(country.get("current_tech_id", ""))
		if not cur_tech.is_empty():
			var tech_data: Dictionary = GameData.get_technology(cur_tech)
			var req_cost: int = int(tech_data.get("cost_knowledge", 50))
			var prog: int = int(country.get("current_tech_progress", 0)) + maxi(1, int(round(float(inc.get("knowledge", 5)))))
			if prog >= req_cost:
				var researched: Array = country.get("researched_techs", [])
				if not researched.has(cur_tech):
					researched.append(cur_tech)
				country["researched_techs"] = researched
				country["current_tech_id"] = ""
				country["current_tech_progress"] = 0
			else:
				country["current_tech_progress"] = prog


func get_owned_provinces(country_id: String) -> Array[String]:
	var out: Array[String] = []
	for pid_var in province_owners.keys():
		var pid: String = str(pid_var)
		if str(province_owners[pid_var]) == country_id:
			out.append(pid)
	return out


func get_turn_income_preview(country_id: String) -> Dictionary:
	var country: Dictionary = countries.get(country_id, {})
	if country.is_empty():
		return {"food": 0, "treasury": 0, "production": 0, "knowledge": 0, "influence": 0}

	var pop: Dictionary = country.get("population", {})
	var citizens: float = float(pop.get("citizens", 20000))
	var senators: float = float(pop.get("senators", 180))

	var food: float = 18.0 + citizens * 0.0006
	var treasury: float = 24.0 + citizens * 0.0009
	var production: float = 12.0 + citizens * 0.0004
	var knowledge: float = 6.0 + senators * 0.04
	var influence: float = 5.0 + senators * 0.03

	for pid in get_owned_provinces(country_id):
		for c_var in GameData.get_province_cities(pid):
			var c: Dictionary = c_var
			var cid: String = str(c["id"])
			var bmap: Dictionary = city_buildings.get(cid, {})
			for bid_var in bmap.keys():
				var bid: String = str(bid_var)
				var lvl: int = int(bmap[bid_var])
				if lvl <= 0:
					continue
				var bld: Dictionary = GameData.get_building(bid)
				var levels: Array = bld.get("levels", [])
				if lvl - 1 < levels.size():
					var ldata: Dictionary = levels[lvl - 1]
					var fx: Dictionary = ldata.get("effects", {})
					food += float(fx.get("food_flat", 0))
					treasury += float(fx.get("treasury_flat", 0)) - float(ldata.get("upkeep_treasury", 0))
					production += float(fx.get("production_flat", 0))
					knowledge += float(fx.get("knowledge_flat", 0))
					influence += float(fx.get("influence_flat", 0))

	return {
		"food": int(round(food)),
		"treasury": int(round(treasury)),
		"production": int(round(production)),
		"knowledge": int(round(knowledge)),
		"influence": int(round(influence))
	}


func can_change_government(country_id: String, gov_id: String) -> Dictionary:
	var country: Dictionary = countries.get(country_id, {})
	var gov: Dictionary = GameData.get_government(gov_id)
	if country.is_empty() or gov.is_empty():
		return {"ok": false, "reason": "Неизвестная форма правления"}
	if str(country.get("government", "")) == gov_id:
		return {"ok": false, "reason": "Уже действует"}

	var cost: float = float(gov.get("influence_cost", 0))
	var res: Dictionary = country.get("resources", {})
	if float(res.get("influence", 0)) < cost:
		return {"ok": false, "reason": "Нужно %d Влияния" % int(cost)}

	var reqs: Dictionary = gov.get("requirements", {})
	if reqs.has("min_senators"):
		var sen: int = int(country.get("population", {}).get("senators", 0))
		if sen < int(reqs["min_senators"]):
			return {"ok": false, "reason": "Нужно %d сенаторов" % int(reqs["min_senators"])}
	if reqs.has("min_treasury"):
		if float(res.get("treasury", 0)) < float(reqs["min_treasury"]):
			return {"ok": false, "reason": "Нужно %d Казны" % int(reqs["min_treasury"])}
	if reqs.has("required_tech"):
		var rtech: String = str(reqs["required_tech"])
		var researched: Array = country.get("researched_techs", [])
		if not researched.has(rtech):
			var td: Dictionary = GameData.get_technology(rtech)
			return {"ok": false, "reason": "Технология: %s" % str(td.get("name", rtech))}
	return {"ok": true, "cost": int(cost)}


func change_government(country_id: String, gov_id: String) -> Dictionary:
	var check: Dictionary = can_change_government(country_id, gov_id)
	if not bool(check.get("ok", false)):
		return check
	var country: Dictionary = countries[country_id]
	var res: Dictionary = country["resources"]
	res["influence"] = float(res.get("influence", 0)) - float(check.get("cost", 0))
	country["government"] = gov_id
	country_updated.emit(country_id)
	return {"ok": true}


func change_law(country_id: String, law_id: String, option_id: String) -> Dictionary:
	var country: Dictionary = countries.get(country_id, {})
	var law: Dictionary = GameData.get_law(law_id)
	if country.is_empty() or law.is_empty():
		return {"ok": false, "reason": "Неизвестный закон"}
	var laws_map: Dictionary = country.get("laws", {})
	if str(laws_map.get(law_id, "")) == option_id:
		return {"ok": false, "reason": "Закон уже принят"}

	var chosen_opt: Dictionary = {}
	for opt_var in law.get("options", []):
		var opt: Dictionary = opt_var
		if str(opt.get("id", "")) == option_id:
			chosen_opt = opt
			break
	if chosen_opt.is_empty():
		return {"ok": false, "reason": "Неизвестный вариант закона"}

	var cost: float = float(chosen_opt.get("influence_cost", 15))
	var res: Dictionary = country["resources"]
	if float(res.get("influence", 0)) < cost:
		return {"ok": false, "reason": "Нужно %d Влияния" % int(cost)}

	res["influence"] = float(res.get("influence", 0)) - cost
	laws_map[law_id] = option_id
	country["laws"] = laws_map
	country_updated.emit(country_id)
	return {"ok": true}


func can_research_tech(country_id: String, tech_id: String) -> Dictionary:
	var country: Dictionary = countries.get(country_id, {})
	var tech: Dictionary = GameData.get_technology(tech_id)
	if country.is_empty() or tech.is_empty():
		return {"ok": false, "reason": "Неизвестная технология"}
	var researched: Array = country.get("researched_techs", [])
	if researched.has(tech_id):
		return {"ok": false, "reason": "Изучено"}
	if str(country.get("current_tech_id", "")) == tech_id:
		return {"ok": false, "reason": "Изучается"}
	var prereq: Variant = tech.get("prerequisite", null)
	if prereq != null and str(prereq) != "" and not researched.has(str(prereq)):
		var pt: Dictionary = GameData.get_technology(str(prereq))
		return {"ok": false, "reason": "Требуется: %s" % str(pt.get("name", prereq))}
	return {"ok": true}


func set_research_tech(country_id: String, tech_id: String) -> Dictionary:
	var check: Dictionary = can_research_tech(country_id, tech_id)
	if not bool(check.get("ok", false)):
		return check
	var country: Dictionary = countries[country_id]
	country["current_tech_id"] = tech_id
	country["current_tech_progress"] = 0
	country_updated.emit(country_id)
	return {"ok": true}


func improve_relations(from_id: String, to_id: String) -> Dictionary:
	var ca: Dictionary = countries.get(from_id, {})
	if ca.is_empty() or not countries.has(to_id):
		return {"ok": false, "reason": "Неизвестная держава"}
	var res: Dictionary = ca["resources"]
	if float(res.get("influence", 0)) < 10.0:
		return {"ok": false, "reason": "Нужно 10 Влияния"}
	res["influence"] = float(res.get("influence", 0)) - 10.0
	var cur: int = get_relation(from_id, to_id)
	_set_symmetric_relation(from_id, to_id, clampi(cur + 15, -100, 100))
	country_updated.emit(from_id)
	return {"ok": true}


func toggle_alliance(a_id: String, b_id: String) -> Dictionary:
	var ca: Dictionary = countries.get(a_id, {})
	var cb: Dictionary = countries.get(b_id, {})
	if ca.is_empty() or cb.is_empty():
		return {"ok": false, "reason": "Неизвестная держава"}
	var allies_a: Array = ca.get("allies", [])
	var allies_b: Array = cb.get("allies", [])
	if allies_a.has(b_id):
		allies_a.erase(b_id)
		allies_b.erase(a_id)
		ca["allies"] = allies_a
		cb["allies"] = allies_b
		country_updated.emit(a_id)
		return {"ok": true, "allied": false}
	if are_at_war(a_id, b_id):
		return {"ok": false, "reason": "Идёт война"}
	if get_relation(a_id, b_id) < 20:
		return {"ok": false, "reason": "Нужны отношения ≥ +20"}
	var res: Dictionary = ca["resources"]
	if float(res.get("influence", 0)) < 20.0:
		return {"ok": false, "reason": "Нужно 20 Влияния"}
	res["influence"] = float(res.get("influence", 0)) - 20.0
	allies_a.append(b_id)
	allies_b.append(a_id)
	ca["allies"] = allies_a
	cb["allies"] = allies_b
	country_updated.emit(a_id)
	return {"ok": true, "allied": true}


func declare_war(attacker_id: String, defender_id: String) -> Dictionary:
	if attacker_id == defender_id or are_at_war(attacker_id, defender_id):
		return {"ok": false, "reason": "Война уже идёт"}
	active_wars.append({"attacker": attacker_id, "defender": defender_id, "war_score": 0})
	_set_symmetric_relation(attacker_id, defender_id, -100)
	country_updated.emit(attacker_id)
	return {"ok": true}


func get_country_statistics(country_id: String) -> Dictionary:
	var country: Dictionary = countries.get(country_id, {})
	if country.is_empty():
		return {}
	var owned: Array[String] = get_owned_provinces(country_id)
	var city_count: int = 0
	var used_slots: int = 0
	var total_slots: int = 0
	var mil_score: float = 0.0
	for pid in owned:
		mil_score += get_province_military_score(pid)
		for c_var in GameData.get_province_cities(pid):
			var c: Dictionary = c_var
			var cid: String = str(c["id"])
			city_count += 1
			used_slots += get_city_used_slots(cid)
			total_slots += get_city_max_slots(cid)
	var pop: Dictionary = country.get("population", {})
	var res: Dictionary = country.get("resources", {})
	return {
		"id": country_id,
		"name": str(country.get("name", country_id)),
		"government": str(country.get("government", "monarchy")),
		"provinces": owned.size(),
		"cities": city_count,
		"used_slots": used_slots,
		"total_slots": total_slots,
		"citizens": int(pop.get("citizens", 0)),
		"senators": int(pop.get("senators", 0)),
		"slaves": int(pop.get("slaves_foreigners", 0)),
		"treasury": int(res.get("treasury", 0)),
		"military": mil_score,
		"techs": (country.get("researched_techs", []) as Array).size(),
		"allies": (country.get("allies", []) as Array).size(),
	}


func get_victory_progress(country_id: String) -> Dictionary:
	var owned: Array[String] = get_owned_provinces(country_id)
	var country: Dictionary = countries.get(country_id, {})
	var vassals: Array = country.get("vassals", [])
	var allies: Array = country.get("allies", [])
	var total_provs: int = maxi(1, GameData.provinces.size())
	var controlled: int = owned.size() + vassals.size()
	return {
		"military_current": owned.size(),
		"military_target": total_provs,
		"control_current": controlled,
		"control_target": total_provs,
		"diplomatic_current": allies.size(),
		"diplomatic_target": maxi(1, total_provs - 1),
		"economic_pct": 0.0
	}


func is_province_explored(country_id: String, province_id: String) -> bool:
	if str(province_owners.get(province_id, "")) == country_id:
		return true
	var exp: Array = explored_provinces.get(country_id, [])
	return exp.has(province_id)


func reveal_province(country_id: String, province_id: String) -> void:
	if province_id.is_empty():
		return
	var exp: Array = explored_provinces.get(country_id, [])
	if not exp.has(province_id):
		exp.append(province_id)
		explored_provinces[country_id] = exp
		if country_id == player_country_id:
			fog_updated.emit()


func reveal_around_province(country_id: String, province_id: String, radius_hops: int = 1) -> void:
	var exp: Array = explored_provinces.get(country_id, [])
	var changed: bool = false
	var frontier: Array[String] = [province_id]
	var visited: Array[String] = []
	for _hop in range(radius_hops + 1):
		var next_frontier: Array[String] = []
		for pid in frontier:
			if visited.has(pid):
				continue
			visited.append(pid)
			if not exp.has(pid):
				exp.append(pid)
				changed = true
			var prov: Dictionary = GameData.get_province(pid)
			for n_var in prov.get("neighbors", []):
				var nid: String = str(n_var)
				if not visited.has(nid):
					next_frontier.append(nid)
		frontier = next_frontier
	explored_provinces[country_id] = exp
	if changed and country_id == player_country_id:
		fog_updated.emit()


## Вызывается при перемещении армии в провинцию — автоматически снимает туман войны с цели и соседей.
func on_army_moved(country_id: String, to_province_id: String) -> void:
	reveal_around_province(country_id, to_province_id, 1)


func get_country_ranks(country_id: String) -> Dictionary:
	var all_stats: Array[Dictionary] = []
	for p_var in GameData.provinces:
		var p: Dictionary = p_var
		var st: Dictionary = get_country_statistics(str(p.get("id", "")))
		if not st.is_empty():
			all_stats.append(st)
	var out: Dictionary = {}
	for metric in ["provinces", "military", "treasury", "citizens", "techs", "cities"]:
		var sorted: Array[Dictionary] = all_stats.duplicate()
		sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return float(a.get(metric, 0)) > float(b.get(metric, 0))
		)
		var rank: int = 1
		for i in range(sorted.size()):
			if str(sorted[i].get("id", "")) == country_id:
				rank = i + 1
				break
		out[metric] = rank
	return out


func _init_starting_armies() -> void:
	for prov_var in GameData.provinces:
		var prov: Dictionary = prov_var
		var cid: String = str(prov.get("id", ""))
		var subs: Array = GameData.get_province_subprovinces(cid)
		var cap_sub: Dictionary = {}
		for s_var in subs:
			var s: Dictionary = s_var
			if bool(s.get("is_capital", false)):
				cap_sub = s
				break
		if cap_sub.is_empty() and not subs.is_empty():
			cap_sub = subs[0] as Dictionary
		if cap_sub.is_empty():
			continue
		var cap_name: String = str(cap_sub.get("name", cid))
		_spawn_army_internal(cid, str(cap_sub["id"]), 1000, "Войско (%s)" % cap_name, Vector2.ZERO)


func _spawn_army_internal(country_id: String, sub_id: String, strength: int, army_name: String, uv_offset: Vector2) -> Dictionary:
	var aid: String = "army_%d" % _next_army_seq
	_next_army_seq += 1
	var sub: Dictionary = GameData.get_subprovince(sub_id)
	var center_arr: Array = sub.get("center_uv", [0.5, 0.5])
	var base_uv: Vector2 = Vector2(float(center_arr[0]), float(center_arr[1])) + uv_offset
	var entry: Dictionary = {
		"id": aid,
		"country_id": country_id,
		"name": army_name,
		"subprovince_id": sub_id,
		"current_uv": [base_uv.x, base_uv.y],
		"strength": strength,
		"moves_left": 2,
		"max_moves": 2,
		"route_nodes": [],
	}
	armies[aid] = entry
	return entry


func get_subprovince_owner(sub_id: String) -> String:
	if mini_province_owners.has(sub_id):
		return str(mini_province_owners[sub_id])
	var sub: Dictionary = GameData.get_subprovince(sub_id)
	return str(sub.get("parent_province_id", ""))


func get_subprovince_capture_required(sub_id: String) -> int:
	var sub: Dictionary = GameData.get_subprovince(sub_id)
	if sub.is_empty():
		return 1
	return int(sub.get("capture_turns_required", 3 if bool(sub.get("is_capital", false)) else 1))


func get_subprovince_capture_state(sub_id: String) -> Dictionary:
	return mini_province_capture_progress.get(sub_id, {})


func get_country_armies(country_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for aid_var in armies.keys():
		var a: Dictionary = armies[aid_var]
		if str(a.get("country_id", "")) == country_id:
			out.append(a)
	return out


func get_armies_in_subprovince(sub_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for aid_var in armies.keys():
		var a: Dictionary = armies[aid_var]
		if str(a.get("subprovince_id", "")) == sub_id:
			out.append(a)
	return out


func recruit_army(country_id: String, sub_id: String) -> Dictionary:
	if get_subprovince_owner(sub_id) != country_id:
		return {"ok": false, "reason": "Можно нанимать только в своей мини-провинции"}
	var country: Dictionary = countries.get(country_id, {})
	if country.is_empty():
		return {"ok": false, "reason": "Неизвестная держава"}
	var res: Dictionary = country.get("resources", {})
	if float(res.get("treasury", 0)) < 120.0:
		return {"ok": false, "reason": "Нужно 120 Казны"}
	if float(res.get("food", 0)) < 40.0:
		return {"ok": false, "reason": "Нужно 40 Пищи"}
	res["treasury"] = float(res.get("treasury", 0)) - 120.0
	res["food"] = float(res.get("food", 0)) - 40.0

	var local_count: int = get_armies_in_subprovince(sub_id).size()
	var angle: float = float(local_count) * 2.1
	var offset: Vector2 = Vector2(cos(angle), sin(angle)) * (0.004 if local_count > 0 else 0.0)
	var sub: Dictionary = GameData.get_subprovince(sub_id)
	var created: Dictionary = _spawn_army_internal(country_id, sub_id, 500, "Отряд (%s)" % str(sub.get("name", sub_id)), offset)
	armies_updated.emit()
	country_updated.emit(country_id)
	return {"ok": true, "army": created}


func split_army(army_id: String, ratio: float = 0.5) -> Dictionary:
	if not armies.has(army_id):
		return {"ok": false, "reason": "Армия не найдена"}
	var army: Dictionary = armies[army_id]
	var total_str: int = int(army.get("strength", 0))
	if total_str < 200:
		return {"ok": false, "reason": "Слишком мало воинов для разделения (мин. 200)"}
	var split_str: int = clampi(int(round(float(total_str) * ratio)), 100, total_str - 100)
	army["strength"] = total_str - split_str
	var sub_id: String = str(army.get("subprovince_id", ""))
	var cid: String = str(army.get("country_id", ""))
	var local_count: int = get_armies_in_subprovince(sub_id).size()
	var angle: float = float(local_count) * 1.9 + 0.7
	var offset: Vector2 = Vector2(cos(angle), sin(angle)) * 0.0055
	var created: Dictionary = _spawn_army_internal(cid, sub_id, split_str, "Авангард (%s)" % str(GameData.get_subprovince(sub_id).get("name", sub_id)), offset)
	created["moves_left"] = int(army.get("moves_left", 0))
	armies_updated.emit()
	return {"ok": true, "original": army, "new_army": created}


func merge_armies(army_id_a: String, army_id_b: String) -> Dictionary:
	if army_id_a == army_id_b or not armies.has(army_id_a) or not armies.has(army_id_b):
		return {"ok": false, "reason": "Выберите две разные армии"}
	var a: Dictionary = armies[army_id_a]
	var b: Dictionary = armies[army_id_b]
	if str(a.get("country_id", "")) != str(b.get("country_id", "")):
		return {"ok": false, "reason": "Нельзя объединять армии разных держав"}
	if str(a.get("subprovince_id", "")) != str(b.get("subprovince_id", "")):
		return {"ok": false, "reason": "Армии должны находиться в одной мини-провинции"}
	a["strength"] = int(a.get("strength", 0)) + int(b.get("strength", 0))
	a["moves_left"] = mini(int(a.get("moves_left", 0)), int(b.get("moves_left", 0)))
	armies.erase(army_id_b)
	armies_updated.emit()
	return {"ok": true, "merged": a}


func order_army_move(army_id: String, target_sub_id: String, road_net: RoadNetworkType) -> Dictionary:
	if not armies.has(army_id):
		return {"ok": false, "reason": "Армия не найдена"}
	if road_net == null:
		return {"ok": false, "reason": "Дорожная сеть не загружена"}
	var army: Dictionary = armies[army_id]
	var cid: String = str(army.get("country_id", ""))
	var from_sub_id: String = str(army.get("subprovince_id", ""))
	if from_sub_id == target_sub_id:
		army["route_nodes"] = []
		armies_updated.emit()
		return {"ok": true, "arrived_sub_id": target_sub_id, "waypoints": [], "remaining": 0}

	var target_owner: String = get_subprovince_owner(target_sub_id)
	if not target_owner.is_empty() and target_owner != cid and not are_allied(cid, target_owner) and not are_at_war(cid, target_owner):
		var o_name: String = str(GameData.get_province(target_owner).get("country_name", target_owner))
		return {"ok": false, "reason": "Объявите войну державе %s для вторжения" % o_name}

	var path_res: Dictionary = road_net.find_shortest_path(from_sub_id, target_sub_id)
	if not bool(path_res.get("ok", false)):
		return {"ok": false, "reason": "Нет доступного пути по дорогам или морю"}

	var node_ids: Array = path_res.get("node_ids", [])
	var remaining_route: Array[String] = []
	for i in range(1, node_ids.size()):
		remaining_route.append(str(node_ids[i]))

	var moves_avail: int = int(army.get("moves_left", 0))
	var moved_pts: Array[Vector2] = []
	if moves_avail <= 0:
		army["route_nodes"] = remaining_route
		armies_updated.emit()
		return {"ok": true, "arrived_sub_id": from_sub_id, "waypoints": moved_pts, "remaining": remaining_route.size(), "queued": true}

	var steps: int = mini(moves_avail, remaining_route.size())
	var cur_id: String = from_sub_id
	for _s in range(steps):
		var nxt_id: String = remaining_route[0]
		remaining_route.remove_at(0)
		var seg: Array[Vector2] = road_net.get_edge_points(cur_id, nxt_id)
		for pt in seg:
			moved_pts.append(pt)
		cur_id = nxt_id

	army["moves_left"] = moves_avail - steps
	army["subprovince_id"] = cur_id
	army["route_nodes"] = remaining_route
	var dest_sub: Dictionary = GameData.get_subprovince(cur_id)
	var center_arr: Array = dest_sub.get("center_uv", [0.5, 0.5])
	var offset_idx: int = get_armies_in_subprovince(cur_id).size()
	var spread: Vector2 = Vector2(cos(float(offset_idx) * 2.1), sin(float(offset_idx) * 2.1)) * (0.004 if offset_idx > 1 else 0.0)
	army["current_uv"] = [float(center_arr[0]) + spread.x, float(center_arr[1]) + spread.y]

	var dest_parent_pid: String = str(dest_sub.get("parent_province_id", ""))
	if not dest_parent_pid.is_empty():
		on_army_moved(cid, dest_parent_pid)

	armies_updated.emit()
	return {
		"ok": true,
		"arrived_sub_id": cur_id,
		"waypoints": moved_pts,
		"remaining": remaining_route.size(),
		"total_cost": float(path_res.get("total_cost", 0.0)),
	}


func _advance_army_marches_and_captures() -> void:
	var road_net: RoadNetworkType = null
	if not GameData.road_network_data.is_empty():
		road_net = RoadNetworkType.new()
		road_net.configure(GameData.road_network_data)

	# Continue queued multi-turn marches first
	for aid_var in armies.keys():
		var aid: String = str(aid_var)
		var army: Dictionary = armies[aid]
		var route: Array = army.get("route_nodes", [])
		var cid: String = str(army.get("country_id", ""))
		if not route.is_empty() and road_net != null:
			var max_m: int = int(army.get("max_moves", 2))
			var steps: int = mini(max_m, route.size())
			var cur_id: String = str(army.get("subprovince_id", ""))
			for _s in range(steps):
				var nxt_id: String = str(route[0])
				route.remove_at(0)
				cur_id = nxt_id
			army["subprovince_id"] = cur_id
			army["route_nodes"] = route
			var dest_sub: Dictionary = GameData.get_subprovince(cur_id)
			var c_arr: Array = dest_sub.get("center_uv", [0.5, 0.5])
			army["current_uv"] = [float(c_arr[0]), float(c_arr[1])]
			var p_pid: String = str(dest_sub.get("parent_province_id", ""))
			if not p_pid.is_empty():
				on_army_moved(cid, p_pid)
		army["moves_left"] = int(army.get("max_moves", 2))

	_resolve_subprovince_battles_and_captures()
	armies_updated.emit()


func _resolve_subprovince_battles_and_captures() -> void:
	for sub_var in GameData.subprovinces:
		var sub: Dictionary = sub_var
		var sub_id: String = str(sub.get("id", ""))
		if sub_id.is_empty():
			continue
		var owner_id: String = get_subprovince_owner(sub_id)
		var local_armies: Array[Dictionary] = get_armies_in_subprovince(sub_id)
		if local_armies.is_empty():
			mini_province_capture_progress.erase(sub_id)
			continue

		var defenders: Array[Dictionary] = []
		var invaders: Array[Dictionary] = []
		for a in local_armies:
			var a_cid: String = str(a.get("country_id", ""))
			if a_cid == owner_id or are_allied(a_cid, owner_id):
				defenders.append(a)
			else:
				invaders.append(a)

		if not defenders.is_empty() and not invaders.is_empty():
			var biome_fx: Dictionary = get_biome_modifiers(str(sub.get("dominant_biome", "mediterranean_hills")))
			var att_mult: float = 1.0 + float(biome_fx.get("attacker_mod", 0.0))
			var def_mult: float = 1.0 + float(biome_fx.get("defender_mod", 0.0))
			var def_power: float = 0.0
			for d in defenders:
				def_power += float(d.get("strength", 0)) * def_mult
			var att_power: float = 0.0
			for inv in invaders:
				att_power += float(inv.get("strength", 0)) * att_mult
			if att_power > def_power:
				var loss_ratio: float = clampf(def_power / maxf(att_power, 1.0) * 0.65, 0.1, 0.85)
				for d in defenders:
					armies.erase(str(d["id"]))
				for inv in invaders:
					inv["strength"] = maxi(50, int(round(float(inv.get("strength", 0)) * (1.0 - loss_ratio))))
				defenders.clear()
			else:
				var loss_ratio: float = clampf(att_power / maxf(def_power, 1.0) * 0.65, 0.1, 0.85)
				for inv in invaders:
					armies.erase(str(inv["id"]))
				for d in defenders:
					d["strength"] = maxi(50, int(round(float(d.get("strength", 0)) * (1.0 - loss_ratio))))
				invaders.clear()

		if invaders.is_empty():
			mini_province_capture_progress.erase(sub_id)
			continue

		# 1 turn for normal mini-province, 3 turns for capital mini-province
		var attacker_id: String = str(invaders[0].get("country_id", ""))
		var required_turns: int = get_subprovince_capture_required(sub_id)
		var prog: Dictionary = mini_province_capture_progress.get(sub_id, {})
		var cur_turns: int = 0
		if str(prog.get("attacker_id", "")) == attacker_id:
			cur_turns = int(prog.get("turns", 0))
		cur_turns += 1

		if cur_turns >= required_turns:
			var old_owner: String = owner_id
			mini_province_owners[sub_id] = attacker_id
			mini_province_capture_progress.erase(sub_id)
			_sync_macro_province_ownership(str(sub.get("parent_province_id", "")), attacker_id)
			mini_province_captured.emit(sub_id, old_owner, attacker_id)
			country_updated.emit(attacker_id)
			if not old_owner.is_empty():
				country_updated.emit(old_owner)
		else:
			mini_province_capture_progress[sub_id] = {
				"attacker_id": attacker_id,
				"turns": cur_turns,
				"required": required_turns,
			}


func _sync_macro_province_ownership(parent_pid: String, candidate_owner: String) -> void:
	if parent_pid.is_empty():
		return
	var subs: Array = GameData.get_province_subprovinces(parent_pid)
	if subs.is_empty():
		return
	var counts: Dictionary = {}
	var cap_owner: String = ""
	for s_var in subs:
		var s: Dictionary = s_var
		var o: String = get_subprovince_owner(str(s["id"]))
		counts[o] = int(counts.get(o, 0)) + 1
		if bool(s.get("is_capital", false)):
			cap_owner = o
	var owned_cnt: int = int(counts.get(candidate_owner, 0))
	if owned_cnt == subs.size() or (cap_owner == candidate_owner and owned_cnt * 2 > subs.size()):
		province_owners[parent_pid] = candidate_owner
