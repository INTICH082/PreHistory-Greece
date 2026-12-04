class_name ModifierEngine
extends RefCounted

## Aggregates modifiers from governments, laws, technologies, buildings, and biomes,
## and computes city ownership, economy breakdown, trade output, and battle strength.


static func get_city_owner(city_id: String, state: Node) -> String:
	var sub_id: String = GameData.get_city_subprovince_id(city_id)
	if not sub_id.is_empty():
		var mo: Dictionary = state.get("mini_province_owners")
		if mo.has(sub_id):
			return str(mo[sub_id])
	var city: Dictionary = GameData.get_city(city_id)
	var pid: String = str(city.get("province_id", ""))
	var po: Dictionary = state.get("province_owners")
	return str(po.get(pid, pid))


static func get_owned_subprovinces(country_id: String, state: Node) -> Array[String]:
	var out: Array[String] = []
	var mo: Dictionary = state.get("mini_province_owners")
	for sid_var in mo.keys():
		if str(mo[sid_var]) == country_id:
			out.append(str(sid_var))
	return out


static func get_owned_cities(country_id: String, state: Node) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for c_var in GameData.cities:
		var c: Dictionary = c_var
		if get_city_owner(str(c["id"]), state) == country_id:
			out.append(c)
	return out


static func compute_country_modifiers(country_id: String, state: Node) -> Dictionary:
	var countries: Dictionary = state.get("countries")
	var country: Dictionary = countries.get(country_id, {})
	if country.is_empty():
		return {}

	var mods: Dictionary = {}

	# 1. Government buffs & debuffs
	var gov_id: String = str(country.get("government", "monarchy"))
	var gov: Dictionary = GameData.get_government(gov_id)
	_accumulate_dict(mods, gov.get("buffs", {}))
	_accumulate_dict(mods, gov.get("debuffs", {}))

	# 2. Active laws buffs & debuffs
	var active_laws: Dictionary = country.get("laws", {})
	for lid_var in active_laws.keys():
		var lid: String = str(lid_var)
		var oid: String = str(active_laws[lid_var])
		var law: Dictionary = GameData.get_law(lid)
		for opt_var in law.get("options", []):
			var opt: Dictionary = opt_var
			if str(opt.get("id", "")) == oid:
				_accumulate_dict(mods, opt.get("buffs", {}))
				_accumulate_dict(mods, opt.get("debuffs", {}))
				break

	# 3. Researched technologies
	var researched: Array = country.get("researched_techs", [])
	for tid_var in researched:
		var tech: Dictionary = GameData.get_technology(str(tid_var))
		_accumulate_dict(mods, tech.get("effects", {}))

	# 4. Owned cities' buildings
	var city_buildings: Dictionary = state.get("city_buildings")
	for c in get_owned_cities(country_id, state):
		var cid: String = str(c["id"])
		var bmap: Dictionary = city_buildings.get(cid, {})
		for bid_var in bmap.keys():
			var lvl: int = int(bmap[bid_var])
			if lvl <= 0:
				continue
			var bld: Dictionary = GameData.get_building(str(bid_var))
			var levels: Array = bld.get("levels", [])
			if lvl - 1 < levels.size():
				var ldata: Dictionary = levels[lvl - 1]
				_accumulate_dict(mods, ldata.get("effects", {}))
				mods["buildings_upkeep_treasury"] = float(mods.get("buildings_upkeep_treasury", 0.0)) + float(ldata.get("upkeep_treasury", 0.0))

	# 5. Owned subprovinces biome averages
	var owned_subs: Array[String] = get_owned_subprovinces(country_id, state)
	if not owned_subs.is_empty():
		var biome_food: float = 0.0
		var biome_trade: float = 0.0
		var biome_sea_trade: float = 0.0
		var biome_growth: float = 0.0
		var biome_mineral: float = 0.0
		var biome_timber: float = 0.0
		for sid in owned_subs:
			var sub: Dictionary = GameData.get_subprovince(sid)
			var bio: Dictionary = GameData.get_biome(str(sub.get("dominant_biome", "mediterranean_hills")))
			var fx: Dictionary = bio.get("effects", {})
			biome_food += float(fx.get("food_gain_mod", 0.0))
			biome_trade += float(fx.get("trade_income_mod", 0.0))
			biome_sea_trade += float(fx.get("sea_trade_mod", 0.0))
			biome_growth += float(fx.get("citizen_growth_mod", 0.0))
			biome_mineral += float(fx.get("mineral_extraction_mod", 0.0))
			biome_timber += float(fx.get("timber_extraction_mod", 0.0))
		var n: float = float(owned_subs.size())
		mods["biome_food_mod"] = biome_food / n
		mods["biome_trade_mod"] = biome_trade / n
		mods["biome_sea_trade_mod"] = biome_sea_trade / n
		mods["biome_growth_mod"] = biome_growth / n
		mods["biome_mineral_mod"] = biome_mineral / n
		mods["biome_timber_mod"] = biome_timber / n

	# 6. Senators & Senate Mood positive/negative multiplier
	var pop: Dictionary = country.get("population", {})
	var senators: float = float(pop.get("senators", 0))
	var sen_mult: float = 1.0 + maxf(0.0, float(mods.get("senator_buff_multiplier", 0.0)))
	var senate_dict: Dictionary = country.get("senate", {})
	var sen_mood: float = float(senate_dict.get("mood", 65.0))
	var mood_factor: float = clampf((sen_mood - 45.0) / 100.0, -0.25, 0.35)
	mods["senate_mood"] = sen_mood
	mods["senate_mood_factor"] = mood_factor
	mods["senator_effective_bonus"] = clampf(((senators / 1000.0) * sen_mult) + mood_factor * 0.45, -0.15, 0.55)

	# Senate faction leaning bonus
	var factions: Dictionary = senate_dict.get("factions", {})
	var f_arist: float = float(factions.get("aristocrats", 0))
	var f_polem: float = float(factions.get("polemarchs", 0))
	var f_philo: float = float(factions.get("philosophers", 0))
	var f_tot: float = maxf(1.0, f_arist + f_polem + f_philo)
	if f_arist >= f_polem and f_arist >= f_philo:
		mods["trade_income"] = float(mods.get("trade_income", 0.0)) + 0.08 * (f_arist / f_tot)
	elif f_polem >= f_arist and f_polem >= f_philo:
		mods["army_morale"] = float(mods.get("army_morale", 0.0)) + 0.08 * (f_polem / f_tot)
	else:
		mods["knowledge_gain"] = float(mods.get("knowledge_gain", 0.0)) + 0.10 * (f_philo / f_tot)

	return mods


