extends Node

## Глобальное состояние текущей игровой партии.

const RoadNetworkType = preload("res://scripts/world/road_network.gd")

signal turn_changed(turn: int, year: int)
signal city_updated(city_id: String)
signal country_updated(country_id: String)
signal mini_province_captured(sub_id: String, old_owner: String, new_owner: String)
signal armies_updated()
signal generals_updated()
signal senate_updated(country_id: String)
signal fog_updated()
signal battle_resolved(report: Dictionary)
signal turn_events_updated(events: Array)
signal game_ended(result_type: String, details: Dictionary)

var current_turn: int = 1
var current_year: int = -800
var player_country_id: String = ""
var is_game_active: bool = false
var launch_constructor_mode: bool = false
var is_dirty_unsaved: bool = false
var autosave_enabled: bool = true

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
## Полководцы (стратеги/полемархи): general_id -> Dictionary
var generals: Dictionary = {}
var _next_general_seq: int = 1
## Постройки в городах: city_id -> { building_id -> level }
var city_buildings: Dictionary = {}
## Очередь строительства в городах: city_id -> { "building_id": String, "target_level": int, "turns_left": int }
var city_construction_queue: Dictionary = {}
## Агрегат построек по провинциям (для совместимости): province_id -> { building_id -> max_level }
var province_buildings: Dictionary = {}
## Активные войны: Array of Dictionary
var active_wars: Array = []
## Активные торговые сделки: Array of Dictionary
var trade_deals: Array = []
## Исследованные провинции (туман войны): country_id -> Array[String]
var explored_provinces: Dictionary = {}
## Исследованные мини-провинции (умный туман по расстоянию): country_id -> Array[String]
var explored_subprovinces: Dictionary = {}
## Журнал событий последнего хода, отчёты о битвах и действия ИИ за последний ход
var turn_events_log: Array = []
var battle_reports: Array = []
var ai_turn_actions: Array[Dictionary] = []

var _shared_road_network: RoadNetworkType


func get_road_network() -> RoadNetworkType:
	if _shared_road_network == null and not GameData.road_network_data.is_empty():
		_shared_road_network = RoadNetworkType.new()
		_shared_road_network.configure(GameData.road_network_data)
	return _shared_road_network


func start_new_game(chosen_country_id: String) -> void:
	var timeline: Dictionary = GameData.config.get("timeline", {})
	current_turn = 1
	current_year = int(timeline.get("start_year", -800))
	player_country_id = chosen_country_id
	is_game_active = true
	is_dirty_unsaved = false
	countries.clear()
	province_owners.clear()
	mini_province_owners.clear()
	mini_province_capture_progress.clear()
	armies.clear()
	_next_army_seq = 1
	generals.clear()
	_next_general_seq = 1
	city_buildings.clear()
	city_construction_queue.clear()
	province_buildings.clear()
	active_wars.clear()
	trade_deals.clear()
	explored_provinces.clear()
	explored_subprovinces.clear()
	turn_events_log.clear()
	battle_reports.clear()
	ai_turn_actions.clear()

	for prov_var in GameData.provinces:
		var prov: Dictionary = prov_var
		var cid: String = str(prov["id"])
		province_owners[cid] = cid
		province_buildings[cid] = {}
		countries[cid] = _create_initial_country_state(prov)
		# Only own territory is explored at start; distant neighbors remain hidden behind fog of war
		explored_provinces[cid] = [cid]
		explored_subprovinces[cid] = []

	for sub_var in GameData.subprovinces:
		var sub: Dictionary = sub_var
		var sid: String = str(sub.get("id", ""))
		var parent_pid: String = str(sub.get("parent_province_id", ""))
		if not sid.is_empty():
			mini_province_owners[sid] = parent_pid
			var exp_subs: Array = explored_subprovinces.get(parent_pid, [])
			if not exp_subs.has(sid):
				exp_subs.append(sid)
			explored_subprovinces[parent_pid] = exp_subs

	_init_starting_diplomacy()
	_init_starting_armies()

	for city_var in GameData.cities:
		var city: Dictionary = city_var
		var city_id: String = str(city["id"])
		city_buildings[city_id] = {}
		city_construction_queue[city_id] = {}

	_push_turn_event("info", "Начало кампании за %s (%s)." % [
		str(GameData.get_province(chosen_country_id).get("country_name", chosen_country_id)),
		format_year(current_year)
	])
	armies_updated.emit()
	fog_updated.emit()
	turn_changed.emit(current_turn, current_year)
	turn_events_updated.emit(turn_events_log)


func _init_starting_diplomacy() -> void:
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
		"reparations_to": "",
		"reparations_amount": 0,
		"reparations_turns": 0,
		"government": str(prov.get("starting_government", "monarchy")),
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
		"relations": {},
		"senate": _create_initial_senate_state(prov),
	}


func _create_initial_senate_state(prov: Dictionary) -> Dictionary:
	var pop: Dictionary = prov.get("starting_population", {})
	var sen_total: int = maxi(30, int(pop.get("senators", 180)))
	var gov: String = str(prov.get("starting_government", "monarchy"))
	var a_pct: float = 0.45 if gov == "oligarchy" else (0.28 if gov == "democracy" else 0.35)
	var p_pct: float = 0.42 if str(prov.get("id", "")) in ["sparta", "macedonia", "argolis"] else 0.32
	var a_seats: int = int(round(float(sen_total) * a_pct))
	var p_seats: int = int(round(float(sen_total) * p_pct))
	var ph_seats: int = maxi(5, sen_total - a_seats - p_seats)
	return {
		"mood": 68.0,
		"factions": {
			"aristocrats": a_seats,
			"polemarchs": p_seats,
			"philosophers": ph_seats,
		},
		"speech_cooldown": 0,
		"subsidy_cooldown": 0,
		"mood_notes": ["Стабильный совет на старте кампании"],
	}


func ensure_country_senate(country_id: String) -> Dictionary:
	var c: Dictionary = countries.get(country_id, {})
	if c.is_empty():
		return {}
	if not c.has("senate") or typeof(c["senate"]) != TYPE_DICTIONARY:
		var prov: Dictionary = GameData.get_province(country_id)
		c["senate"] = _create_initial_senate_state(prov)
	return c["senate"] as Dictionary


func ensure_all_countries_senate() -> void:
	for cid_var in countries.keys():
		ensure_country_senate(str(cid_var))


func _push_turn_event(category: String, text: String) -> void:
	turn_events_log.append({
		"turn": current_turn,
		"year": current_year,
		"category": category,
		"text": text,
	})


