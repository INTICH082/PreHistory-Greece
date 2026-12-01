extends Node

## Загрузчик и хранилище всех исходных данных игры из res://data/.

var config: Dictionary = {}
var primary_resources: Array = []
var primary_resources_by_id: Dictionary = {}
var trade_resources: Array = []
var trade_resources_by_id: Dictionary = {}
var provinces: Array = []
var provinces_by_id: Dictionary = {}
var cities: Array = []
var cities_by_id: Dictionary = {}
var cities_by_province: Dictionary = {}
var city_to_subprovince: Dictionary = {}
var cities_by_subprovince: Dictionary = {}
var governments: Array = []
var governments_by_id: Dictionary = {}
var laws: Array = []
var laws_by_id: Dictionary = {}
var tech_branches: Dictionary = {}
var technologies_by_id: Dictionary = {}
var buildings: Array = []
var buildings_by_id: Dictionary = {}
var biomes: Array = []
var biomes_by_id: Dictionary = {}
var subprovinces: Array = []
var subprovinces_by_id: Dictionary = {}
var subprovinces_by_numeric_id: Dictionary = {}
var subprovinces_by_province: Dictionary = {}
var road_network_data: Dictionary = {}


func _ready() -> void:
	load_all_data()


func load_all_data() -> void:
	config = _load_json("res://data/config.json")

	var res_data: Dictionary = _load_json("res://data/resources.json")
	primary_resources = res_data.get("primary_resources", [])
	primary_resources_by_id.clear()
	for pr_var in primary_resources:
		var pr: Dictionary = pr_var
		primary_resources_by_id[str(pr["id"])] = pr

	trade_resources = res_data.get("trade_resources", [])
	trade_resources_by_id.clear()
	for tr_var in trade_resources:
		var tr: Dictionary = tr_var
		trade_resources_by_id[str(tr["id"])] = tr

	var prov_data: Dictionary = _load_json("res://data/provinces.json")
	provinces = prov_data.get("provinces", [])
	provinces_by_id.clear()
	for p_var in provinces:
		var p: Dictionary = p_var
		provinces_by_id[str(p["id"])] = p

	var city_data: Dictionary = _load_json("res://data/cities.json")
	cities = city_data.get("cities", [])
	cities_by_id.clear()
	cities_by_province.clear()
	for p_var in provinces:
		var p: Dictionary = p_var
		cities_by_province[str(p["id"])] = []
	for c_var in cities:
		var c: Dictionary = c_var
		var cid: String = str(c["id"])
		var pid: String = str(c["province_id"])
		cities_by_id[cid] = c
		if not cities_by_province.has(pid):
			cities_by_province[pid] = []
		var plist: Array = cities_by_province[pid]
		plist.append(c)

	var gov_data: Dictionary = _load_json("res://data/governments.json")
	governments = gov_data.get("governments", [])
	governments_by_id.clear()
	for g_var in governments:
		var g: Dictionary = g_var
		governments_by_id[str(g["id"])] = g

	var law_data: Dictionary = _load_json("res://data/laws.json")
	laws = law_data.get("laws", [])
	laws_by_id.clear()
	for l_var in laws:
		var l: Dictionary = l_var
		laws_by_id[str(l["id"])] = l

	var tech_data: Dictionary = _load_json("res://data/technologies.json")
	tech_branches = tech_data.get("branches", {})
	technologies_by_id.clear()
	for branch_id_var in tech_branches.keys():
		var branch: Dictionary = tech_branches[branch_id_var]
		for tech_var in branch.get("technologies", []):
			var tech: Dictionary = tech_var
			technologies_by_id[str(tech["id"])] = tech

	var bld_data: Dictionary = _load_json("res://data/buildings.json")
	buildings = bld_data.get("buildings", [])
	buildings_by_id.clear()
	for b_var in buildings:
		var b: Dictionary = b_var
		buildings_by_id[str(b["id"])] = b

	var bio_data: Dictionary = _load_json("res://data/biomes.json")
	biomes = bio_data.get("biomes", [])
	biomes_by_id.clear()
	for bio_var in biomes:
		var bio: Dictionary = bio_var
		biomes_by_id[str(bio["id"])] = bio

	_load_map_subsystems()