static func _accumulate_dict(target: Dictionary, src: Dictionary) -> void:
	for k_var in src.keys():
		var k: String = str(k_var)
		var v: Variant = src[k_var]
		if typeof(v) == TYPE_BOOL:
			if bool(v):
				target[k] = true
		elif typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
			target[k] = float(target.get(k, 0.0)) + float(v)


static func compute_turn_economy_breakdown(country_id: String, state: Node) -> Dictionary:
	var countries: Dictionary = state.get("countries")
	var country: Dictionary = countries.get(country_id, {})
	if country.is_empty():
		return {
			"food": 0, "treasury": 0, "production": 0, "knowledge": 0, "influence": 0,
			"army_upkeep": 0, "buildings_upkeep": 0, "trade_income": 0,
			"trade_production": {}, "slave_penalty": 0.0,
			"citizen_growth": 0, "assimilated": 0,
		}

	var mods: Dictionary = compute_country_modifiers(country_id, state)
	var pop: Dictionary = country.get("population", {})
	var citizens: float = float(pop.get("citizens", 20000))
	var senators: float = float(pop.get("senators", 180))
	var slaves: float = float(pop.get("slaves_foreigners", 0))

	# Slave unrest penalty if ratio exceeds threshold
	var pop_cfg: Dictionary = GameData.config.get("population", {})
	var slave_thresh: float = float(pop_cfg.get("slaves_debuff_threshold_ratio", 0.35))
	var slave_ratio: float = slaves / maxf(citizens, 1.0)
	var slave_penalty: float = 0.0
	if slave_ratio > slave_thresh:
		var excess: float = clampf((slave_ratio - slave_thresh) * 1.5, 0.0, 0.45)
		var red: float = clampf(float(mods.get("slaves_debuff_reduction", 0.0)), 0.0, 0.85)
		var risk: float = maxf(0.0, float(mods.get("slaves_unrest_risk", 0.0)))
		slave_penalty = clampf(excess * (1.0 - red) * (1.0 + risk), 0.0, 0.40)

	var citizen_eff: float = maxf(0.5, 1.0 + float(mods.get("citizen_efficiency", 0.0)) - slave_penalty * 0.5)
	var sen_bonus: float = float(mods.get("senator_effective_bonus", 0.0))

	# Base yields from population + flat building yields
	var food_base: float = 16.0 + (citizens * 0.00055 * citizen_eff) + float(mods.get("food_flat", 0.0))
	var treas_base: float = 20.0 + (citizens * 0.00080 * citizen_eff) * (1.0 + float(mods.get("senator_economy_bonus", 0.0)) * 0.5) + float(mods.get("treasury_flat", 0.0))
	var prod_base: float = 12.0 + (citizens * 0.00040 * citizen_eff) + float(mods.get("production_flat", 0.0))
	var know_base: float = 6.0 + (senators * 0.040 * (1.0 + sen_bonus)) + float(mods.get("knowledge_flat", 0.0))
	var inf_base: float = 5.0 + (senators * 0.030 * (1.0 + sen_bonus)) + float(mods.get("influence_flat", 0.0))

	# Trade resource extraction & manufacturing
	var trade_prod: Dictionary = {}
	var owned_subs: Array[String] = get_owned_subprovinces(country_id, state)
	var prov_share: Dictionary = {}  # province_id -> fraction of subprovinces owned
	for sid in owned_subs:
		var sub: Dictionary = GameData.get_subprovince(sid)
		var pid: String = str(sub.get("parent_province_id", ""))
		if not pid.is_empty():
			prov_share[pid] = int(prov_share.get(pid, 0)) + 1

	var extract_mult_all: float = 1.0 + float(mods.get("all_trade_resources_extraction", 0.0)) + float(mods.get("trade_resource_extraction", 0.0))
	var mining_mod: float = float(mods.get("mining_output", 0.0)) + float(mods.get("biome_mineral_mod", 0.0))
	var timber_mod: float = float(mods.get("timber_extraction", 0.0)) + float(mods.get("biome_timber_mod", 0.0))

	for pid_var in prov_share.keys():
		var pid: String = str(pid_var)
		var total_subs_in_prov: int = maxi(1, GameData.get_province_subprovinces(pid).size())
		var frac: float = float(prov_share[pid_var]) / float(total_subs_in_prov)
		var prov: Dictionary = GameData.get_province(pid)
		var deps: Dictionary = prov.get("trade_resource_deposits", {})
		for rid_var in deps.keys():
			var rid: String = str(rid_var)
			var dep_amt: float = float(deps[rid_var]) * frac
			var res_mult: float = extract_mult_all + float(mods.get("%s_extraction" % rid, 0.0))
			if rid == "timber":
				res_mult += timber_mod
			else:
				res_mult += mining_mod
			var produced: int = maxi(0, int(round(dep_amt * maxf(0.25, res_mult))))
			if produced > 0:
				trade_prod[rid] = int(trade_prod.get(rid, 0)) + produced

	# Manufactured goods from owned cities
	for tr_var in GameData.trade_resources:
		var tr: Dictionary = tr_var
		var tid: String = str(tr.get("id", ""))
		if str(tr.get("category", "")) == "manufactured":
			var flat_prod: float = float(mods.get("produce_%s" % tid, 0.0))
			var mult_prod: float = 1.0 + float(mods.get("%s_production" % tid, 0.0))
			var total_m: int = int(round(flat_prod * mult_prod))
			if total_m > 0:
				trade_prod[tid] = int(trade_prod.get(tid, 0)) + total_m

	# Trade value & active trade deals income
	var trade_mult: float = maxf(0.3, 1.0 + float(mods.get("trade_income", 0.0)) + float(mods.get("export_income", 0.0)) + float(mods.get("biome_trade_mod", 0.0)) + float(mods.get("sea_trade_capacity", 0.0)) * 0.5 + float(mods.get("biome_sea_trade_mod", 0.0)) * 0.5)
	var internal_trade_val: float = 0.0
	for rid_var in trade_prod.keys():
		var rid: String = str(rid_var)
		var tr_data: Dictionary = GameData.get_trade_resource(rid)
		var base_p: float = float(tr_data.get("base_price", 10.0))
		if rid == "marble":
			base_p *= (1.0 + float(mods.get("marble_price_bonus", 0.0)))
		internal_trade_val += float(trade_prod[rid_var]) * base_p * 0.18

	var deals_income: float = 0.0
	var deals: Array = state.get("trade_deals")
	for d_var in deals:
		var d: Dictionary = d_var
		if str(d.get("from", "")) == country_id:
			deals_income += float(d.get("price_per_turn", 0.0))
		elif str(d.get("to", "")) == country_id:
			deals_income -= float(d.get("price_per_turn", 0.0)) * 0.5  # import costs half, gives resource value

	var total_trade_income: float = (internal_trade_val + maxf(0.0, deals_income)) * trade_mult + minf(0.0, deals_income)

	# Army upkeep (with optional general logistics reduction)
	var total_strength: float = 0.0
	var army_upkeep_treasury_raw: float = 0.0
	var armies: Dictionary = state.get("armies")
	var generals: Variant = state.get("generals")
	for aid_var in armies.keys():
		var a: Dictionary = armies[aid_var]
		if str(a.get("country_id", "")) == country_id:
			var a_str: float = float(a.get("strength", 0))
			total_strength += a_str
			var gen_red: float = 0.0
			var gid: String = str(a.get("general_id", ""))
			if not gid.is_empty() and typeof(generals) == TYPE_DICTIONARY and (generals as Dictionary).has(gid):
				var gb: Dictionary = GeneralsSystem.get_general_bonuses((generals as Dictionary)[gid])
				gen_red = clampf(float(gb.get("upkeep_reduction", 0.0)), 0.0, 0.5)
			army_upkeep_treasury_raw += (a_str / 100.0) * 1.15 * (1.0 - gen_red)
	var upkeep_mult: float = maxf(0.25, 1.0 + float(mods.get("army_upkeep", 0.0)))
	if total_strength > 3000.0:
		var penalty_red: float = clampf(float(mods.get("large_army_upkeep_penalty_reduction", 0.0)), 0.0, 0.75)
		upkeep_mult *= 1.0 + ((total_strength - 3000.0) / 10000.0) * (1.0 - penalty_red)
	var army_upkeep_treasury: float = army_upkeep_treasury_raw * upkeep_mult
	var army_upkeep_food: float = (total_strength / 100.0) * 0.65

	# Vassal tribute
	var vassal_tribute: float = 0.0
	var vassals: Array = country.get("vassals", [])
	for vid_var in vassals:
		var vc: Dictionary = countries.get(str(vid_var), {})
		var v_pop: float = float(vc.get("population", {}).get("citizens", 10000))
		vassal_tribute += 6.0 + v_pop * 0.00025
	var vassal_of: String = str(country.get("vassal_of", ""))
	var tribute_paid: float = (6.0 + citizens * 0.00025) if not vassal_of.is_empty() else 0.0

	# Reparations
	var rep_net: float = 0.0
	if int(country.get("reparations_turns", 0)) > 0 and not str(country.get("reparations_to", "")).is_empty():
		rep_net -= float(country.get("reparations_amount", 0.0))
	for oc_var in countries.values():
		var oc: Dictionary = oc_var
		if str(oc.get("reparations_to", "")) == country_id and int(oc.get("reparations_turns", 0)) > 0:
			rep_net += float(oc.get("reparations_amount", 0.0))

	var bld_upkeep: float = float(mods.get("buildings_upkeep_treasury", 0.0))

	# Percentage multipliers
	var food_mult: float = maxf(0.3, 1.0 + float(mods.get("food_gain", 0.0)) + float(mods.get("biome_food_mod", 0.0)))
	var treas_mult: float = maxf(0.3, 1.0 + float(mods.get("treasury_income", 0.0)) + float(mods.get("central_tax_efficiency", 0.0)) + sen_bonus * 0.25 - slave_penalty * 0.35)
	var prod_mult: float = maxf(0.3, 1.0 + float(mods.get("production_gain", 0.0)) - slave_penalty * 0.25)
	var know_mult: float = maxf(0.3, 1.0 + float(mods.get("knowledge_gain", 0.0)) + sen_bonus * 0.25)
	var inf_mult: float = maxf(0.3, 1.0 + float(mods.get("influence_gain", 0.0)) + sen_bonus * 0.25)

	var final_food: int = int(round(food_base * food_mult - army_upkeep_food - citizens * 0.00035))
	var final_treas: int = int(round(treas_base * treas_mult + total_trade_income + vassal_tribute - tribute_paid + rep_net - bld_upkeep - army_upkeep_treasury))
	var final_prod: int = int(round(prod_base * prod_mult))
	var final_know: int = int(round(know_base * know_mult))
	var final_inf: int = int(round(inf_base * inf_mult))

	# Population growth & slave assimilation estimates
	var growth_rate: float = 0.008 + float(mods.get("citizen_growth", 0.0)) * 0.01 + float(mods.get("biome_growth_mod", 0.0)) * 0.008
	var cur_food_stock: float = float(country.get("resources", {}).get("food", 0.0))
	var est_growth: int = 0
	if cur_food_stock + float(final_food) <= 0.0:
		est_growth = -maxi(50, int(round(citizens * 0.015)))
	else:
		est_growth = maxi(15, int(round(citizens * clampf(growth_rate, 0.001, 0.035))))

	var base_assim_turns: float = maxf(1.0, float(pop_cfg.get("base_assimilation_turns", 5.0)))
	var assim_speed: float = maxf(0.2, 1.0 + float(mods.get("assimilation_speed", 0.0)))
	var est_assim: int = mini(int(slaves), int(ceil((slaves / base_assim_turns) * 0.35 * assim_speed))) if slaves > 0.0 else 0

	return {
		"food": final_food,
		"treasury": final_treas,
		"production": final_prod,
		"knowledge": final_know,
		"influence": final_inf,
		"army_upkeep": int(round(army_upkeep_treasury)),
		"buildings_upkeep": int(round(bld_upkeep)),
		"trade_income": int(round(total_trade_income)),
		"trade_production": trade_prod,
		"slave_penalty": slave_penalty,
		"citizen_growth": est_growth,
		"assimilated": est_assim,
		"modifiers": mods,
	}