func end_player_turn() -> void:
	if not is_game_active:
		return

	turn_events_log.clear()
	battle_reports.clear()
	ai_turn_actions.clear()

	# Ход 14 ИИ-противников
	for cid_var in countries.keys():
		var cid: String = str(cid_var)
		if cid != player_country_id:
			var act: Dictionary = _process_ai_turn(cid)
			if not act.is_empty() and not ModifierEngine.get_owned_subprovinces(cid, self).is_empty():
				ai_turn_actions.append(act)

	_apply_turn_economy()
	_update_country_senates_end_of_turn()
	_advance_trade_deals()
	_advance_city_constructions()
	_advance_army_marches_and_captures()
	_apply_passive_diplomacy_drift()

	var timeline: Dictionary = GameData.config.get("timeline", {})
	var max_turns: int = int(timeline.get("total_turns", 200))
	var years_per_turn: int = int(timeline.get("years_per_turn", 2))

	DiplomacyWarSystem.evaluate_victory_defeat(self)
	if not is_game_active:
		turn_events_updated.emit(turn_events_log)
		return

	if current_turn >= max_turns:
		is_game_active = false
		turn_events_updated.emit(turn_events_log)
		game_ended.emit("neutral", {"reason": "Прожиты все 400 лет (200 ходов) до 400 г. до н.э."})
		return

	current_turn += 1
	current_year += years_per_turn
	is_dirty_unsaved = true
	if autosave_enabled:
		SaveLoadSystem.save_game("autosave", self)
	turn_changed.emit(current_turn, current_year)
	turn_events_updated.emit(turn_events_log)


func _advance_trade_deals() -> void:
	for i in range(trade_deals.size() - 1, -1, -1):
		var d: Dictionary = trade_deals[i]
		var tl: int = int(d.get("turns_left", 1)) - 1
		if tl <= 0:
			trade_deals.remove_at(i)
		else:
			d["turns_left"] = tl
			trade_deals[i] = d

	for cid_var in countries.keys():
		var c: Dictionary = countries[cid_var]
		var rt: int = int(c.get("reparations_turns", 0))
		if rt > 0:
			c["reparations_turns"] = rt - 1
			if rt - 1 <= 0:
				c["reparations_to"] = ""
				c["reparations_amount"] = 0


func _apply_passive_diplomacy_drift() -> void:
	for cid_var in countries.keys():
		var cid: String = str(cid_var)
		var mods: Dictionary = ModifierEngine.compute_country_modifiers(cid, self)
		var boost: int = int(round(float(mods.get("passive_relations_boost", 0.0))))
		if boost > 0:
			for other_var in countries.keys():
				var oid: String = str(other_var)
				if oid != cid and not are_at_war(cid, oid):
					var cur: int = get_relation(cid, oid)
					if cur < 60:
						_set_symmetric_relation(cid, oid, mini(60, cur + 1))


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
			if get_city_owner(city_id) == player_country_id:
				var cdata: Dictionary = GameData.get_city(city_id)
				var bdata: Dictionary = GameData.get_building(bld_id)
				_push_turn_event("building", "Построено в г. %s: %s (ур. %d)" % [
					str(cdata.get("name", city_id)), str(bdata.get("name", bld_id)), target_lvl
				])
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


func _process_ai_turn(country_id: String) -> Dictionary:
	return AIController.process_ai_turn(country_id, self)


func _update_country_senates_end_of_turn() -> void:
	for cid_var in countries.keys():
		var cid: String = str(cid_var)
		if ModifierEngine.get_owned_subprovinces(cid, self).is_empty():
			continue
		var c: Dictionary = countries[cid]
		var sen: Dictionary = ensure_country_senate(cid)
		var mods: Dictionary = ModifierEngine.compute_country_modifiers(cid, self)
		var laws_map: Dictionary = c.get("laws", {})
		var tax: String = str(laws_map.get("taxation", "balanced_taxes"))
		var pop: Dictionary = c.get("population", {})
		var cit: float = maxf(1.0, float(pop.get("citizens", 1)))
		var slv: float = float(pop.get("slaves_foreigners", 0))
		var slv_ratio: float = slv / cit

		var target_mood: float = 64.0
		var notes: Array[String] = []
		if tax == "low_taxes":
			target_mood += 10.0
			notes.append("+10 низкие налоги")
		elif tax == "high_taxes":
			target_mood -= 12.0
			notes.append("-12 высокие налоги")
		if slv_ratio > 0.35:
			var pen: float = clampf((slv_ratio - 0.35) * 35.0, 2.0, 16.0)
			target_mood -= pen
			notes.append("-%d избыток рабов" % int(round(pen)))
		var at_war_cnt: int = 0
		for w_var in active_wars:
			var w: Dictionary = w_var
			if str(w.get("attacker", "")) == cid or str(w.get("defender", "")) == cid:
				at_war_cnt += 1
		if at_war_cnt > 0:
			var wpen: float = float(at_war_cnt) * 4.0 * (1.0 - clampf(float(mods.get("war_stability", 0.0)), 0.0, 0.5))
			target_mood -= wpen
			notes.append("-%d военная нагрузка" % int(round(wpen)))
		var sen_boost: float = float(mods.get("senator_buff_multiplier", 0.0)) * 22.0
		if sen_boost > 0.5:
			target_mood += sen_boost
			notes.append("+%d Булевтерий и риторика" % int(round(sen_boost)))

		var cur_mood: float = float(sen.get("mood", 65.0))
		sen["mood"] = clampf(lerpf(cur_mood, clampf(target_mood, 15.0, 98.0), 0.35), 10.0, 100.0)
		sen["speech_cooldown"] = maxi(0, int(sen.get("speech_cooldown", 0)) - 1)
		sen["subsidy_cooldown"] = maxi(0, int(sen.get("subsidy_cooldown", 0)) - 1)
		sen["mood_notes"] = notes

		# Keep faction seats synced to total senators
		var total_sen: int = maxi(30, int(pop.get("senators", 180)))
		var facs: Dictionary = sen.get("factions", {})
		var fa: float = maxf(1.0, float(facs.get("aristocrats", 60)))
		var fp: float = maxf(1.0, float(facs.get("polemarchs", 60)))
		var fph: float = maxf(1.0, float(facs.get("philosophers", 60)))
		var fsum: float = fa + fp + fph
		var na: int = int(round((fa / fsum) * float(total_sen)))
		var np: int = int(round((fp / fsum) * float(total_sen)))
		facs["aristocrats"] = na
		facs["polemarchs"] = np
		facs["philosophers"] = maxi(1, total_sen - na - np)
		sen["factions"] = facs
		c["senate"] = sen


func senate_deliver_speech(country_id: String) -> Dictionary:
	var c: Dictionary = countries.get(country_id, {})
	if c.is_empty():
		return {"ok": false, "reason": "Держава не найдена"}
	var sen: Dictionary = ensure_country_senate(country_id)
	if int(sen.get("speech_cooldown", 0)) > 0:
		return {"ok": false, "reason": "Выступление доступно через %d х." % int(sen["speech_cooldown"])}
	var res: Dictionary = c.get("resources", {})
	var cost: float = 15.0
	if float(res.get("influence", 0.0)) < cost:
		return {"ok": false, "reason": "Нужно 15 Влияния"}
	res["influence"] = float(res.get("influence", 0.0)) - cost
	sen["mood"] = minf(100.0, float(sen.get("mood", 65.0)) + 16.0)
	sen["speech_cooldown"] = 4
	is_dirty_unsaved = true
	senate_updated.emit(country_id)
	country_updated.emit(country_id)
	return {"ok": true}


