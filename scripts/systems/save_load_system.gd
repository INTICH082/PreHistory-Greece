class_name SaveLoadSystem
extends RefCounted

## Handles saving and loading full campaign state to/from user://saves/*.json.

const SAVES_DIR := "user://saves"
const SAVE_VERSION := 2


static func _ensure_dir() -> void:
	if not DirAccess.dir_exists_absolute(SAVES_DIR):
		DirAccess.make_dir_recursive_absolute(SAVES_DIR)


static func sanitize_slot_name(raw_name: String) -> String:
	var out: String = ""
	for i in range(raw_name.length()):
		var ch: String = raw_name.substr(i, 1)
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
			out += ch
	return out if not out.is_empty() else "save_%d" % int(Time.get_unix_time_from_system())


static func get_slot_path(slot_name: String) -> String:
	return "%s/%s.json" % [SAVES_DIR, sanitize_slot_name(slot_name)]


static func save_game(slot_name: String, state: Node) -> Dictionary:
	_ensure_dir()
	var safe_slot: String = sanitize_slot_name(slot_name)
	var player_id: String = str(state.get("player_country_id"))
	var prov: Dictionary = GameData.get_province(player_id)
	var dt: Dictionary = Time.get_datetime_dict_from_system()
	var stamp: String = "%04d-%02d-%02d %02d:%02d" % [
		int(dt.get("year", 2026)), int(dt.get("month", 1)), int(dt.get("day", 1)),
		int(dt.get("hour", 0)), int(dt.get("minute", 0))
	]

	var payload: Dictionary = {
		"version": SAVE_VERSION,
		"slot": safe_slot,
		"saved_at": stamp,
		"unix_time": int(Time.get_unix_time_from_system()),
		"player_country_id": player_id,
		"player_country_name": str(prov.get("country_name", player_id)),
		"current_turn": int(state.get("current_turn")),
		"current_year": int(state.get("current_year")),
		"is_game_active": bool(state.get("is_game_active")),
		"_next_army_seq": int(state.get("_next_army_seq")),
		"_next_general_seq": int(state.get("_next_general_seq")),
		"countries": state.get("countries"),
		"province_owners": state.get("province_owners"),
		"mini_province_owners": state.get("mini_province_owners"),
		"mini_province_capture_progress": state.get("mini_province_capture_progress"),
		"armies": state.get("armies"),
		"generals": state.get("generals"),
		"city_buildings": state.get("city_buildings"),
		"city_construction_queue": state.get("city_construction_queue"),
		"province_buildings": state.get("province_buildings"),
		"active_wars": state.get("active_wars"),
		"trade_deals": state.get("trade_deals"),
		"explored_provinces": state.get("explored_provinces"),
		"explored_subprovinces": state.get("explored_subprovinces"),
		"turn_events_log": state.get("turn_events_log"),
		"battle_reports": state.get("battle_reports"),
	}

	var path: String = "%s/%s.json" % [SAVES_DIR, safe_slot]
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return {"ok": false, "reason": "Не удалось открыть файл сохранения"}
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	state.set("is_dirty_unsaved", false)
	return {"ok": true, "slot": safe_slot, "path": path}


