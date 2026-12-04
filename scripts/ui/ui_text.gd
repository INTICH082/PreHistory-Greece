class_name UiText
extends RefCounted

## Centralized Russian localization for modifier keys, boolean flags, and semantic UI colors.

const COL_GOLD := "#e8c97e"
const COL_GOOD := "#5cba86"
const COL_WARN := "#e5b85c"
const COL_DANGER := "#d96b64"
const COL_INFO := "#759bd6"
const COL_PURPLE := "#b388eb"
const COL_MUTED := "#9aa3ad"
const COL_IVORY := "#efe6d5"

const MODIFIER_LABELS := {
	"all_trade_resources_extraction": "Добыча всех 12 торговых ресурсов",
	"alliance_acceptance_bonus": "Склонность соседей к союзу",
	"army_attack": "Атака армии",
	"army_morale": "Боевой дух армии",
	"army_movement_speed": "Скорость марша войск",
	"army_power": "Боевая мощь армии",
	"army_recruit_capacity": "Лимит найма войск",
	"army_recruit_cost": "Стоимость найма войск",
	"army_upkeep": "Содержание армии",
	"assimilation_speed": "Скорость ассимиляции",
	"attacker_mod": "Бонус атакующего",
	"attrition_per_turn": "Истощение за ход",
	"blockade_damage_bonus": "Урон от торговых блокад",
	"blockade_vulnerability": "Уязвимость к блокадам",
	"bronze_extraction": "Добыча бронзы",
	"building_cost": "Стоимость строительства",
	"building_speed": "Скорость строительства",
	"central_tax_efficiency": "Эффективность налогообложения",
	"citizen_casualty_reduction": "Выживаемость граждан в бою",
	"citizen_efficiency": "Эффективность граждан",
	"citizen_growth": "Прирост граждан",
	"citizen_growth_mod": "Прирост граждан (биом)",
	"citizen_militia_size": "Численность ополчения",
	"citizen_unrest": "Недовольство граждан",
	"defender_mod": "Бонус защитника",
	"diplomacy_bonus": "Успех дипломатии",
	"diplomacy_cost": "Стоимость дипломатии",
	"diplomacy_relations": "Улучшение отношений",
	"enemy_rout_losses": "Потери врага при разгроме",
	"enemy_siege_speed": "Скорость осады врагом",
	"export_income": "Доход от экспорта",
	"field_battle_power": "Сила в полевом бою",
	"food_flat": "Еда за ход",
	"food_gain": "Добыча еды",
	"food_gain_mod": "Добыча еды (биом)",
	"gold_extraction": "Добыча золота",
	"infantry_attack": "Атака пехоты",
	"infantry_defense": "Защита пехоты",
	"influence_flat": "Влияние за ход",
	"influence_gain": "Прирост влияния",
	"instant_capitulation_chance": "Шанс мгновенной капитуляции врага",
	"internal_market_stability": "Стабильность внутреннего рынка",
	"iron_extraction": "Добыча железа",
	"knowledge_flat": "Знания за ход",
	"knowledge_gain": "Прирост знаний",
	"land_trade_income": "Доход сухопутной торговли",
	"large_army_upkeep_penalty_reduction": "Снижение штрафа за большую армию",
	"law_change_cost": "Стоимость смены законов",
	"marble_extraction": "Добыча мрамора",
	"marble_price_bonus": "Рыночная цена мрамора",
	"market_share_income_bonus": "Бонус дохода от доли рынка",
	"mineral_extraction_mod": "Добыча руд и камня",
	"mining_output": "Выработка рудников",
	"movement_speed_mod": "Скорость марша (биом)",
	"olive_oil_mod": "Производство оливкового масла (биом)",
	"olive_oil_production": "Производство оливкового масла",
	"overpopulation_penalty_reduction": "Смягчение штрафа перенаселения",
	"passive_relations_boost": "Ежеходное улучшение отношений",
	"peltast_bonus": "Бонус пельтастов на местности",
	"produce_olive_oil": "Выпуск оливкового масла",
	"produce_pottery": "Выпуск расписной керамики",
	"produce_sculptures": "Выпуск мраморных статуй",
	"produce_textiles": "Выпуск тканей и пурпура",
	"produce_weapons": "Выпуск оружия и доспехов",
	"produce_wine": "Выпуск вина",
	"production_flat": "Производство за ход",
	"production_gain": "Объём производства",
	"province_control_cap": "Лимит управления провинциями",
	"province_defense": "Оборона провинции",
	"province_upkeep_reduction": "Снижение расходов на провинции",
	"pursuit_casualties": "Потери отступающего врага",
	"resource_storage_cap": "Вместимость складов",
	"rough_terrain_bonus": "Бой на пересечённой местности",
	"sea_trade_capacity": "Пропускная способность морской торговли",
	"sea_trade_mod": "Морская торговля (биом)",
	"senator_buff_multiplier": "Сила бафов сенаторов",
	"senator_economy_bonus": "Вклад сенаторов в экономику",
	"senator_efficiency": "Эффективность сенаторов",
	"siege_resource_loss": "Потери ресурсов при осаде",
	"siege_warscore_speed": "Ускорение захвата осад",
	"silver_extraction": "Добыча серебра",
	"slaves_debuff_reduction": "Снижение штрафа от рабов",
	"slaves_unrest_risk": "Риск волнений рабов",
	"stability": "Порядок и стабильность",
	"timber_extraction": "Добыча корабельного леса",
	"timber_extraction_mod": "Добыча леса (биом)",
	"total_army_power": "Общая боевая мощь",
	"trade_deal_fee_reduction": "Снижение издержек сделок",
	"trade_income": "Доход от торговли",
	"trade_income_mod": "Торговый доход (биом)",
	"trade_protection": "Защита торговли от блокад",
	"trade_resource_extraction": "Добыча торговых ресурсов",
	"treasury_flat": "Казна за ход",
	"treasury_income": "Налоговый и казённый доход",
	"unrest_reduction": "Снижение недовольства",
	"vassal_stability": "Лояльность вассалов",
	"war_stability": "Стабильность в военное время",
	"wine_mod": "Виноделие (биом)",
	"wine_production": "Производство вина",
}