func senate_support_faction(country_id: String, faction_id: String) -> Dictionary:
	var c: Dictionary = countries.get(country_id, {})
	if c.is_empty():
		return {"ok": false, "reason": "Держава не найдена"}
	var sen: Dictionary = ensure_country_senate(country_id)
	if int(sen.get("subsidy_cooldown", 0)) > 0:
		return {"ok": false, "reason": "Поддержка фракции доступна через %d х." % int(sen["subsidy_cooldown"])}
	var res: Dictionary = c.get("resources", {})
	var cost: float = 45.0
	if float(res.get("treasury", 0.0)) < cost:
		return {"ok": false, "reason": "Нужно 45 Казны"}
	var facs: Dictionary = sen.get("factions", {})
	if not facs.has(faction_id):
		return {"ok": false, "reason": "Неизвестная фракция"}
	res["treasury"] = float(res.get("treasury", 0.0)) - cost
	var shift: int = maxi(8, int(round(float(c.get("population", {}).get("senators", 180)) * 0.08)))
	for fk in facs.keys():
		if str(fk) == faction_id:
			facs[fk] = int(facs[fk]) + shift
		else:
			facs[fk] = maxi(10, int(facs[fk]) - int(shift / 2))
	sen["factions"] = facs
	sen["mood"] = minf(100.0, float(sen.get("mood", 65.0)) + 8.0)
	sen["subsidy_cooldown"] = 3
	is_dirty_unsaved = true
	senate_updated.emit(country_id)
	country_updated.emit(country_id)
	return {"ok": true}


func senate_summon_census(country_id: String) -> Dictionary:
	var c: Dictionary = countries.get(country_id, {})
	if c.is_empty():
		return {"ok": false, "reason": "Держава не найдена"}
	var researched: Array = c.get("researched_techs", [])
	if not researched.has("pol_03_census"):
		return {"ok": false, "reason": "Требуется технология «Учёт населения и ценз»"}
	var res: Dictionary = c.get("resources", {})
	if float(res.get("influence", 0.0)) < 20.0:
		return {"ok": false, "reason": "Нужно 20 Влияния"}
	var pop: Dictionary = c.get("population", {})
	if int(pop.get("citizens", 0)) < 2000:
		return {"ok": false, "reason": "Недостаточно граждан для пополнения Буле"}
	res["influence"] = float(res.get("influence", 0.0)) - 20.0
	pop["citizens"] = int(pop["citizens"]) - 400
	pop["senators"] = int(pop.get("senators", 180)) + 25
	c["population"] = pop
	ensure_country_senate(country_id)
	is_dirty_unsaved = true
	senate_updated.emit(country_id)
	country_updated.emit(country_id)
	return {"ok": true}


func format_year(year: int) -> String:
	if year < 0:
		return "%d г. до н.э." % abs(year)
	return "%d г. н.э." % year


func get_city_owner(city_id: String) -> String:
	return ModifierEngine.get_city_owner(city_id, self)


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
	if get_city_owner(city_id) != country_id:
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
	var cost_mult: float = ModifierEngine.get_building_cost_multiplier(country_id, self)
	var req_t: int = int(round(float(next_lvl.get("cost_treasury", 0)) * cost_mult))
	var req_p: int = int(round(float(next_lvl.get("cost_production", 0)) * cost_mult))

	var res: Dictionary = country.get("resources", {})
	if float(res.get("treasury", 0)) < float(req_t):
		return {"ok": false, "reason": "Недостаточно Казны (нужно %d)" % req_t}
	if float(res.get("production", 0)) < float(req_p):
		return {"ok": false, "reason": "Недостаточно Производства (нужно %d)" % req_p}

	var base_turns: int = maxi(1, int(next_lvl.get("build_turns", 1)))
	var speed_bonus: float = ModifierEngine.get_building_speed_bonus(country_id, self)
	var final_turns: int = maxi(1, int(round(float(base_turns) / (1.0 + speed_bonus))))

	return {
		"ok": true,
		"next_level": current_level + 1,
		"level_data": next_lvl,
		"cost_treasury": req_t,
		"cost_production": req_p,
		"build_turns": final_turns,
	}


func start_construction_in_city(country_id: String, city_id: String, building_id: String) -> Dictionary:
	var check: Dictionary = can_build_in_city(country_id, city_id, building_id)
	if not bool(check.get("ok", false)):
		return check

	var target_level: int = int(check["next_level"])
	var cost_t: float = float(check.get("cost_treasury", 0))
	var cost_p: float = float(check.get("cost_production", 0))
	var build_turns: int = int(check.get("build_turns", 1))

	var country: Dictionary = countries[country_id]
	var res: Dictionary = country["resources"]
	res["treasury"] = float(res.get("treasury", 0)) - cost_t
	res["production"] = float(res.get("production", 0)) - cost_p

	city_construction_queue[city_id] = {
		"building_id": building_id,
		"target_level": target_level,
		"turns_left": build_turns,
		"total_turns": build_turns,
		"refund_treasury": int(round(cost_t * 0.75)),
		"refund_production": int(round(cost_p * 0.75)),
	}
	is_dirty_unsaved = true
	city_updated.emit(city_id)
	return {"ok": true, "target_level": target_level, "turns_left": build_turns}


func cancel_construction_in_city(country_id: String, city_id: String) -> Dictionary:
	if get_city_owner(city_id) != country_id:
		return {"ok": false, "reason": "Город принадлежит другой державе"}
	var q: Dictionary = city_construction_queue.get(city_id, {})
	if q.is_empty():
		return {"ok": false, "reason": "В городе нет активной стройки"}
	var res: Dictionary = countries[country_id]["resources"]
	res["treasury"] = float(res.get("treasury", 0)) + float(q.get("refund_treasury", 0))
	res["production"] = float(res.get("production", 0)) + float(q.get("refund_production", 0))
	city_construction_queue[city_id] = {}
	is_dirty_unsaved = true
	city_updated.emit(city_id)
	return {"ok": true}


func demolish_building_in_city(country_id: String, city_id: String, building_id: String) -> Dictionary:
	if get_city_owner(city_id) != country_id:
		return {"ok": false, "reason": "Город принадлежит другой державе"}
	var bmap: Dictionary = city_buildings.get(city_id, {})
	var cur: int = int(bmap.get(building_id, 0))
	if cur <= 0:
		return {"ok": false, "reason": "Постройка отсутствует"}
	bmap.erase(building_id)
	city_buildings[city_id] = bmap
	is_dirty_unsaved = true
	city_updated.emit(city_id)
	country_updated.emit(country_id)
	return {"ok": true}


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
	for sub_var in GameData.get_province_subprovinces(province_id):
		for a in get_armies_in_subprovince(str((sub_var as Dictionary)["id"])):
			score += float(a.get("strength", 0)) / 1000.0
	return score