func _load_map_subsystems() -> void:
	subprovinces.clear()
	subprovinces_by_id.clear()
	subprovinces_by_numeric_id.clear()
	subprovinces_by_province.clear()
	city_to_subprovince.clear()
	cities_by_subprovince.clear()
	for p_var in provinces:
		var p: Dictionary = p_var
		subprovinces_by_province[str(p["id"])] = []

	if FileAccess.file_exists("res://data/map/subprovinces.json"):
		var sub_data: Dictionary = _load_json("res://data/map/subprovinces.json")
		subprovinces = sub_data.get("subprovinces", [])
		for s_var in subprovinces:
			var s: Dictionary = s_var
			var sid: String = str(s.get("id", ""))
			var nid: int = int(s.get("numeric_id", 0))
			var pid: String = str(s.get("parent_province_id", s.get("province_id", "")))
			if sid.is_empty():
				continue
			subprovinces_by_id[sid] = s
			cities_by_subprovince[sid] = []
			if nid > 0:
				subprovinces_by_numeric_id[nid] = s
			if not subprovinces_by_province.has(pid):
				subprovinces_by_province[pid] = []
			var slist: Array = subprovinces_by_province[pid]
			slist.append(s)

			var linked_city: String = str(s.get("city_id", ""))
			if not linked_city.is_empty() and cities_by_id.has(linked_city):
				city_to_subprovince[linked_city] = sid
				(cities_by_subprovince[sid] as Array).append(cities_by_id[linked_city])

	if FileAccess.file_exists("res://data/map/road_network.json"):
		road_network_data = _load_json("res://data/map/road_network.json")
	else:
		road_network_data = {}


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		push_error("GameData: не найден файл данных: %s" % path)
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		push_error("GameData: не удалось открыть файл: %s" % path)
		return {}
	var text: String = file.get_as_text()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("GameData: ошибка парсинга JSON в %s" % path)
		return {}
	return parsed as Dictionary


func get_province(province_id: String) -> Dictionary:
	return provinces_by_id.get(province_id, {})


func get_city(city_id: String) -> Dictionary:
	return cities_by_id.get(city_id, {})


func get_province_cities(province_id: String) -> Array:
	return cities_by_province.get(province_id, [])


func get_city_subprovince_id(city_id: String) -> String:
	return str(city_to_subprovince.get(city_id, ""))


func get_subprovince_cities(sub_id: String) -> Array:
	return cities_by_subprovince.get(sub_id, [])


func get_primary_resource(resource_id: String) -> Dictionary:
	return primary_resources_by_id.get(resource_id, {})


func get_trade_resource(resource_id: String) -> Dictionary:
	return trade_resources_by_id.get(resource_id, {})


func get_government(gov_id: String) -> Dictionary:
	return governments_by_id.get(gov_id, {})


func get_law(law_id: String) -> Dictionary:
	return laws_by_id.get(law_id, {})


func get_technology(tech_id: String) -> Dictionary:
	return technologies_by_id.get(tech_id, {})


func get_tech_cost(tech: Dictionary) -> int:
	return int(tech.get("cost", tech.get("cost_knowledge", 50)))


func get_tech_order(tech: Dictionary) -> int:
	return int(tech.get("order", tech.get("tier", 1)))


func get_building(building_id: String) -> Dictionary:
	return buildings_by_id.get(building_id, {})


func get_biome(biome_id: String) -> Dictionary:
	return biomes_by_id.get(biome_id, {})


func get_subprovince(sub_id: String) -> Dictionary:
	return subprovinces_by_id.get(sub_id, {})


func get_subprovince_by_numeric_id(nid: int) -> Dictionary:
	return subprovinces_by_numeric_id.get(nid, {})


func get_province_subprovinces(province_id: String) -> Array:
	return subprovinces_by_province.get(province_id, [])
