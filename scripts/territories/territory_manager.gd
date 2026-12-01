class_name TerritoryManager
extends Node

## Manages the 15 provinces, O(1) UV ID lookup, and 7 strategic map modes.

signal province_selected(province_data: Dictionary)
signal province_hovered(province_data: Dictionary)
signal subprovince_selected(sub_data: Dictionary)
signal subprovince_hovered(sub_data: Dictionary)
signal palette_updated
signal map_mode_changed(mode_id: String)

var provinces_by_id: Dictionary = {}
var provinces_by_numeric_id: Dictionary = {}
var subprovinces_by_id: Dictionary = {}
var subprovinces_by_numeric_id: Dictionary = {}
var id_image: Image
var sub_id_image: Image
var palette_image: Image
var palette_texture: ImageTexture
var sub_palette_image: Image
var sub_palette_texture: ImageTexture
var fog_image: Image
var fog_texture: ImageTexture
var terrain_material: ShaderMaterial

var selected_numeric_id: int = 0
var hovered_numeric_id: int = 0
var selected_subprovince_id: int = 0
var hovered_subprovince_id: int = 0
var current_map_mode: String = "political"
var user_political_opacity: float = 0.42


func setup(map_config: Dictionary, t_mat: ShaderMaterial) -> void:
	terrain_material = t_mat
	_load_territories_json("res://data/map/territories.json")
	_load_subprovinces_json("res://data/map/subprovinces.json")

	var assets: Dictionary = map_config.get("assets", {})
	id_image = _load_image_raw(str(assets.get("territory_id_map", "res://assets/map/territory_id_map.png")))
	var sub_map_path: String = str(assets.get("subprovince_id_map", "res://assets/map/subprovince_id_map.png"))
	if FileAccess.file_exists(sub_map_path):
		sub_id_image = _load_image_raw(sub_map_path)
	else:
		sub_id_image = id_image

	palette_image = _load_image_raw(str(assets.get("territory_palette", "res://assets/map/territory_palette.png")))
	if palette_image == null:
		palette_image = Image.create(256, 1, false, Image.FORMAT_RGBA8)
	palette_texture = ImageTexture.create_from_image(palette_image)

	sub_palette_image = Image.create(256, 1, false, Image.FORMAT_RGBA8)
	sub_palette_texture = ImageTexture.create_from_image(sub_palette_image)

	fog_image = Image.create(256, 256, false, Image.FORMAT_RGBA8)
	fog_image.fill(Color(1.0, 1.0, 1.0, 1.0))
	fog_texture = ImageTexture.create_from_image(fog_image)

	if terrain_material != null:
		terrain_material.set_shader_parameter("subprovince_palette_tex", sub_palette_texture)
		terrain_material.set_shader_parameter("fog_mask_tex", fog_texture)
		terrain_material.set_shader_parameter("use_fog", true)
		if id_image != null:
			terrain_material.set_shader_parameter("territory_id_tex", ImageTexture.create_from_image(id_image))
		if sub_id_image != null:
			terrain_material.set_shader_parameter("subprovince_id_tex", ImageTexture.create_from_image(sub_id_image))

	if is_inside_tree():
		var gs_node: Node = get_node_or_null("/root/GameState")
		if gs_node != null:
			if not gs_node.is_connected("fog_updated", refresh_fog_mask):
				gs_node.connect("fog_updated", refresh_fog_mask)
			if not gs_node.is_connected("mini_province_captured", _on_mini_province_captured):
				gs_node.connect("mini_province_captured", _on_mini_province_captured)

	refresh_ownership_colors()
	refresh_fog_mask()


func refresh_fog_mask() -> void:
	if fog_image == null or id_image == null:
		return
	var gs_node: Node = get_node_or_null("/root/GameState") if is_inside_tree() else null
	var player_id: String = str(gs_node.get("player_country_id")) if gs_node != null else ""
	var iw: int = id_image.get_width()
	var ih: int = id_image.get_height()
	for fy in range(256):
		var py: int = clampi(int((float(fy) + 0.5) / 256.0 * float(ih)), 0, ih - 1)
		for fx in range(256):
			var px: int = clampi(int((float(fx) + 0.5) / 256.0 * float(iw)), 0, iw - 1)
			var c: Color = id_image.get_pixel(px, py)
			var val: float = 1.0
			if c.a >= 0.5:
				var nid: int = int(round(c.r * 255.0)) + int(round(c.g * 255.0)) * 256
				if nid > 0 and provinces_by_numeric_id.has(nid):
					var pid: String = str(provinces_by_numeric_id[nid].get("id", ""))
					var explored: bool = player_id.is_empty() or gs_node == null or bool(gs_node.call("is_province_explored", player_id, pid))
					val = 1.0 if explored else 0.0
			fog_image.set_pixel(fx, fy, Color(val, val, val, 1.0))
	if fog_texture != null:
		fog_texture.update(fog_image)