func _apply_turn_economy() -> void:
	for cid_var in countries.keys():
		var cid: String = str(cid_var)
		var country: Dictionary = countries[cid]
		if ModifierEngine.get_owned_subprovinces(cid, self).is_empty():
			continue
		var inc: Dictionary = ModifierEngine.compute_turn_economy_breakdown(cid, self)
		var res: Dictionary = country.get("resources", {})
		var mods: Dictionary = inc.get("modifiers", {})
		var cap_mult: float = 1.0 + float(mods.get("resource_storage_cap", 0.0))
		var max_stock: float = 5000.0 * cap_mult

		res["food"] = clampf(float(res.get("food", 0)) + float(inc.get("food", 0)), 0.0, max_stock)
		res["treasury"] = maxf(0.0, float(res.get("treasury", 0)) + float(inc.get("treasury", 0)))
		res["production"] = clampf(float(res.get("production", 0)) + float(inc.get("production", 0)), 0.0, max_stock)
		res["knowledge"] = maxf(0.0, float(res.get("knowledge", 0)) + float(inc.get("knowledge", 0)))
		res["influence"] = maxf(0.0, float(res.get("influence", 0)) + float(inc.get("influence", 0)))
		country["resources"] = res

		# Add trade goods extraction & manufacturing
		var stock: Dictionary = country.get("trade_stock", {})
		var tprod: Dictionary = inc.get("trade_production", {})
		var max_trade_item: int = int(round(100.0 * cap_mult))
		for rid_var in tprod.keys():
			var rid: String = str(rid_var)
			stock[rid] = mini(max_trade_item, int(stock.get(rid, 0)) + int(tprod[rid_var]))
		country["trade_stock"] = stock

		# Apply population growth, starvation & slave assimilation
		var pop: Dictionary = country.get("population", {})
		var c_pop: int = int(pop.get("citizens", 0))
		var s_pop: int = int(pop.get("slaves_foreigners", 0))
		var growth: int = int(inc.get("citizen_growth", 0))
		var assim: int = mini(s_pop, int(inc.get("assimilated", 0)))
		c_pop = maxi(500, c_pop + growth + assim)
		s_pop = maxi(0, s_pop - assim)
		pop["citizens"] = c_pop
		pop["slaves_foreigners"] = s_pop
		country["population"] = pop

		if cid == player_country_id and growth < 0:
			_push_turn_event("economy", "Нехватка еды! Население сократилось на %d граждан." % abs(growth))

		# Advance technology research (fixes key "cost" vs "cost_knowledge")
		var cur_tech: String = str(country.get("current_tech_id", ""))
		if not cur_tech.is_empty():
			var tech_data: Dictionary = GameData.get_technology(cur_tech)
			var req_cost: int = GameData.get_tech_cost(tech_data)
			var know_step: int = maxi(1, int(round(float(inc.get("knowledge", 5)))))
			var prog: int = int(country.get("current_tech_progress", 0)) + know_step
			if prog >= req_cost:
				var researched: Array = country.get("researched_techs", [])
				if not researched.has(cur_tech):
					researched.append(cur_tech)
				country["researched_techs"] = researched
				country["current_tech_id"] = ""
				country["current_tech_progress"] = 0
				if cid == player_country_id:
					_push_turn_event("tech", "Изучена технология: %s" % str(tech_data.get("name", cur_tech)))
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
	return ModifierEngine.compute_turn_economy_breakdown(country_id, self)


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
	if bool(reqs.get("available_on_crisis_or_war", false)):
		var in_war: bool = false
		for w_var in active_wars:
			var w: Dictionary = w_var
			if str(w.get("attacker", "")) == country_id or str(w.get("defender", "")) == country_id:
				in_war = true
				break
		var pop: Dictionary = country.get("population", {})
		var c_cnt: float = maxf(1.0, float(pop.get("citizens", 1)))
		var s_ratio: float = float(pop.get("slaves_foreigners", 0)) / c_cnt
		var food_crisis: bool = float(res.get("food", 0)) < 50.0
		if not in_war and s_ratio <= 0.35 and not food_crisis:
			return {"ok": false, "reason": "Доступна только во время войны или кризиса"}
	if reqs.has("max_slaves_ratio"):
		var max_r: float = float(reqs["max_slaves_ratio"])
		var pop: Dictionary = country.get("population", {})
		var tot: float = maxf(1.0, float(pop.get("citizens", 0)) + float(pop.get("slaves_foreigners", 0)))
		var ratio: float = float(pop.get("slaves_foreigners", 0)) / tot
		if ratio > max_r:
			return {"ok": false, "reason": "Доля рабов должна быть ≤ %.0f%% (сейчас %.0f%%)" % [max_r * 100.0, ratio * 100.0]}

	return {"ok": true, "cost": int(cost)}


func change_government(country_id: String, gov_id: String) -> Dictionary:
	var check: Dictionary = can_change_government(country_id, gov_id)
	if not bool(check.get("ok", false)):
		return check
	var country: Dictionary = countries[country_id]
	var res: Dictionary = country["resources"]
	res["influence"] = float(res.get("influence", 0)) - float(check.get("cost", 0))
	country["government"] = gov_id
	is_dirty_unsaved = true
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

	var cost_mult: float = ModifierEngine.get_law_cost_multiplier(country_id, self)
	var cost: float = float(int(round(float(chosen_opt.get("influence_cost", 15)) * cost_mult)))
	var res: Dictionary = country["resources"]
	if float(res.get("influence", 0)) < cost:
		return {"ok": false, "reason": "Нужно %d Влияния" % int(cost)}

	res["influence"] = float(res.get("influence", 0)) - cost
	laws_map[law_id] = option_id
	country["laws"] = laws_map
	is_dirty_unsaved = true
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
	is_dirty_unsaved = true
	country_updated.emit(country_id)
	return {"ok": true}


func improve_relations(from_id: String, to_id: String) -> Dictionary:
	var ca: Dictionary = countries.get(from_id, {})
	if ca.is_empty() or not countries.has(to_id):
		return {"ok": false, "reason": "Неизвестная держава"}
	var cost: float = float(int(round(10.0 * ModifierEngine.get_diplomacy_cost_multiplier(from_id, self))))
	var res: Dictionary = ca["resources"]
	if float(res.get("influence", 0)) < cost:
		return {"ok": false, "reason": "Нужно %d Влияния" % int(cost)}
	res["influence"] = float(res.get("influence", 0)) - cost
	var mods: Dictionary = ModifierEngine.compute_country_modifiers(from_id, self)
	var rel_gain: int = int(round(15.0 * (1.0 + float(mods.get("diplomacy_relations", 0.0)) + float(mods.get("diplomacy_bonus", 0.0)))))
	var cur: int = get_relation(from_id, to_id)
	_set_symmetric_relation(from_id, to_id, clampi(cur + maxi(10, rel_gain), -100, 100))
	is_dirty_unsaved = true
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
		is_dirty_unsaved = true
		country_updated.emit(a_id)
		return {"ok": true, "allied": false}
	if are_at_war(a_id, b_id):
		return {"ok": false, "reason": "Идёт война"}
	if get_relation(a_id, b_id) < 20:
		return {"ok": false, "reason": "Нужны отношения ≥ +20"}
	var cost: float = float(int(round(20.0 * ModifierEngine.get_diplomacy_cost_multiplier(a_id, self))))
	var res: Dictionary = ca["resources"]
	if float(res.get("influence", 0)) < cost:
		return {"ok": false, "reason": "Нужно %d Влияния" % int(cost)}
	res["influence"] = float(res.get("influence", 0)) - cost
	allies_a.append(b_id)
	allies_b.append(a_id)
	ca["allies"] = allies_a
	cb["allies"] = allies_b
	is_dirty_unsaved = true
	var aname: String = str(GameData.get_province(a_id).get("country_name", a_id))
	var bname: String = str(GameData.get_province(b_id).get("country_name", b_id))
	if a_id == player_country_id or b_id == player_country_id:
		_push_turn_event("diplomacy", "Заключён союз между %s и %s" % [aname, bname])
	country_updated.emit(a_id)
	return {"ok": true, "allied": true}