const BOOLEAN_LABELS := {
	"drought_resistance": "Защита от неурожая и засух",
	"law_change_instant": "Мгновенная смена законов",
	"senate_approval_required": "Решения требуют одобрения Сената",
	"unlock_all_base_laws": "Открывает все основные слоты законов",
	"unlock_democracy": "Открывает форму правления: Демократия",
	"unlock_federation": "Открывает форму правления: Федерация",
	"unlock_hoplites": "Открывает тяжёлую гоплитскую фалангу",
	"unlock_naval_blockade": "Открывает морские блокады противников",
	"unlock_oligarchy": "Открывает форму правления: Олигархия",
	"unlock_senate_management": "Открывает управление Сенатом",
	"unlock_tax_laws": "Открывает корректировку налоговых законов",
	"unlock_vassal_treaties": "Открывает вассалитет и расширенный мир",
}

# Keys where a negative number is beneficial and a positive number is harmful
const LOWER_IS_BETTER := {
	"army_recruit_cost": true,
	"army_upkeep": true,
	"attrition_per_turn": true,
	"blockade_vulnerability": true,
	"building_cost": true,
	"citizen_unrest": true,
	"diplomacy_cost": true,
	"enemy_siege_speed": true,
	"law_change_cost": true,
	"siege_resource_loss": true,
	"slaves_unrest_risk": true,
}

