class_name GameAssets
extends RefCounted

## Centralized loader and cache for all game icons, flags, building tiers, governments, and laws.

static var _tex_cache: Dictionary = {}

const COUNTRY_FLAG_PATHS := {
	"attica": "res://assets/icons/flags/pack1/slice_01.png",
	"sparta": "res://assets/icons/flags/pack1/slice_02.png",
	"laconia": "res://assets/icons/flags/pack1/slice_03.png",
	"epirus": "res://assets/icons/flags/pack1/slice_04.png",
	"macedonia": "res://assets/icons/flags/pack1/slice_05.png",
	"crete": "res://assets/icons/flags/pack2/slice_01.png",
	"thessaly": "res://assets/icons/flags/pack2/slice_02.png",
	"argolis": "res://assets/icons/flags/pack2/slice_03.png",
	"ionia": "res://assets/icons/flags/pack2/slice_04.png",
	"boeotia": "res://assets/icons/flags/pack2/slice_05.png",
	"messenia": "res://assets/icons/flags/pack3/slice_01.png",
	"corinthia": "res://assets/icons/flags/pack3/slice_02.png",
	"rhodes": "res://assets/icons/flags/pack3/slice_03.png",
	"phocis": "res://assets/icons/flags/pack3/slice_04.png",
	"chalcidice_thrace": "res://assets/icons/flags/pack3/slice_05.png",
}

const BUILDING_ORDER := [
	"farm",
	"workshop",
	"weaving_workshop",
	"lumber_mill",
	"olive_press",
	"winery",
	"mine",
	"harbor",
	"granary",
	"aqueduct",
	"barracks",
	"armory",
	"fortifications",
	"pottery_workshop",
	"temple",
	"sculptor_workshop",
	"theater",
	"academy",
	"council_hall",
	"market",
]

const RESOURCE_PATHS := {
	# 5 Primary
	"food": "res://assets/icons/resources/slice_01.png",
	"treasury": "res://assets/icons/resources/slice_02.png",
	"production": "res://assets/icons/resources/slice_03.png",
	"knowledge": "res://assets/icons/resources/slice_04.png",
	"influence": "res://assets/icons/resources/slice_05.png",
	# 12 Trade
	"bronze": "res://assets/icons/resources/slice_06.png",
	"iron": "res://assets/icons/resources/slice_07.png",
	"marble": "res://assets/icons/resources/slice_08.png",
	"gold": "res://assets/icons/resources/slice_09.png",
	"silver": "res://assets/icons/resources/slice_10.png",
	"timber": "res://assets/icons/resources/slice_11.png",
	"olive_oil": "res://assets/icons/resources/slice_12.png",
	"wine": "res://assets/icons/resources/slice_13.png",
	"textiles": "res://assets/icons/resources/slice_14.png",
	"pottery": "res://assets/icons/resources/slice_15.png",
	"weapons": "res://assets/icons/resources/slice_16.png",
	"sculptures": "res://assets/icons/resources/slice_17.png",
}

const GOVERNMENT_PATHS := {
	"monarchy": "res://assets/icons/governments/slice_01.png",
	"oligarchy": "res://assets/icons/governments/slice_02.png",
	"tyranny": "res://assets/icons/governments/slice_03.png",
	"democracy": "res://assets/icons/governments/slice_04.png",
	"federation": "res://assets/icons/governments/slice_05.png",
}

const LAW_CATEGORY_PATHS := {
	"taxation": "res://assets/icons/laws/slice_01.png",
	"military_service": "res://assets/icons/laws/slice_02.png",
	"citizenship_assimilation": "res://assets/icons/laws/slice_03.png",
	"trade_policy": "res://assets/icons/laws/slice_10.png",
	"labor_land": "res://assets/icons/laws/slice_11.png",
	"judiciary": "res://assets/icons/laws/slice_12.png",
}