func declare_war(attacker_id: String, defender_id: String) -> Dictionary:
	if attacker_id == defender_id or are_at_war(attacker_id, defender_id):
		return {"ok": false, "reason": "Война уже идёт"}
	if are_allied(attacker_id, defender_id):
		toggle_alliance(attacker_id, defender_id)
	active_wars.append({"attacker": attacker_id, "defender": defender_id, "war_score": 0})
	_set_symmetric_relation(attacker_id, defender_id, -100)
	# Break trade deals between warring parties
	for i in range(trade_deals.size() - 1, -1, -1):
		var d: Dictionary = trade_deals[i]
		var df: String = str(d.get("from", ""))
		var dt: String = str(d.get("to", ""))
		if (df == attacker_id and dt == defender_id) or (df == defender_id and dt == attacker_id):
			trade_deals.remove_at(i)
	var aname: String = str(GameData.get_province(attacker_id).get("country_name", attacker_id))
	var dname: String = str(GameData.get_province(defender_id).get("country_name", defender_id))
	_push_turn_event("war", "%s объявил войну державе %s!" % [aname, dname])
	DiplomacyWarSystem.call_allies_on_war(attacker_id, defender_id, self)
	is_dirty_unsaved = true
	country_updated.emit(attacker_id)
	return {"ok": true}


func get_country_statistics(country_id: String) -> Dictionary:
	var country: Dictionary = countries.get(country_id, {})
	if country.is_empty():
		return {}
	var owned: Array[String] = get_owned_provinces(country_id)
	var owned_cities: Array[Dictionary] = ModifierEngine.get_owned_cities(country_id, self)
	var used_slots: int = 0
	var total_slots: int = 0
	var mil_score: float = 0.0
	for a in get_country_armies(country_id):
		mil_score += float(a.get("strength", 0)) / 1000.0
	for c in owned_cities:
		var cid: String = str(c["id"])
		used_slots += get_city_used_slots(cid)
		total_slots += get_city_max_slots(cid)
		mil_score += float(get_city_building_level(cid, "barracks")) * 0.45
		mil_score += float(get_city_building_level(cid, "fortifications")) * 0.45
		mil_score += float(get_city_building_level(cid, "armory")) * 0.35
	var pop: Dictionary = country.get("population", {})
	var res: Dictionary = country.get("resources", {})
	return {
		"id": country_id,
		"name": str(country.get("name", country_id)),
		"government": str(country.get("government", "monarchy")),
		"provinces": owned.size(),
		"subprovinces": ModifierEngine.get_owned_subprovinces(country_id, self).size(),
		"cities": owned_cities.size(),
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
	var shares: Dictionary = ModifierEngine.compute_market_shares(self)
	var eco_pct: float = float(shares.get(country_id, 0.0)) * 100.0
	return {
		"military_current": owned.size(),
		"military_target": total_provs,
		"control_current": controlled,
		"control_target": total_provs,
		"diplomatic_current": allies.size(),
		"diplomatic_target": maxi(1, total_provs - 1),
		"economic_pct": eco_pct,
	}


func is_subprovince_explored(country_id: String, sub_id: String) -> bool:
	if sub_id.is_empty():
		return false
	if get_subprovince_owner(sub_id) == country_id:
		return true
	if explored_subprovinces.has(country_id):
		var exp_s: Array = explored_subprovinces.get(country_id, [])
		if exp_s.has(sub_id):
			return true
		return false
	var sub_d: Dictionary = GameData.get_subprovince(sub_id)
	var parent_pid: String = str(sub_d.get("parent_province_id", ""))
	var exp: Array = explored_provinces.get(country_id, [])
	return exp.has(parent_pid)


func is_province_explored(country_id: String, province_id: String) -> bool:
	if str(province_owners.get(province_id, "")) == country_id:
		return true
	for s_var in GameData.get_province_subprovinces(province_id):
		var sid: String = str((s_var as Dictionary)["id"])
		if get_subprovince_owner(sid) == country_id:
			return true
		if explored_subprovinces.has(country_id) and (explored_subprovinces[country_id] as Array).has(sid):
			return true
	if explored_subprovinces.has(country_id):
		return false
	var exp: Array = explored_provinces.get(country_id, [])
	return exp.has(province_id)


func reveal_province(country_id: String, province_id: String) -> void:
	if province_id.is_empty():
		return
	var exp: Array = explored_provinces.get(country_id, [])
	var changed: bool = false
	if not exp.has(province_id):
		exp.append(province_id)
		explored_provinces[country_id] = exp
		changed = true
	var exp_s: Array = explored_subprovinces.get(country_id, [])
	for s_var in GameData.get_province_subprovinces(province_id):
		var sid: String = str((s_var as Dictionary).get("id", ""))
		if not sid.is_empty() and not exp_s.has(sid):
			exp_s.append(sid)
			changed = true
	explored_subprovinces[country_id] = exp_s
	if changed and country_id == player_country_id:
		fog_updated.emit()


func reveal_subprovinces_near_uv(country_id: String, uv: Vector2, radius_uv: float = 0.036) -> void:
	var exp_s: Array = explored_subprovinces.get(country_id, [])
	var exp_p: Array = explored_provinces.get(country_id, [])
	var changed: bool = false
	for s_var in GameData.subprovinces:
		var s: Dictionary = s_var
		var sid: String = str(s.get("id", ""))
		var c_arr: Array = s.get("center_uv", [0.5, 0.5])
		var suv := Vector2(float(c_arr[0]), float(c_arr[1]))
		if uv.distance_to(suv) <= radius_uv:
			if not exp_s.has(sid):
				exp_s.append(sid)
				changed = true
			var pid: String = str(s.get("parent_province_id", ""))
			if not pid.is_empty() and not exp_p.has(pid):
				exp_p.append(pid)
	explored_subprovinces[country_id] = exp_s
	explored_provinces[country_id] = exp_p
	if changed and country_id == player_country_id:
		fog_updated.emit()


func reveal_around_province(country_id: String, province_id: String, _radius_hops: int = 1) -> void:
	reveal_province(country_id, province_id)


func on_army_moved(country_id: String, to_sub_or_prov_id: String) -> void:
	var sub: Dictionary = GameData.get_subprovince(to_sub_or_prov_id)
	if not sub.is_empty():
		var sid: String = str(sub.get("id", ""))
		var exp_s: Array = explored_subprovinces.get(country_id, [])
		var changed: bool = false
		if not exp_s.has(sid):
			exp_s.append(sid)
			explored_subprovinces[country_id] = exp_s
			changed = true
		var c_arr: Array = sub.get("center_uv", [0.5, 0.5])
		reveal_subprovinces_near_uv(country_id, Vector2(float(c_arr[0]), float(c_arr[1])), 0.034)
		if changed and country_id == player_country_id:
			fog_updated.emit()
		return
	reveal_province(country_id, to_sub_or_prov_id)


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
		var army_entry: Dictionary = _spawn_army_internal(cid, str(cap_sub["id"]), 1000, "Войско (%s)" % cap_name, Vector2.ZERO)
		var g_entry: Dictionary = GeneralsSystem.create_starting_general(cid, _next_general_seq)
		_next_general_seq += 1
		generals[str(g_entry["id"])] = g_entry
		assign_general_to_army(cid, str(g_entry["id"]), str(army_entry["id"]), true)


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
		"general_id": "",
	}
	armies[aid] = entry
	return entry