# Keys that represent flat integers even when <= 2
const ALWAYS_FLAT := {
	"food_flat": true,
	"treasury_flat": true,
	"production_flat": true,
	"knowledge_flat": true,
	"influence_flat": true,
	"produce_olive_oil": true,
	"produce_pottery": true,
	"produce_sculptures": true,
	"produce_textiles": true,
	"produce_weapons": true,
	"produce_wine": true,
	"passive_relations_boost": true,
	"province_control_cap": true,
}


static func get_modifier_label(key: String) -> String:
	if BOOLEAN_LABELS.has(key):
		return str(BOOLEAN_LABELS[key])
	if MODIFIER_LABELS.has(key):
		return str(MODIFIER_LABELS[key])
	return key.replace("_", " ").capitalize()


static func format_effect_line(key: String, val: Variant, force_debuff: bool = false) -> Dictionary:
	if key == "unlock_building":
		var b: Dictionary = GameData.get_building(str(val))
		return {"text": "Открывает постройку: %s" % str(b.get("name", str(val))), "good": true}
	if key == "unlock_buildings" and typeof(val) == TYPE_ARRAY:
		var names: PackedStringArray = PackedStringArray()
		for bv in (val as Array):
			names.append(str(GameData.get_building(str(bv)).get("name", str(bv))))
		return {"text": "Открывает постройки: %s" % ", ".join(names), "good": true}

	if typeof(val) == TYPE_BOOL:
		var lbl: String = str(BOOLEAN_LABELS.get(key, get_modifier_label(key)))
		var good: bool = not force_debuff and key != "senate_approval_required"
		return {"text": lbl, "good": good}

	if typeof(val) == TYPE_FLOAT or typeof(val) == TYPE_INT:
		var fv: float = float(val)
		if is_zero_approx(fv):
			return {"text": "%s: без изменений" % get_modifier_label(key), "good": true, "neutral": true}
		var is_flat: bool = ALWAYS_FLAT.has(key) or absf(fv) > 2.0
		var num_str: String = "%+d" % int(round(fv)) if is_flat else "%+.0f%%" % (fv * 100.0)
		var lower_good: bool = LOWER_IS_BETTER.has(key)
		var is_good: bool = (fv < 0.0) if lower_good else (fv > 0.0)
		if force_debuff:
			is_good = false
		return {"text": "%s: %s" % [get_modifier_label(key), num_str], "good": is_good}

	return {"text": "%s: %s" % [get_modifier_label(key), str(val)], "good": not force_debuff}


static func format_modifiers_bbcode(buffs: Dictionary, debuffs: Dictionary) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for k_var in buffs.keys():
		var k: String = str(k_var)
		var item: Dictionary = format_effect_line(k, buffs[k_var], false)
		var col: String = COL_MUTED if bool(item.get("neutral", false)) else (COL_GOOD if bool(item.get("good", true)) else COL_DANGER)
		parts.append("[color=%s]%s[/color]" % [col, str(item["text"])])
	for k_var in debuffs.keys():
		var k: String = str(k_var)
		var item: Dictionary = format_effect_line(k, debuffs[k_var], true)
		parts.append("[color=%s]%s[/color]" % [COL_DANGER, str(item["text"])])
	return "\n".join(parts) if not parts.is_empty() else "[color=%s]Без дополнительных эффектов[/color]" % COL_MUTED


static func format_tech_effects(effects: Dictionary) -> String:
	if effects.is_empty():
		return ""
	var parts: PackedStringArray = PackedStringArray()
	for k_var in effects.keys():
		var k: String = str(k_var)
		var item: Dictionary = format_effect_line(k, effects[k_var], false)
		parts.append(str(item["text"]))
	return " • ".join(parts)


static func get_resource_name(resource_id: String) -> String:
	var pr: Dictionary = GameData.get_primary_resource(resource_id)
	if not pr.is_empty():
		return str(pr.get("name", resource_id))
	var tr: Dictionary = GameData.get_trade_resource(resource_id)
	if not tr.is_empty():
		return str(tr.get("name", resource_id))
	return resource_id