static func load_game(slot_name: String, state: Node) -> Dictionary:
	var path: String = get_slot_path(slot_name)
	if not FileAccess.file_exists(path):
		return {"ok": false, "reason": "Файл сохранения не найден"}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {"ok": false, "reason": "Не удалось прочитать файл сохранения"}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "Повреждённый файл сохранения"}
	var data: Dictionary = parsed as Dictionary

	state.set("current_turn", int(data.get("current_turn", 1)))
	state.set("current_year", int(data.get("current_year", -800)))
	state.set("player_country_id", str(data.get("player_country_id", "attica")))
	state.set("is_game_active", bool(data.get("is_game_active", true)))
	state.set("_next_army_seq", int(data.get("_next_army_seq", 1)))
	state.set("_next_general_seq", int(data.get("_next_general_seq", 1)))
	state.set("countries", (data.get("countries", {}) as Dictionary).duplicate(true))
	state.set("province_owners", (data.get("province_owners", {}) as Dictionary).duplicate(true))
	state.set("mini_province_owners", (data.get("mini_province_owners", {}) as Dictionary).duplicate(true))
	state.set("mini_province_capture_progress", (data.get("mini_province_capture_progress", {}) as Dictionary).duplicate(true))
	state.set("armies", (data.get("armies", {}) as Dictionary).duplicate(true))
	state.set("generals", (data.get("generals", {}) as Dictionary).duplicate(true))
	state.set("city_buildings", (data.get("city_buildings", {}) as Dictionary).duplicate(true))
	state.set("city_construction_queue", (data.get("city_construction_queue", {}) as Dictionary).duplicate(true))
	state.set("province_buildings", (data.get("province_buildings", {}) as Dictionary).duplicate(true))
	state.set("active_wars", (data.get("active_wars", []) as Array).duplicate(true))
	state.set("trade_deals", (data.get("trade_deals", []) as Array).duplicate(true))

	var exp_raw: Dictionary = data.get("explored_provinces", {})
	var exp_clean: Dictionary = {}
	for k_var in exp_raw.keys():
		var arr: Array[String] = []
		for item in (exp_raw[k_var] as Array):
			arr.append(str(item))
		exp_clean[str(k_var)] = arr
	state.set("explored_provinces", exp_clean)

	var exp_sub_raw: Variant = data.get("explored_subprovinces", null)
	var exp_sub_clean: Dictionary = {}
	if typeof(exp_sub_raw) == TYPE_DICTIONARY:
		for k_var in (exp_sub_raw as Dictionary).keys():
			var sarr: Array[String] = []
			for item in ((exp_sub_raw as Dictionary)[k_var] as Array):
				sarr.append(str(item))
			exp_sub_clean[str(k_var)] = sarr
	state.set("explored_subprovinces", exp_sub_clean)

	state.set("turn_events_log", (data.get("turn_events_log", []) as Array).duplicate(true))
	state.set("battle_reports", (data.get("battle_reports", []) as Array).duplicate(true))
	state.set("ai_turn_actions", [])
	state.set("is_dirty_unsaved", false)
	if state.has_method("ensure_all_countries_senate"):
		state.call("ensure_all_countries_senate")

	state.emit_signal("armies_updated")
	if state.has_signal("generals_updated"):
		state.emit_signal("generals_updated")
	state.emit_signal("fog_updated")
	state.emit_signal("turn_changed", int(state.get("current_turn")), int(state.get("current_year")))
	return {"ok": true, "slot": str(data.get("slot", slot_name))}


static func list_saves() -> Array[Dictionary]:
	_ensure_dir()
	var out: Array[Dictionary] = []
	var dir: DirAccess = DirAccess.open(SAVES_DIR)
	if dir == null:
		return out
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while not fname.is_empty():
		if not dir.current_is_dir() and fname.ends_with(".json"):
			var fpath: String = "%s/%s" % [SAVES_DIR, fname]
			var f: FileAccess = FileAccess.open(fpath, FileAccess.READ)
			if f != null:
				var parsed: Variant = JSON.parse_string(f.get_as_text())
				f.close()
				if typeof(parsed) == TYPE_DICTIONARY:
					var d: Dictionary = parsed as Dictionary
					out.append({
						"slot": fname.get_basename(),
						"country_id": str(d.get("player_country_id", "")),
						"country_name": str(d.get("player_country_name", "")),
						"turn": int(d.get("current_turn", 1)),
						"year": int(d.get("current_year", -800)),
						"saved_at": str(d.get("saved_at", "")),
						"unix_time": int(d.get("unix_time", 0)),
					})
		fname = dir.get_next()
	dir.list_dir_end()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("unix_time", 0)) > int(b.get("unix_time", 0))
	)
	return out


static func delete_save(slot_name: String) -> bool:
	var path: String = get_slot_path(slot_name)
	if FileAccess.file_exists(path):
		return DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK
	return false


static func get_latest_save_slot() -> String:
	var saves: Array[Dictionary] = list_saves()
	if saves.is_empty():
		return ""
	return str(saves[0].get("slot", ""))