func get_country_generals(country_id: String) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for gid_var in generals.keys():
		var g: Dictionary = generals[gid_var]
		if str(g.get("country_id", "")) == country_id:
			out.append(g)
	return out


func get_army_general(army_id: String) -> Dictionary:
	var a: Dictionary = armies.get(army_id, {})
	if a.is_empty():
		return {}
	var gid: String = str(a.get("general_id", ""))
	if gid.is_empty():
		return {}
	return generals.get(gid, {})


func recruit_general(country_id: String) -> Dictionary:
	var country: Dictionary = countries.get(country_id, {})
	if country.is_empty():
		return {"ok": false, "reason": "Держава не найдена"}
	var res: Dictionary = country.get("resources", {})
	var cost_t: float = 80.0
	var cost_inf: float = 25.0
	if float(res.get("treasury", 0.0)) < cost_t:
		return {"ok": false, "reason": "Нужно 80 Казны"}
	if float(res.get("influence", 0.0)) < cost_inf:
		return {"ok": false, "reason": "Нужно 25 Влияния"}
	res["treasury"] = float(res.get("treasury", 0.0)) - cost_t
	res["influence"] = float(res.get("influence", 0.0)) - cost_inf

	var g_entry: Dictionary = GeneralsSystem.create_random_general(country_id, _next_general_seq)
	_next_general_seq += 1
	generals[str(g_entry["id"])] = g_entry
	is_dirty_unsaved = true
	generals_updated.emit()
	country_updated.emit(country_id)
	return {"ok": true, "general": g_entry}


func assign_general_to_army(country_id: String, general_id: String, army_id: String, silent: bool = false) -> Dictionary:
	if not generals.has(general_id) or not armies.has(army_id):
		return {"ok": false, "reason": "Полководец или отряд не найден"}
	var g: Dictionary = generals[general_id]
	var a: Dictionary = armies[army_id]
	if str(g.get("country_id", "")) != country_id or str(a.get("country_id", "")) != country_id:
		return {"ok": false, "reason": "Несовпадение державы"}

	# Unassign this general from previous army
	var prev_aid: String = str(g.get("army_id", ""))
	if not prev_aid.is_empty() and armies.has(prev_aid):
		(armies[prev_aid] as Dictionary)["general_id"] = ""

	# Unassign previous general from target army
	var prev_gid: String = str(a.get("general_id", ""))
	if not prev_gid.is_empty() and generals.has(prev_gid):
		(generals[prev_gid] as Dictionary)["army_id"] = ""

	g["army_id"] = army_id
	a["general_id"] = general_id
	var gb: Dictionary = GeneralsSystem.get_general_bonuses(g)
	var base_m: int = int(a.get("max_moves", 2))
	var bonus_m: int = int(gb.get("speed_bonus", 0))
	if bonus_m > 0 and base_m < 2 + bonus_m:
		a["max_moves"] = base_m + bonus_m
		a["moves_left"] = int(a.get("moves_left", 0)) + bonus_m

	if not silent:
		is_dirty_unsaved = true
		generals_updated.emit()
		armies_updated.emit()
	return {"ok": true}


func unassign_general(country_id: String, general_id: String) -> Dictionary:
	if not generals.has(general_id):
		return {"ok": false, "reason": "Полководец не найден"}
	var g: Dictionary = generals[general_id]
	if str(g.get("country_id", "")) != country_id:
		return {"ok": false, "reason": "Несовпадение державы"}
	var aid: String = str(g.get("army_id", ""))
	if not aid.is_empty() and armies.has(aid):
		(armies[aid] as Dictionary)["general_id"] = ""
	g["army_id"] = ""
	is_dirty_unsaved = true
	generals_updated.emit()
	armies_updated.emit()
	return {"ok": true}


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


func _has_hostile_army_in_subprovince(country_id: String, sub_id: String) -> bool:
	for a in get_armies_in_subprovince(sub_id):
		var acid: String = str(a.get("country_id", ""))
		if acid != country_id and are_at_war(country_id, acid):
			return true
	return false


func recruit_army(country_id: String, sub_id: String) -> Dictionary:
	if get_subprovince_owner(sub_id) != country_id:
		return {"ok": false, "reason": "Можно нанимать только в своей мини-провинции"}
	if mini_province_capture_progress.has(sub_id) or _has_hostile_army_in_subprovince(country_id, sub_id):
		return {"ok": false, "reason": "Нельзя нанимать войска в осаждённой области"}
	var country: Dictionary = countries.get(country_id, {})
	if country.is_empty():
		return {"ok": false, "reason": "Неизвестная держава"}

	var cost_mult: float = ModifierEngine.get_recruit_cost_multiplier(country_id, self)
	var req_t: float = float(int(round(120.0 * cost_mult)))
	var req_f: float = 40.0
	var res: Dictionary = country.get("resources", {})
	if float(res.get("treasury", 0)) < req_t:
		return {"ok": false, "reason": "Нужно %d Казны" % int(req_t)}
	if float(res.get("food", 0)) < req_f:
		return {"ok": false, "reason": "Нужно %d Пищи" % int(req_f)}
	res["treasury"] = float(res.get("treasury", 0)) - req_t
	res["food"] = float(res.get("food", 0)) - req_f

	var local_count: int = get_armies_in_subprovince(sub_id).size()
	var angle: float = float(local_count) * 2.1
	var offset: Vector2 = Vector2(cos(angle), sin(angle)) * (0.004 if local_count > 0 else 0.0)
	var sub: Dictionary = GameData.get_subprovince(sub_id)
	var created: Dictionary = _spawn_army_internal(country_id, sub_id, 500, "Отряд (%s)" % str(sub.get("name", sub_id)), offset)
	created["moves_left"] = 0  # Newly recruited unit finishes mustering this turn
	is_dirty_unsaved = true
	armies_updated.emit()
	country_updated.emit(country_id)
	return {"ok": true, "army": created}