func _load_territories_json(path: String) -> void:
	provinces_by_id.clear()
	provinces_by_numeric_id.clear()
	if not FileAccess.file_exists(path):
		push_error("TerritoryManager: missing %s" % path)
		return
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var parsed_dict: Dictionary = parsed as Dictionary
	for p_var in parsed_dict.get("provinces", []):
		var p: Dictionary = p_var
		provinces_by_id[str(p["id"])] = p
		provinces_by_numeric_id[int(p["numeric_id"])] = p


func _on_mini_province_captured(_sub_id: String, _old_owner: String, _new_owner: String) -> void:
	refresh_ownership_colors()
	refresh_fog_mask()


func _load_subprovinces_json(path: String) -> void:
	subprovinces_by_id.clear()
	subprovinces_by_numeric_id.clear()
	if not FileAccess.file_exists(path):
		return
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return
	var parsed_dict: Dictionary = parsed as Dictionary
	for s_var in parsed_dict.get("subprovinces", []):
		var s: Dictionary = s_var
		subprovinces_by_id[str(s.get("id", ""))] = s
		subprovinces_by_numeric_id[int(s.get("numeric_id", 0))] = s


func _load_image_raw(path: String) -> Image:
	if not FileAccess.file_exists(path):
		push_error("TerritoryManager: missing image %s" % path)
		return null
	var img: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
	return img


func get_numeric_id_at_uv(uv: Vector2) -> int:
	if id_image == null:
		return 0
	if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
		return 0
	var px: int = clampi(int(floor(uv.x * float(id_image.get_width()))), 0, id_image.get_width() - 1)
	var py: int = clampi(int(floor(uv.y * float(id_image.get_height()))), 0, id_image.get_height() - 1)
	var col: Color = id_image.get_pixel(px, py)
	if col.a < 0.5:
		return 0
	var low: int = int(round(col.r * 255.0))
	var high: int = int(round(col.g * 255.0))
	return low + (high * 256)


func get_province_at_uv(uv: Vector2) -> Dictionary:
	var nid: int = get_numeric_id_at_uv(uv)
	if nid <= 0:
		return {}
	return provinces_by_numeric_id.get(nid, {})


func get_subprovince_numeric_id_at_uv(uv: Vector2) -> int:
	if sub_id_image == null:
		return get_numeric_id_at_uv(uv)
	if uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0:
		return 0
	var px: int = clampi(int(floor(uv.x * float(sub_id_image.get_width()))), 0, sub_id_image.get_width() - 1)
	var py: int = clampi(int(floor(uv.y * float(sub_id_image.get_height()))), 0, sub_id_image.get_height() - 1)
	var col: Color = sub_id_image.get_pixel(px, py)
	if col.a < 0.5:
		return 0
	var low: int = int(round(col.r * 255.0))
	var high: int = int(round(col.g * 255.0))
	return low + (high * 256)


func get_subprovince_at_uv(uv: Vector2) -> Dictionary:
	var snid: int = get_subprovince_numeric_id_at_uv(uv)
	if snid <= 0:
		return {}
	return subprovinces_by_numeric_id.get(snid, {})


func set_hovered_numeric_id(nid: int) -> void:
	if nid == hovered_numeric_id:
		return
	hovered_numeric_id = nid
	if terrain_material != null:
		terrain_material.set_shader_parameter("hovered_territory_id", hovered_numeric_id)
	province_hovered.emit(provinces_by_numeric_id.get(nid, {}))


func set_hovered_subprovince_id(snid: int) -> void:
	if snid == hovered_subprovince_id:
		return
	hovered_subprovince_id = snid
	if terrain_material != null:
		terrain_material.set_shader_parameter("hovered_subprovince_id", hovered_subprovince_id)
	subprovince_hovered.emit(subprovinces_by_numeric_id.get(snid, {}))


func set_selected_numeric_id(nid: int) -> void:
	selected_numeric_id = nid
	if terrain_material != null:
		terrain_material.set_shader_parameter("selected_territory_id", selected_numeric_id)
	province_selected.emit(provinces_by_numeric_id.get(nid, {}))
	if current_map_mode in ["diplomacy", "empire"]:
		refresh_ownership_colors()