static func compute_market_shares(state: Node) -> Dictionary:
	var scores: Dictionary = {}
	var total_val: float = 0.0
	var countries: Dictionary = state.get("countries")
	for cid_var in countries.keys():
		var cid: String = str(cid_var)
		var c: Dictionary = countries[cid]
		var stock: Dictionary = c.get("trade_stock", {})
		var bd: Dictionary = compute_turn_economy_breakdown(cid, state)
		var prod: Dictionary = bd.get("trade_production", {})
		var val: float = 0.0
		for tr_var in GameData.trade_resources:
			var tr: Dictionary = tr_var
			var tid: String = str(tr.get("id", ""))
			var bp: float = float(tr.get("base_price", 10.0))
			var mult: float = float(tr.get("market_control_bonus_multiplier", 1.5))
			val += (float(stock.get(tid, 0)) * 0.15 + float(prod.get(tid, 0)) * 2.0) * bp * mult
		# Also count active export deals
		for d_var in state.get("trade_deals"):
			var d: Dictionary = d_var
			if str(d.get("from", "")) == cid:
				val += float(d.get("price_per_turn", 0.0)) * 3.0
		scores[cid] = val
		total_val += val

	var shares: Dictionary = {}
	if total_val <= 0.001:
		for cid_var in countries.keys():
			shares[str(cid_var)] = 0.0
		return shares
	for cid_var in scores.keys():
		shares[str(cid_var)] = float(scores[cid_var]) / total_val
	return shares