func disband_army(army_id: String) -> Dictionary:
	if not armies.has(army_id):
		return {"ok": false, "reason": "Армия не найдена"}
	var army: Dictionary = armies[army_id]
	var cid: String = str(army.get("country_id", ""))
	var str_val: int = int(army.get("strength", 0))
	var gid: String = str(army.get("general_id", ""))
	if not gid.is_empty() and generals.has(gid):
		(generals[gid] as Dictionary)["army_id"] = ""
	armies.erase(army_id)
	var country: Dictionary = countries.get(cid, {})
	if not country.is_empty():
		var pop: Dictionary = country.get("population", {})
		pop["citizens"] = int(pop.get("citizens", 0)) + int(round(float(str_val) * 0.5))
		country["population"] = pop
	is_dirty_unsaved = true
	armies_updated.emit()
	generals_updated.emit()
	country_updated.emit(cid)
	return {"ok": true}


func cancel_army_march(army_id: String) -> void:
	if armies.has(army_id):
		(armies[army_id] as Dictionary)["route_nodes"] = []
		armies_updated.emit()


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
	created["max_moves"] = int(army.get("max_moves", 2))
	is_dirty_unsaved = true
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
	var b_gid: String = str(b.get("general_id", ""))
	if not b_gid.is_empty() and generals.has(b_gid):
		if str(a.get("general_id", "")).is_empty():
			a["general_id"] = b_gid
			(generals[b_gid] as Dictionary)["army_id"] = army_id_a
		else:
			(generals[b_gid] as Dictionary)["army_id"] = ""
	armies.erase(army_id_b)
	is_dirty_unsaved = true
	armies_updated.emit()
	generals_updated.emit()
	return {"ok": true, "merged": a}


func _can_army_enter_subprovince(country_id: String, sub_id: String) -> bool:
	var owner_id: String = get_subprovince_owner(sub_id)
	if owner_id.is_empty() or owner_id == country_id:
		return true
	if are_allied(country_id, owner_id) or are_at_war(country_id, owner_id):
		return true
	var c: Dictionary = countries.get(owner_id, {})
	if str(c.get("vassal_of", "")) == country_id:
		return true
	return false


func order_army_move(army_id: String, target_sub_id: String, road_net: RoadNetworkType) -> Dictionary:
	if not armies.has(army_id):
		return {"ok": false, "reason": "Армия не найдена"}
	if road_net == null:
		road_net = get_road_network()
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
	if not _can_army_enter_subprovince(cid, target_sub_id):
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
	var steps_taken: int = 0
	for _s in range(steps):
		var nxt_id: String = remaining_route[0]
		if not _can_army_enter_subprovince(cid, nxt_id):
			remaining_route.clear()
			break
		remaining_route.remove_at(0)
		var seg: Array[Vector2] = road_net.get_edge_points(cur_id, nxt_id)
		for pt in seg:
			moved_pts.append(pt)
		cur_id = nxt_id
		steps_taken += 1
		if _has_hostile_army_in_subprovince(cid, cur_id):
			remaining_route.clear()
			break

	army["moves_left"] = moves_avail - steps_taken
	army["subprovince_id"] = cur_id
	army["route_nodes"] = remaining_route
	var dest_sub: Dictionary = GameData.get_subprovince(cur_id)
	var center_arr: Array = dest_sub.get("center_uv", [0.5, 0.5])
	var offset_idx: int = get_armies_in_subprovince(cur_id).size()
	var spread: Vector2 = Vector2(cos(float(offset_idx) * 2.1), sin(float(offset_idx) * 2.1)) * (0.004 if offset_idx > 1 else 0.0)
	army["current_uv"] = [float(center_arr[0]) + spread.x, float(center_arr[1]) + spread.y]

	if not cur_id.is_empty():
		on_army_moved(cid, cur_id)

	is_dirty_unsaved = true
	armies_updated.emit()
	return {
		"ok": true,
		"arrived_sub_id": cur_id,
		"waypoints": moved_pts,
		"remaining": remaining_route.size(),
		"total_cost": float(path_res.get("total_cost", 0.0)),
	}