func set_selected_subprovince_id(snid: int) -> void:
	selected_subprovince_id = snid
	if terrain_material != null:
		terrain_material.set_shader_parameter("selected_subprovince_id", selected_subprovince_id)
	subprovince_selected.emit(subprovinces_by_numeric_id.get(snid, {}))


func set_political_opacity(alpha: float) -> void:
	user_political_opacity = clampf(alpha, 0.0, 1.0)
	if terrain_material != null and current_map_mode != "biomes":
		terrain_material.set_shader_parameter("political_opacity", user_political_opacity)


func set_map_mode(mode_id: String) -> void:
	current_map_mode = mode_id
	if terrain_material != null:
		if mode_id == "biomes":
			terrain_material.set_shader_parameter("political_opacity", 0.0)
		elif mode_id == "political":
			terrain_material.set_shader_parameter("political_opacity", user_political_opacity)
		else:
			terrain_material.set_shader_parameter("political_opacity", maxf(user_political_opacity, 0.62))
	refresh_ownership_colors()
	map_mode_changed.emit(mode_id)


func refresh_ownership_colors(owners_override: Dictionary = {}) -> void:
	if palette_image == null or palette_texture == null:
		return
	var owners: Dictionary = owners_override
	var gs: Node = null
	if is_inside_tree():
		gs = get_node_or_null("/root/GameState")
	if owners.is_empty() and gs != null:
		owners = gs.get("province_owners")

	var focus_country: String = ""
	if gs != null:
		focus_country = str(gs.get("player_country_id"))
	if selected_numeric_id > 0 and provinces_by_numeric_id.has(selected_numeric_id):
		var sel_prov: Dictionary = provinces_by_numeric_id[selected_numeric_id]
		var sel_pid: String = str(sel_prov["id"])
		focus_country = str(owners.get(sel_pid, sel_pid))

	for nid_var in provinces_by_numeric_id.keys():
		var nid: int = int(nid_var)
		var prov: Dictionary = provinces_by_numeric_id[nid]
		var pid: String = str(prov["id"])
		var owner_id: String = str(owners.get(pid, pid))
		var col: Color = _compute_province_mode_color(pid, owner_id, focus_country, gs)
		palette_image.set_pixel(nid, 0, col)

	palette_texture.update(palette_image)

	if sub_palette_image != null and sub_palette_texture != null:
		var mini_owners: Dictionary = {}
		if gs != null:
			var mo_var: Variant = gs.get("mini_province_owners")
			if typeof(mo_var) == TYPE_DICTIONARY:
				mini_owners = mo_var as Dictionary
		for snid_var in subprovinces_by_numeric_id.keys():
			var snid: int = int(snid_var)
			var sub: Dictionary = subprovinces_by_numeric_id[snid]
			var sid: String = str(sub.get("id", ""))
			var parent_pid: String = str(sub.get("parent_province_id", ""))
			var sub_owner: String = str(mini_owners.get(sid, owners.get(parent_pid, parent_pid)))
			var bio_override: String = str(sub.get("dominant_biome", "")) if current_map_mode == "biomes" else ""
			var scol: Color = _compute_province_mode_color(parent_pid, sub_owner, focus_country, gs, bio_override)
			sub_palette_image.set_pixel(snid, 0, scol)
		sub_palette_texture.update(sub_palette_image)

	palette_updated.emit()


