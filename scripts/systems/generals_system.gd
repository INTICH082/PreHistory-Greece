class_name GeneralsSystem
extends RefCounted

## Manages Ancient Greek generals (polemarchs/strategoi): traits, portraits, XP leveling, and army assignment.

const STARTING_GENERALS := {
	"attica": {"name": "Мильтиад", "title": "Стратег", "trait": "phalanx_master", "portrait": 1},
	"sparta": {"name": "Леонид", "title": "Царь-полководец", "trait": "unyielding", "portrait": 2},
	"laconia": {"name": "Алкид", "title": "Наварх", "trait": "swift_marcher", "portrait": 5},
	"epirus": {"name": "Адмет", "title": "Полемарх", "trait": "mountain_fox", "portrait": 3},
	"macedonia": {"name": "Пердикка", "title": "Царь-всадник", "trait": "swift_marcher", "portrait": 4},
	"crete": {"name": "Идоменей", "title": "Предводитель", "trait": "logistician", "portrait": 5},
	"thessaly": {"name": "Алевад", "title": "Таг", "trait": "phalanx_master", "portrait": 4},
	"argolis": {"name": "Федон", "title": "Архонт", "trait": "siege_engineer", "portrait": 6},
	"corinthia": {"name": "Кипсел", "title": "Полемарх", "trait": "logistician", "portrait": 5},
	"boeotia": {"name": "Пагонд", "title": "Беотарх", "trait": "phalanx_master", "portrait": 3},
	"messenia": {"name": "Аристомен", "title": "Защитник", "trait": "unyielding", "portrait": 2},
	"ionia": {"name": "Аристагор", "title": "Наварх", "trait": "swift_marcher", "portrait": 1},
	"rhodes": {"name": "Диагор", "title": "Стратег", "trait": "logistician", "portrait": 5},
	"phocis": {"name": "Филомел", "title": "Полемарх", "trait": "mountain_fox", "portrait": 6},
	"chalcidice_thrace": {"name": "Потидей", "title": "Таксиарх", "trait": "siege_engineer", "portrait": 4},
}

const GREEK_FIRST_NAMES := [
	"Фемистокл", "Аристид", "Кимон", "Перикл", "Ксенофонт", "Алкивиад",
	"Павсаний", "Брасид", "Лисандр", "Агесилай", "Эпаминонд", "Пелопид",
	"Фокион", "Ификрат", "Конон", "Хабрий", "Тимофей", "Тимолеонт",
	"Филипп", "Парменион", "Антипатр", "Филопемен", "Пирр", "Каллимах",
]

const GREEK_EPITHETS := [
	"Афинский", "Спартанский", "Фиванский", "Коринфский", "Македонский",
	"Храбрый", "Мудрый", "Стремительный", "Непоколебимый", "Осторожный",
]

const TRAITS := {
	"phalanx_master": {
		"name": "Мастер фаланги",
		"desc": "+12% к атаке и +10% к обороне войска",
		"attack_bonus": 0.12,
		"defense_bonus": 0.10,
		"speed_bonus": 0,
		"upkeep_reduction": 0.0,
		"siege_bonus": 0.0,
	},
	"unyielding": {
		"name": "Непоколебимый строй",
		"desc": "+18% к обороне войска, снижение потерь",
		"attack_bonus": 0.05,
		"defense_bonus": 0.18,
		"speed_bonus": 0,
		"upkeep_reduction": 0.0,
		"siege_bonus": 0.0,
	},
	"swift_marcher": {
		"name": "Стремительный марш",
		"desc": "+1 этап марша за ход, +8% к атаке",
		"attack_bonus": 0.08,
		"defense_bonus": 0.04,
		"speed_bonus": 1,
		"upkeep_reduction": 0.0,
		"siege_bonus": 0.0,
	},
	"mountain_fox": {
		"name": "Мастер засад и гор",
		"desc": "+14% к бою в горах и холмах, +6% атака",
		"attack_bonus": 0.10,
		"defense_bonus": 0.12,
		"speed_bonus": 0,
		"upkeep_reduction": 0.0,
		"siege_bonus": 0.0,
	},
	"siege_engineer": {
		"name": "Осадный мастер",
		"desc": "+15% к атаке укреплений, ускоряет осады",
		"attack_bonus": 0.12,
		"defense_bonus": 0.06,
		"speed_bonus": 0,
		"upkeep_reduction": 0.0,
		"siege_bonus": 0.25,
	},
	"logistician": {
		"name": "Опытный интендант",
		"desc": "-20% стоимости содержания отряда, +8% оборона",
		"attack_bonus": 0.05,
		"defense_bonus": 0.08,
		"speed_bonus": 0,
		"upkeep_reduction": 0.20,
		"siege_bonus": 0.0,
	},
}