func _advance_army_marches_and_captures() -> void:
	var road_net: RoadNetworkType = get_road_network()

	for aid_var in armies.keys():
		var aid: String = str(aid_var)
		var army: Dictionary = armies[aid]
		var cid: String = str(army.get("country_id", ""))
		var mods: Dictionary = ModifierEngine.compute_country_modifiers(cid, self)
		var speed_bonus: int = 1 if float(mods.get("army_movement_speed", 0.0)) >= 0.20 else 0
		var gid: String = str(army.get("general_id", ""))
		if not gid.is_empty() and generals.has(gid):
			speed_bonus += int(GeneralsSystem.get_general_bonuses(generals[gid]).get("speed_bonus", 0))
		var max_m: int = 2 + speed_bonus
		army["max_moves"] = max_m

		var route: Array = army.get("route_nodes", [])
		if not route.is_empty() and road_net != null:
			var steps: int = mini(max_m, route.size())
			var cur_id: String = str(army.get("subprovince_id", ""))
			for _s in range(steps):
				var nxt_id: String = str(route[0])
				if not _can_army_enter_subprovince(cid, nxt_id):
					route.clear()
					if cid == player_country_id:
						_push_turn_event("army", "Марш %s остановлен: проход через область закрыт." % str(army.get("name", "")))
					break
				route.remove_at(0)
				cur_id = nxt_id
				if _has_hostile_army_in_subprovince(cid, cur_id):
					route.clear()
					break
			army["subprovince_id"] = cur_id
			army["route_nodes"] = route
			var dest_sub: Dictionary = GameData.get_subprovince(cur_id)
			var c_arr: Array = dest_sub.get("center_uv", [0.5, 0.5])
			army["current_uv"] = [float(c_arr[0]), float(c_arr[1])]
			if not cur_id.is_empty():
				on_army_moved(cid, cur_id)

		# Apply terrain attrition when outside own territory
		var stand_sub_id: String = str(army.get("subprovince_id", ""))
		if get_subprovince_owner(stand_sub_id) != cid:
			var sub_d: Dictionary = GameData.get_subprovince(stand_sub_id)
			var b_fx: Dictionary = get_biome_modifiers(str(sub_d.get("dominant_biome", "mediterranean_hills")))
			var attr: float = float(b_fx.get("attrition_per_turn", 0.0))
			if attr > 0.0:
				var loss: int = int(round(float(army.get("strength", 0)) * attr))
				army["strength"] = maxi(50, int(army.get("strength", 0)) - loss)

		# Passive reinforcement in friendly subprovinces with food > 0
		elif int(army.get("strength", 0)) < 1000:
			var res: Dictionary = countries.get(cid, {}).get("resources", {})
			if float(res.get("food", 0)) > 50.0:
				army["strength"] = mini(1000, int(army.get("strength", 0)) + 50)

		army["moves_left"] = max_m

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
			elif are_at_war(a_cid, owner_id):
				invaders.append(a)

		if not defenders.is_empty() and not invaders.is_empty():
			var pre_def_str: int = 0
			var def_power: float = 0.0
			for d in defenders:
				var d_str: int = int(d.get("strength", 0))
				pre_def_str += d_str
				def_power += float(d_str) * ModifierEngine.compute_army_combat_multiplier(str(d.get("country_id", "")), false, sub, self, d)

			var pre_att_str: int = 0
			var att_power: float = 0.0
			for inv in invaders:
				var i_str: int = int(inv.get("strength", 0))
				pre_att_str += i_str
				att_power += float(i_str) * ModifierEngine.compute_army_combat_multiplier(str(inv.get("country_id", "")), true, sub, self, inv)

			var atk_cid: String = str(invaders[0].get("country_id", ""))
			var def_cid: String = str(defenders[0].get("country_id", ""))
			var atk_mods: Dictionary = ModifierEngine.compute_country_modifiers(atk_cid, self)
			var def_mods: Dictionary = ModifierEngine.compute_country_modifiers(def_cid, self)
			var winner_cid: String = ""
			var post_att_str: int = 0
			var post_def_str: int = 0

			if att_power > def_power:
				winner_cid = atk_cid
				var cas_red: float = clampf(float(atk_mods.get("citizen_casualty_reduction", 0.0)), 0.0, 0.5)
				var loss_ratio: float = clampf((def_power / maxf(att_power, 1.0)) * 0.65 * (1.0 - cas_red), 0.08, 0.82)
				for d in defenders:
					var dgid: String = str(d.get("general_id", ""))
					if not dgid.is_empty() and generals.has(dgid):
						(generals[dgid] as Dictionary)["army_id"] = ""
					armies.erase(str(d["id"]))
				for inv in invaders:
					var rem: int = maxi(50, int(round(float(inv.get("strength", 0)) * (1.0 - loss_ratio))))
					inv["strength"] = rem
					post_att_str += rem
					var igid: String = str(inv.get("general_id", ""))
					if not igid.is_empty() and generals.has(igid):
						var gdict: Dictionary = generals[igid]
						gdict["battles_won"] = int(gdict.get("battles_won", 0)) + 1
						GeneralsSystem.grant_xp(gdict, 25)
				defenders.clear()
				DiplomacyWarSystem.add_war_score(atk_cid, def_cid, 12, self)
			else:
				winner_cid = def_cid
				var cas_red: float = clampf(float(def_mods.get("citizen_casualty_reduction", 0.0)), 0.0, 0.5)
				var loss_ratio: float = clampf((att_power / maxf(def_power, 1.0)) * 0.65 * (1.0 - cas_red), 0.08, 0.82)
				for inv in invaders:
					var igid: String = str(inv.get("general_id", ""))
					if not igid.is_empty() and generals.has(igid):
						(generals[igid] as Dictionary)["army_id"] = ""
					armies.erase(str(inv["id"]))
				for d in defenders:
					var rem: int = maxi(50, int(round(float(d.get("strength", 0)) * (1.0 - loss_ratio))))
					d["strength"] = rem
					post_def_str += rem
					var dgid: String = str(d.get("general_id", ""))
					if not dgid.is_empty() and generals.has(dgid):
						var gdict: Dictionary = generals[dgid]
						gdict["battles_won"] = int(gdict.get("battles_won", 0)) + 1
						GeneralsSystem.grant_xp(gdict, 25)
				invaders.clear()
				DiplomacyWarSystem.add_war_score(def_cid, atk_cid, 12, self)

			var report: Dictionary = {
				"turn": current_turn,
				"year": current_year,
				"subprovince_id": sub_id,
				"subprovince_name": str(sub.get("name", sub_id)),
				"biome": str(sub.get("dominant_biome", "mediterranean_hills")),
				"attacker_id": atk_cid,
				"defender_id": def_cid,
				"winner_id": winner_cid,
				"attacker_pre": pre_att_str,
				"attacker_post": post_att_str,
				"defender_pre": pre_def_str,
				"defender_post": post_def_str,
			}
			battle_reports.append(report)
			if atk_cid == player_country_id or def_cid == player_country_id or is_subprovince_explored(player_country_id, sub_id):
				battle_resolved.emit(report)
				var aname: String = str(GameData.get_province(atk_cid).get("country_name", atk_cid))
				var dname: String = str(GameData.get_province(def_cid).get("country_name", def_cid))
				var wname: String = str(GameData.get_province(winner_cid).get("country_name", winner_cid))
				_push_turn_event("battle", "Битва при %s: %s (%d→%d) vs %s (%d→%d). Победил: %s" % [
					str(sub.get("name", sub_id)), aname, pre_att_str, post_att_str, dname, pre_def_str, post_def_str, wname
				])
			DiplomacyWarSystem.check_instant_capitulation(atk_cid, def_cid, self)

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
			DiplomacyWarSystem.add_war_score(attacker_id, old_owner, 25 if bool(sub.get("is_capital", false)) else 10, self)
			mini_province_captured.emit(sub_id, old_owner, attacker_id)
			var sub_name: String = str(sub.get("name", sub_id))
			var atk_name: String = str(GameData.get_province(attacker_id).get("country_name", attacker_id))
			if attacker_id == player_country_id or old_owner == player_country_id:
				_push_turn_event("capture", "Область «%s» захвачена державой %s!" % [sub_name, atk_name])
			DiplomacyWarSystem.check_instant_capitulation(attacker_id, old_owner, self)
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


func spawn_constructor_army(country_id: String, sub_id: String, uv: Vector2, strength: int, with_general: bool = true) -> Dictionary:
	var aid: String = "army_%d" % _next_army_seq
	_next_army_seq += 1
	var prov := GameData.get_province(country_id)
	var cname := str(prov.get("country_name", country_id))
	var entry: Dictionary = {
		"id": aid,
		"country_id": country_id,
		"name": "Фаланга %s #%d" % [cname, _next_army_seq - 1],
		"subprovince_id": sub_id,
		"current_uv": [uv.x, uv.y],
		"strength": maxi(50, strength),
		"moves_left": 2,
		"max_moves": 2,
		"route_nodes": [],
		"general_id": "",
	}
	armies[aid] = entry
	if with_general:
		var g_entry: Dictionary = GeneralsSystem.create_starting_general(country_id, _next_general_seq)
		_next_general_seq += 1
		generals[str(g_entry["id"])] = g_entry
		entry["general_id"] = str(g_entry["id"])
		g_entry["army_id"] = aid
	armies_updated.emit()
	return entry


func move_army_uv(army_id: String, sub_id: String, uv: Vector2) -> void:
	if not armies.has(army_id):
		return
	var a: Dictionary = armies[army_id]
	a["current_uv"] = [uv.x, uv.y]
	if not sub_id.is_empty():
		a["subprovince_id"] = sub_id
	a["route_nodes"] = []
	armies[army_id] = a
	armies_updated.emit()


func remove_constructor_army(army_id: String) -> void:
	if not armies.has(army_id):
		return
	var a: Dictionary = armies[army_id]
	var gid := str(a.get("general_id", ""))
	if not gid.is_empty() and generals.has(gid):
		generals.erase(gid)
	armies.erase(army_id)
	armies_updated.emit()