func _compute_province_mode_color(pid: String, owner_id: String, focus_country: String, gs: Node, biome_override: String = "") -> Color:
	var prov: Dictionary = provinces_by_id.get(pid, {})
	match current_map_mode:
		"diplomacy":
			if focus_country.is_empty() or gs == null:
				return Color("#CBD5E1")
			if owner_id == focus_country:
				return Color("#22C55E")
			if gs.call("are_at_war", focus_country, owner_id):
				return Color("#EF4444")
			if gs.call("are_allied", focus_country, owner_id):
				return Color("#38BDF8")
			var countries_dict: Dictionary = gs.get("countries")
			var owner_c: Dictionary = countries_dict.get(owner_id, {})
			if str(owner_c.get("vassal_of", "")) == focus_country:
				return Color("#A855F7")
			var rel: int = int(gs.call("get_relation", focus_country, owner_id))
			if rel >= 20:
				return Color("#86EFAC")
			if rel <= -20:
				return Color("#FB923C")
			return Color("#D6D3D1")

		"empire":
			if focus_country.is_empty() or gs == null:
				return Color("#94A3B8")
			if owner_id == focus_country:
				return Color("#2563EB")
			var countries_dict: Dictionary = gs.get("countries")
			var owner_c: Dictionary = countries_dict.get(owner_id, {})
			if str(owner_c.get("vassal_of", "")) == focus_country:
				return Color("#60A5FA")
			if gs.call("are_allied", focus_country, owner_id):
				return Color("#34D399")
			return Color("#94A3B8")

		"resources":
			var gd: Node = get_node_or_null("/root/GameData") if is_inside_tree() else null
			var gp: Dictionary = gd.call("get_province", pid) if gd != null else {}
			var deposits: Dictionary = gp.get("trade_resource_deposits", {})
			var best_res: String = ""
			var best_val: int = -1
			for r_var in deposits.keys():
				var val: int = int(deposits[r_var])
				if val > best_val:
					best_val = val
					best_res = str(r_var)
			match best_res:
				"gold": return Color("#FACC15")
				"silver": return Color("#E2E8F0")
				"bronze": return Color("#D97706")
				"iron": return Color("#64748B")
				"marble": return Color("#F8FAFC")
				"timber": return Color("#16A34A")
				_: return Color("#9CA3AF")

		"army":
			var score: float = float(gs.call("get_province_military_score", pid)) if gs != null else 1.0
			var t: float = clampf((score - 0.9) / 1.4, 0.0, 1.0)
			if t < 0.5:
				return Color("#FDE047").lerp(Color("#F97316"), t * 2.0)
			return Color("#F97316").lerp(Color("#DC2626"), (t - 0.5) * 2.0)

		"government":
			var countries_dict: Dictionary = gs.get("countries") if gs != null else {}
			var owner_c: Dictionary = countries_dict.get(owner_id, {})
			var gov: String = str(owner_c.get("government", "monarchy"))
			match gov:
				"monarchy": return Color("#EAB308")
				"oligarchy": return Color("#9333EA")
				"tyranny": return Color("#B91C1C")
				"democracy": return Color("#2563EB")
				"federation": return Color("#0D9488")
				_: return Color("#9CA3AF")

		"biomes":
			var bio_id: String = biome_override if not biome_override.is_empty() else str(prov.get("dominant_biome", "mediterranean_hills"))
			var gd: Node = get_node_or_null("/root/GameData") if is_inside_tree() else null
			if gd != null:
				var bio: Dictionary = gd.call("get_biome", bio_id)
				return Color.from_string(str(bio.get("color_hex", "#B8AD6E")), Color.OLIVE)
			return Color("#B8AD6E")

		_:
			var owner_prov: Dictionary = provinces_by_id.get(owner_id, prov)
			return Color.from_string(str(owner_prov.get("color_hex", "#888888")), Color.GRAY)


func get_map_mode_legend(mode_id: String) -> String:
	match mode_id:
		"political":
			return "Политическая карта: границы и цвета 15 государств Эллады"
		"diplomacy":
			return "[color=#22C55E]■[/color] Свои  [color=#38BDF8]■[/color] Союз  [color=#A855F7]■[/color] Вассал  [color=#86EFAC]■[/color] Дружба  [color=#D6D3D1]■[/color] Нейтр.  [color=#FB923C]■[/color] Вражда  [color=#EF4444]■[/color] Война"
		"empire":
			return "[color=#2563EB]■[/color] Держава  [color=#60A5FA]■[/color] Вассалы  [color=#34D399]■[/color] Союзники  [color=#94A3B8]■[/color] Прочие"
		"resources":
			return "[color=#FACC15]■[/color] Золото  [color=#E2E8F0]■[/color] Серебро  [color=#D97706]■[/color] Бронза  [color=#64748B]■[/color] Железо  [color=#F8FAFC]■[/color] Мрамор  [color=#16A34A]■[/color] Лес"
		"army":
			return "Военный потенциал и гарнизоны: [color=#FDE047]■[/color] Слабый  →  [color=#F97316]■[/color] Средний  →  [color=#DC2626]■[/color] Сильный"
		"government":
			return "[color=#EAB308]■[/color] Басилея  [color=#9333EA]■[/color] Олигархия  [color=#B91C1C]■[/color] Тирания  [color=#2563EB]■[/color] Демократия  [color=#0D9488]■[/color] Федерация"
		"biomes":
			return "[color=#A9C47A]■[/color] Прибр. равнина  [color=#8BB563]■[/color] Долина  [color=#B8AD6E]■[/color] Холмы  [color=#628B56]■[/color] Нагорье  [color=#8D7F6E]■[/color] Хребты  [color=#9CC28C]■[/color] Острова"
		_:
			return ""