const LAW_OPTION_PATHS := {
	"low_taxes": "res://assets/icons/laws/slice_05.png",
	"balanced_taxes": "res://assets/icons/laws/slice_06.png",
	"high_taxes": "res://assets/icons/laws/slice_07.png",
	"citizen_militia": "res://assets/icons/laws/slice_08.png",
	"professional_army": "res://assets/icons/laws/slice_04.png",
	"closed_polis": "res://assets/icons/laws/slice_18.png",
	"open_assimilation": "res://assets/icons/laws/slice_09.png",
	"protectionism": "res://assets/icons/laws/slice_13.png",
	"free_trade": "res://assets/icons/laws/slice_14.png",
	"agrarian_focus": "res://assets/icons/laws/slice_15.png",
	"industrial_focus": "res://assets/icons/laws/slice_16.png",
	"strict_order": "res://assets/icons/laws/slice_17.png",
	"soft_law": "res://assets/icons/laws/slice_19.png",
}

const BIOME_PATHS := {
	"coastal_plain": "res://assets/icons/biomes/slice_01.png",
	"fertile_valley": "res://assets/icons/biomes/slice_02.png",
	"mediterranean_hills": "res://assets/icons/biomes/slice_03.png",
	"forested_highlands": "res://assets/icons/biomes/slice_04.png",
	"mountain_ridge": "res://assets/icons/biomes/slice_05.png",
	"island_archipelago": "res://assets/icons/biomes/slice_06.png",
}


static func _load_tex(path: String) -> Texture2D:
	if path.is_empty():
		return null
	if _tex_cache.has(path):
		return _tex_cache[path] as Texture2D
	if not ResourceLoader.exists(path):
		return null
	var tex: Texture2D = load(path) as Texture2D
	if tex != null:
		_tex_cache[path] = tex
	return tex


static func get_country_flag(country_id: String) -> Texture2D:
	return _load_tex(str(COUNTRY_FLAG_PATHS.get(country_id, "")))


static func get_building_icon(building_id: String, level: int = 1) -> Texture2D:
	var idx: int = BUILDING_ORDER.find(building_id)
	if idx < 0:
		return null
	var tier: int = clampi(level, 1, 3)
	var path: String = "res://assets/icons/buildings/lvl%d/slice_%02d.png" % [tier, idx + 1]
	return _load_tex(path)


static func get_resource_icon(resource_id: String) -> Texture2D:
	return _load_tex(str(RESOURCE_PATHS.get(resource_id, "")))


static func get_government_icon(gov_id: String) -> Texture2D:
	return _load_tex(str(GOVERNMENT_PATHS.get(gov_id, "")))


static func get_law_category_icon(law_id: String) -> Texture2D:
	return _load_tex(str(LAW_CATEGORY_PATHS.get(law_id, "")))


static func get_law_option_icon(option_id: String) -> Texture2D:
	return _load_tex(str(LAW_OPTION_PATHS.get(option_id, "")))


static func get_biome_icon(biome_id: String) -> Texture2D:
	return _load_tex(str(BIOME_PATHS.get(biome_id, "")))


static func get_general_icon(portrait_idx: int) -> Texture2D:
	var idx: int = ((maxi(1, portrait_idx) - 1) % 6) + 1
	return _load_tex("res://assets/icons/generals/gen_%02d.png" % idx)


static func format_biome_tooltip(biome_id: String) -> String:
	var bio: Dictionary = GameData.get_biome(biome_id)
	if bio.is_empty():
		return biome_id
	var fx: Dictionary = bio.get("effects", {})
	var mods: PackedStringArray = PackedStringArray()
	var spd: int = int(round(float(fx.get("movement_speed_mod", 0.0)) * 100.0))
	var atk: int = int(round(float(fx.get("attacker_mod", 0.0)) * 100.0))
	var def: int = int(round(float(fx.get("defender_mod", 0.0)) * 100.0))
	var att: int = int(round(float(fx.get("attrition_per_turn", 0.0)) * 100.0))
	if spd != 0:
		mods.append("Марш: %+d%%" % spd)
	if atk != 0:
		mods.append("Атака: %+d%%" % atk)
	if def != 0:
		mods.append("Оборона: %+d%%" % def)
	if att > 0:
		mods.append("Истощение: %d%%" % att)
	return "%s\n%s\n[%s]" % [
		str(bio.get("name", biome_id)),
		str(bio.get("description", "")),
		", ".join(mods) if not mods.is_empty() else "Без штрафов"
	]