static func compute_per_resource_market_shares(state: Node) -> Dictionary:
	var countries: Dictionary = state.get("countries")
	var deals: Array = state.get("trade_deals")
	var player_id: String = str(state.get("player_country_id"))

	var country_bd: Dictionary = {}
	for cid_var in countries.keys():
		var cid: String = str(cid_var)
		if not get_owned_subprovinces(cid, state).is_empty():
			country_bd[cid] = compute_turn_economy_breakdown(cid, state)

	var result: Dictionary = {}
	for tr_var in GameData.trade_resources:
		var tr: Dictionary = tr_var
		var rid: String = str(tr.get("id", ""))
		var per_country: Dictionary = {}
		var total_score: float = 0.0

		for cid_var in country_bd.keys():
			var cid: String = str(cid_var)
			var c: Dictionary = countries.get(cid, {})
			var stock: Dictionary = c.get("trade_stock", {})
			var prod: Dictionary = (country_bd[cid] as Dictionary).get("trade_production", {})
			var exp_amt: float = 0.0
			for d_var in deals:
				var d: Dictionary = d_var
				if str(d.get("from", "")) == cid and str(d.get("resource_id", "")) == rid:
					exp_amt += float(d.get("amount", 0))
			var sc: float = float(stock.get(rid, 0)) * 0.25 + float(prod.get(rid, 0)) * 2.2 + exp_amt * 1.5
			per_country[cid] = sc
			total_score += sc

		var leader_id: String = ""
		var leader_score: float = -1.0
		var shares_pct: Dictionary = {}
		for cid_var in per_country.keys():
			var cid: String = str(cid_var)
			var sc: float = float(per_country[cid])
			var pct: float = (sc / total_score) * 100.0 if total_score > 0.001 else 0.0
			shares_pct[cid] = pct
			if sc > leader_score:
				leader_score = sc
				leader_id = cid

		var my_pct: float = float(shares_pct.get(player_id, 0.0))
		result[rid] = {
			"shares": shares_pct,
			"player_pct": my_pct,
			"leader_id": leader_id,
			"leader_pct": float(shares_pct.get(leader_id, 0.0)),
			"monopoly": my_pct >= 90.0,
			"total_score": total_score,
		}
	return result


