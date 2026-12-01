class_name HistoryManager
extends Node

## Manages continuous 800-400 BC campaign timeline and historical cities/landmarks.

var settlements_data: Dictionary = {}
var cities: Array = []
var capitals: Array = []
var historical_sites: Array = []


func setup() -> void:
	var path: String = "res://data/map/settlements.json"
	if not FileAccess.file_exists(path):
		push_warning("HistoryManager: settlements.json not found at %s" % path)
		return
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY:
		settlements_data = parsed as Dictionary
		cities = settlements_data.get("cities", [])
		capitals = settlements_data.get("capitals", [])
		historical_sites = settlements_data.get("historical_sites_sample", [])


func get_active_capitals(year: int) -> Array:
	var active: Array = []
	for c_var in capitals:
		var c: Dictionary = c_var
		var vf: int = int(c.get("valid_from", -800))
		var vt: int = int(c.get("valid_to", -400))
		if year >= vf and year <= vt:
			active.append(c)
	return active