static func create_starting_general(country_id: String, seq_id: int) -> Dictionary:
	var preset: Dictionary = STARTING_GENERALS.get(country_id, {})
	var trait_id: String = str(preset.get("trait", "phalanx_master"))
	var gname: String = str(preset.get("name", GREEK_FIRST_NAMES[seq_id % GREEK_FIRST_NAMES.size()]))
	var title: String = str(preset.get("title", "Стратег"))
	var portrait: int = int(preset.get("portrait", ((seq_id - 1) % 6) + 1))
	return _build_general_dict("gen_%d" % seq_id, country_id, gname, title, trait_id, portrait, 1)


static func create_random_general(country_id: String, seq_id: int) -> Dictionary:
	var trait_keys: Array = TRAITS.keys()
	var trait_id: String = str(trait_keys[randi() % trait_keys.size()])
	var base_name: String = str(GREEK_FIRST_NAMES[(seq_id * 7 + randi() % 11) % GREEK_FIRST_NAMES.size()])
	var ep: String = str(GREEK_EPITHETS[(seq_id * 3 + randi() % 7) % GREEK_EPITHETS.size()])
	var titles := ["Стратег", "Полемарх", "Таксиарх", "Лохаг"]
	var title: String = str(titles[seq_id % titles.size()])
	var portrait: int = ((seq_id + randi() % 6) % 6) + 1
	return _build_general_dict("gen_%d" % seq_id, country_id, "%s %s" % [base_name, ep], title, trait_id, portrait, 1)


static func _build_general_dict(
	gid: String,
	country_id: String,
	gname: String,
	title: String,
	trait_id: String,
	portrait_idx: int,
	level: int
) -> Dictionary:
	var tdata: Dictionary = TRAITS.get(trait_id, TRAITS["phalanx_master"])
	return {
		"id": gid,
		"country_id": country_id,
		"name": gname,
		"title": title,
		"trait_id": trait_id,
		"trait_name": str(tdata.get("name", "Стратег")),
		"trait_desc": str(tdata.get("desc", "")),
		"portrait_id": clampi(portrait_idx, 1, 6),
		"level": clampi(level, 1, 5),
		"xp": 0,
		"battles_won": 0,
		"army_id": "",
	}


static func get_general_bonuses(gen: Dictionary) -> Dictionary:
	if gen.is_empty():
		return {"attack_bonus": 0.0, "defense_bonus": 0.0, "speed_bonus": 0, "upkeep_reduction": 0.0, "siege_bonus": 0.0}
	var tdata: Dictionary = TRAITS.get(str(gen.get("trait_id", "phalanx_master")), TRAITS["phalanx_master"])
	var lvl: int = clampi(int(gen.get("level", 1)), 1, 5)
	var lvl_bonus: float = float(lvl - 1) * 0.04
	return {
		"attack_bonus": float(tdata.get("attack_bonus", 0.0)) + lvl_bonus,
		"defense_bonus": float(tdata.get("defense_bonus", 0.0)) + lvl_bonus,
		"speed_bonus": int(tdata.get("speed_bonus", 0)),
		"upkeep_reduction": float(tdata.get("upkeep_reduction", 0.0)),
		"siege_bonus": float(tdata.get("siege_bonus", 0.0)),
	}


static func grant_xp(gen: Dictionary, amount: int) -> bool:
	if gen.is_empty():
		return false
	var old_lvl: int = clampi(int(gen.get("level", 1)), 1, 5)
	var xp: int = int(gen.get("xp", 0)) + amount
	gen["xp"] = xp
	var new_lvl: int = 1
	if xp >= 220:
		new_lvl = 5
	elif xp >= 130:
		new_lvl = 4
	elif xp >= 70:
		new_lvl = 3
	elif xp >= 30:
		new_lvl = 2
	gen["level"] = new_lvl
	return new_lvl > old_lvl


static func format_general_summary(gen: Dictionary) -> String:
	if gen.is_empty():
		return "Без полководца"
	var b: Dictionary = get_general_bonuses(gen)
	var parts: PackedStringArray = PackedStringArray()
	parts.append("Атака +%d%%" % int(round(float(b["attack_bonus"]) * 100.0)))
	parts.append("Оборона +%d%%" % int(round(float(b["defense_bonus"]) * 100.0)))
	if int(b["speed_bonus"]) > 0:
		parts.append("Марш +%d" % int(b["speed_bonus"]))
	if float(b["upkeep_reduction"]) > 0.01:
		parts.append("Содержание -%d%%" % int(round(float(b["upkeep_reduction"]) * 100.0)))
	return "%s (%s, ур. %d) — %s" % [
		str(gen.get("name", "")),
		str(gen.get("trait_name", "")),
		int(gen.get("level", 1)),
		", ".join(parts)
	]