static func get_building_cost_multiplier(country_id: String, state: Node) -> float:
	var mods: Dictionary = compute_country_modifiers(country_id, state)
	return clampf(1.0 + float(mods.get("building_cost", 0.0)), 0.4, 1.5)


static func get_building_speed_bonus(country_id: String, state: Node) -> float:
	var mods: Dictionary = compute_country_modifiers(country_id, state)
	return maxf(0.0, float(mods.get("building_speed", 0.0)))


static func get_recruit_cost_multiplier(country_id: String, state: Node) -> float:
	var mods: Dictionary = compute_country_modifiers(country_id, state)
	return clampf(1.0 + float(mods.get("army_recruit_cost", 0.0)), 0.4, 1.5)


static func get_law_cost_multiplier(country_id: String, state: Node) -> float:
	var mods: Dictionary = compute_country_modifiers(country_id, state)
	return clampf(1.0 + float(mods.get("law_change_cost", 0.0)), 0.3, 1.5)


static func get_diplomacy_cost_multiplier(country_id: String, state: Node) -> float:
	var mods: Dictionary = compute_country_modifiers(country_id, state)
	return clampf(1.0 + float(mods.get("diplomacy_cost", 0.0)), 0.35, 1.5)


static func compute_army_combat_multiplier(country_id: String, is_attacker: bool, subprovince: Dictionary, state: Node, army: Dictionary = {}) -> float:
	var mods: Dictionary = compute_country_modifiers(country_id, state)
	var mult: float = 1.0
	mult += float(mods.get("army_power", 0.0))
	mult += float(mods.get("total_army_power", 0.0))
	mult += float(mods.get("field_battle_power", 0.0))
	mult += float(mods.get("army_morale", 0.0)) * 0.5

	var gid: String = str(army.get("general_id", ""))
	if not gid.is_empty():
		var generals: Variant = state.get("generals")
		if typeof(generals) == TYPE_DICTIONARY and (generals as Dictionary).has(gid):
			var gb: Dictionary = GeneralsSystem.get_general_bonuses((generals as Dictionary)[gid])
			mult += float(gb.get("attack_bonus", 0.0)) if is_attacker else float(gb.get("defense_bonus", 0.0))

	var bio_id: String = str(subprovince.get("dominant_biome", "mediterranean_hills"))
	var bio_fx: Dictionary = GameData.get_biome(bio_id).get("effects", {})

	if is_attacker:
		mult += float(mods.get("infantry_attack", 0.0))
		mult += float(mods.get("army_attack", 0.0))
		mult += float(bio_fx.get("attacker_mod", 0.0))
		if bio_id in ["forested_highlands", "mountain_ridge", "mediterranean_hills"]:
			mult += float(mods.get("rough_terrain_bonus", 0.0))
	else:
		mult += float(mods.get("infantry_defense", 0.0))
		mult += float(bio_fx.get("defender_mod", 0.0))
		if bio_id == "forested_highlands":
			mult += float(bio_fx.get("peltast_bonus", 0.0))
		# Fortifications in the subprovince's city add province_defense
		var linked_city: String = str(subprovince.get("city_id", ""))
		if not linked_city.is_empty():
			var fort_lvl: int = int(state.call("get_city_building_level", linked_city, "fortifications"))
			if fort_lvl > 0:
				var fb: Dictionary = GameData.get_building("fortifications")
				var levels: Array = fb.get("levels", [])
				if fort_lvl - 1 < levels.size():
					mult += float((levels[fort_lvl - 1] as Dictionary).get("effects", {}).get("province_defense", 0.0))

	return maxf(0.35, mult)
