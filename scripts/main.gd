extends Control

@onready var header_panel: PanelContainer = $RootMargin/RootVBox/HeaderPanel
@onready var status_label: Label = $RootMargin/RootVBox/HeaderPanel/Margin/HBox/StatusLabel
@onready var country_list_panel: PanelContainer = $RootMargin/RootVBox/ContentHBox/CountryListPanel
@onready var countries_list: VBoxContainer = $RootMargin/RootVBox/ContentHBox/CountryListPanel/Margin/VBox/CountriesScroll/CountriesList
@onready var map_panel: PanelContainer = $RootMargin/RootVBox/ContentHBox/MapPanel
@onready var map_canvas: TextureRect = $RootMargin/RootVBox/ContentHBox/MapPanel/Margin/VBox/MapAspect/MapCanvas
@onready var country_names_overlay: Control = $RootMargin/RootVBox/ContentHBox/MapPanel/Margin/VBox/MapAspect/MapCanvas/CountryNamesOverlay
@onready var capital_marker: PanelContainer = $RootMargin/RootVBox/ContentHBox/MapPanel/Margin/VBox/MapAspect/MapCanvas/MarkerOverlay/CapitalMarker
@onready var marker_flag: TextureRect = $RootMargin/RootVBox/ContentHBox/MapPanel/Margin/VBox/MapAspect/MapCanvas/MarkerOverlay/CapitalMarker/HBox/Flag
@onready var marker_name: Label = $RootMargin/RootVBox/ContentHBox/MapPanel/Margin/VBox/MapAspect/MapCanvas/MarkerOverlay/CapitalMarker/HBox/Name
@onready var dossier_panel: PanelContainer = $RootMargin/RootVBox/ContentHBox/DossierPanel
@onready var flag_rect: TextureRect = $RootMargin/RootVBox/ContentHBox/DossierPanel/Margin/VBox/CountryHeader/FlagRect
@onready var country_name_label: Label = $RootMargin/RootVBox/ContentHBox/DossierPanel/Margin/VBox/CountryHeader/TitleVBox/CountryNameLabel
@onready var province_sub_label: Label = $RootMargin/RootVBox/ContentHBox/DossierPanel/Margin/VBox/CountryHeader/TitleVBox/ProvinceSubLabel
@onready var gov_icon: TextureRect = $RootMargin/RootVBox/ContentHBox/DossierPanel/Margin/VBox/GovCard/HBox/GovIcon
@onready var gov_info: RichTextLabel = $RootMargin/RootVBox/ContentHBox/DossierPanel/Margin/VBox/GovCard/HBox/GovInfo
@onready var pop_label: RichTextLabel = $RootMargin/RootVBox/ContentHBox/DossierPanel/Margin/VBox/StatsScroll/StatsVBox/PopCard/PopLabel
@onready var deposits_grid: GridContainer = $RootMargin/RootVBox/ContentHBox/DossierPanel/Margin/VBox/StatsScroll/StatsVBox/DepositsCard/VBox/DepositsGrid
@onready var cities_label: RichTextLabel = $RootMargin/RootVBox/ContentHBox/DossierPanel/Margin/VBox/StatsScroll/StatsVBox/CitiesCard/CitiesLabel
@onready var biome_icon: TextureRect = $RootMargin/RootVBox/ContentHBox/DossierPanel/Margin/VBox/StatsScroll/StatsVBox/TerrainCard/VBox/BiomeRow/BiomeIcon
@onready var terrain_label: RichTextLabel = $RootMargin/RootVBox/ContentHBox/DossierPanel/Margin/VBox/StatsScroll/StatsVBox/TerrainCard/VBox/BiomeRow/TerrainLabel
@onready var neighbors_row: HBoxContainer = $RootMargin/RootVBox/ContentHBox/DossierPanel/Margin/VBox/StatsScroll/StatsVBox/TerrainCard/VBox/NeighborsRow
@onready var start_map_btn: Button = $RootMargin/RootVBox/ContentHBox/DossierPanel/Margin/VBox/StartMapBtn

var _selected_country_id: String = "attica"
var _country_buttons: Dictionary = {}
var _map_country_labels: Dictionary = {}
var _territories_by_id: Dictionary = {}
var _territories_by_nid: Dictionary = {}
var _capitals_uv: Dictionary = {}
var _id_image: Image
var _map_shader_mat: ShaderMaterial


func _ready() -> void:
	_load_map_metadata()
	_setup_map_canvas()
	_populate_country_list()

	if status_label != null:
		status_label.text = "%d провинций | %d городов | %d технологий | %d построек" % [
			GameData.provinces.size(),
			GameData.cities.size(),
			GameData.technologies_by_id.size(),
			GameData.buildings.size(),
		]

	if start_map_btn != null:
		start_map_btn.pressed.connect(_on_start_map_pressed)

	_select_country("attica")
	_on_viewport_resized()
	if get_viewport() != null:
		get_viewport().size_changed.connect(_on_viewport_resized)
	_animate_intro()


func _on_viewport_resized() -> void:
	if get_viewport() == null:
		return
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 0.0:
		return
	if country_list_panel != null:
		country_list_panel.custom_minimum_size.x = clampf(vp.x * 0.21, 236.0, 350.0)
	if dossier_panel != null:
		dossier_panel.custom_minimum_size.x = clampf(vp.x * 0.26, 300.0, 440.0)
	_update_capital_marker_pos.call_deferred()
	_update_map_country_labels.call_deferred()


func _animate_intro() -> void:
	UIAnimator.animate_panel_in.call_deferred(header_panel, Vector2.ZERO, 0.24, 0.0)
	UIAnimator.animate_panel_in.call_deferred(country_list_panel, Vector2.ZERO, 0.26, 0.03)
	UIAnimator.animate_panel_in.call_deferred(map_panel, Vector2.ZERO, 0.26, 0.05)
	UIAnimator.animate_panel_in.call_deferred(dossier_panel, Vector2.ZERO, 0.26, 0.07)


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return {}
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}


func _load_tex(path: String) -> ImageTexture:
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var img: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null:
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _load_map_metadata() -> void:
	var terr_json: Dictionary = _load_json("res://data/map/territories.json")
	for p_var in terr_json.get("provinces", []):
		var p: Dictionary = p_var
		var pid: String = str(p.get("id", ""))
		var nid: int = int(p.get("numeric_id", 0))
		_territories_by_id[pid] = p
		_territories_by_nid[nid] = p

	var sett_json: Dictionary = _load_json("res://data/map/settlements.json")
	for c_var in sett_json.get("cities", []):
		var c: Dictionary = c_var
		if bool(c.get("is_capital", false)):
			var pid: String = str(c.get("province_id", ""))
			_capitals_uv[pid] = Vector2(float(c.get("u", 0.5)), float(c.get("v", 0.5)))


func _setup_map_canvas() -> void:
	if map_canvas == null:
		return
	var relief_tex: Texture2D = _load_tex("res://assets/map/albedo_relief.png")
	map_canvas.texture = relief_tex

	var id_path := ProjectSettings.globalize_path("res://assets/map/territory_id_map.png")
	if FileAccess.file_exists("res://assets/map/territory_id_map.png"):
		_id_image = Image.load_from_file(id_path)

	_map_shader_mat = ShaderMaterial.new()
	_map_shader_mat.shader = load("res://shaders/country_select_map.gdshader")
	_map_shader_mat.set_shader_parameter("albedo_relief_tex", relief_tex)
	_map_shader_mat.set_shader_parameter("water_depth_tex", _load_tex("res://assets/map/water_depth.png"))
	_map_shader_mat.set_shader_parameter("territory_id_tex", _load_tex("res://assets/map/territory_id_map.png"))
	_map_shader_mat.set_shader_parameter("territory_palette_tex", _load_tex("res://assets/map/territory_palette.png"))
	_map_shader_mat.set_shader_parameter("territory_borders_tex", _load_tex("res://assets/map/territory_borders.png"))
	_map_shader_mat.set_shader_parameter("selected_territory_id", 1)
	_map_shader_mat.set_shader_parameter("hovered_territory_id", 0)
	map_canvas.material = _map_shader_mat

	map_canvas.gui_input.connect(_on_map_gui_input)
	map_canvas.mouse_exited.connect(func() -> void:
		if _map_shader_mat != null:
			_map_shader_mat.set_shader_parameter("hovered_territory_id", 0)
	)
	map_canvas.resized.connect(func() -> void:
		_update_capital_marker_pos()
		_update_map_country_labels()
	)
	_build_map_country_labels()


func _build_map_country_labels() -> void:
	if country_names_overlay == null:
		return
	for ch in country_names_overlay.get_children():
		ch.queue_free()
	_map_country_labels.clear()
	for p_var in GameData.provinces:
		var p: Dictionary = p_var
		var pid: String = str(p.get("id", ""))
		var lbl := Label.new()
		lbl.text = str(p.get("country_name", pid))
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.03, 0.04, 0.95))
		lbl.add_theme_constant_override("outline_size", 4)
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		country_names_overlay.add_child(lbl)
		_map_country_labels[pid] = lbl
	_update_map_country_labels()


func _update_map_country_labels() -> void:
	if map_canvas == null or map_canvas.size.x <= 1.0:
		return
	var canvas_sz: Vector2 = map_canvas.size
	var fsize: int = 10 if canvas_sz.x < 460.0 else 12
	var placed: Array[Rect2] = []

	# Reserve CapitalMarker box first so country labels never collide with selected capital badge
	if capital_marker != null and capital_marker.visible:
		var cap_sz: Vector2 = capital_marker.get_combined_minimum_size()
		placed.append(Rect2(capital_marker.position - Vector2(4, 4), cap_sz + Vector2(8, 8)))

	var pids: Array[String] = []
	for pid_var in _map_country_labels.keys():
		pids.append(str(pid_var))
	pids.sort_custom(func(a: String, b: String) -> bool:
		return a == "attica" or a < b
	)

	var offsets := [
		Vector2(0, 0),
		Vector2(0, -14),
		Vector2(0, 14),
		Vector2(-16, -8),
		Vector2(16, -8),
		Vector2(-16, 12),
		Vector2(16, 12),
	]

	for pid in pids:
		var lbl: Label = _map_country_labels[pid] as Label
		if lbl == null:
			continue
		if pid == _selected_country_id:
			lbl.visible = false
			continue
		lbl.add_theme_font_size_override("font_size", fsize)
		lbl.add_theme_color_override("font_color", Color(0.92, 0.90, 0.84, 0.92))
		var uv: Vector2 = _capitals_uv.get(pid, Vector2(0.5, 0.5))
		var base_center := Vector2(uv.x * canvas_sz.x, uv.y * canvas_sz.y) - Vector2(0.0, 12.0)
		var lsz: Vector2 = lbl.get_combined_minimum_size()

		var chosen_ok := false
		var chosen_pos := Vector2.ZERO
		for off in offsets:
			var cand_pos: Vector2 = base_center + off - lsz * 0.5
			cand_pos.x = clampf(cand_pos.x, 4.0, maxf(4.0, canvas_sz.x - lsz.x - 4.0))
			cand_pos.y = clampf(cand_pos.y, 4.0, maxf(4.0, canvas_sz.y - lsz.y - 4.0))
			var cand_r := Rect2(cand_pos - Vector2(3, 2), lsz + Vector2(6, 4))
			var overlap := false
			for pr in placed:
				if cand_r.intersects(pr):
					overlap = true
					break
			if not overlap:
				chosen_pos = cand_pos
				placed.append(cand_r)
				chosen_ok = true
				break

		lbl.visible = chosen_ok
		if chosen_ok:
			lbl.position = chosen_pos


func _sample_territory_nid_at_uv(uv: Vector2) -> int:
	if _id_image == null:
		return 0
	var w: int = _id_image.get_width()
	var h: int = _id_image.get_height()
	var px: int = clampi(int(uv.x * float(w)), 0, w - 1)
	var py: int = clampi(int(uv.y * float(h)), 0, h - 1)
	var c: Color = _id_image.get_pixel(px, py)
	if c.a < 0.5:
		return 0
	return int(round(c.r * 255.0)) + int(round(c.g * 255.0)) * 256


func _on_map_gui_input(event: InputEvent) -> void:
	if map_canvas == null or map_canvas.size.x <= 1.0 or map_canvas.size.y <= 1.0:
		return
	if event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		var uv: Vector2 = mm.position / map_canvas.size
		var nid: int = _sample_territory_nid_at_uv(uv)
		if _map_shader_mat != null:
			_map_shader_mat.set_shader_parameter("hovered_territory_id", nid)
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			var uv: Vector2 = mb.position / map_canvas.size
			var nid: int = _sample_territory_nid_at_uv(uv)
			if _territories_by_nid.has(nid):
				var t: Dictionary = _territories_by_nid[nid]
				_select_country(str(t.get("id", "attica")))


func _populate_country_list() -> void:
	if countries_list == null:
		return
	for child in countries_list.get_children():
		child.queue_free()
	_country_buttons.clear()

	for p_var in GameData.provinces:
		var p: Dictionary = p_var
		var pid: String = str(p.get("id", ""))
		var btn: Button = Button.new()
		btn.toggle_mode = true
		btn.theme_type_variation = &"NavButton"
		btn.custom_minimum_size = Vector2(0, 54)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var hbox := HBoxContainer.new()
		hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_theme_constant_override("separation", 10)

		var margin := MarginContainer.new()
		margin.set_anchors_preset(Control.PRESET_FULL_RECT)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		margin.add_theme_constant_override("margin_left", 10)
		margin.add_theme_constant_override("margin_right", 10)
		margin.add_theme_constant_override("margin_top", 6)
		margin.add_theme_constant_override("margin_bottom", 6)

		var flag := TextureRect.new()
		flag.custom_minimum_size = Vector2(38, 38)
		flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flag.texture = GameAssets.get_country_flag(pid)
		hbox.add_child(flag)

		var text_vbox := VBoxContainer.new()
		text_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		text_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		text_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_vbox.add_theme_constant_override("separation", 1)

		var name_lbl := Label.new()
		name_lbl.text = str(p.get("country_name", pid))
		name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_vbox.add_child(name_lbl)

		var sub_lbl := Label.new()
		sub_lbl.theme_type_variation = &"MutedLabel"
		sub_lbl.text = "%s • %s" % [str(p.get("province_name", "")), str(p.get("capital", ""))]
		sub_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text_vbox.add_child(sub_lbl)
		hbox.add_child(text_vbox)

		var gov_id: String = str(p.get("starting_government", "monarchy"))
		var gov_tex := TextureRect.new()
		gov_tex.custom_minimum_size = Vector2(26, 26)
		gov_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		gov_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		gov_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gov_tex.texture = GameAssets.get_government_icon(gov_id)
		hbox.add_child(gov_tex)

		margin.add_child(hbox)
		btn.add_child(margin)
		btn.pressed.connect(_select_country.bind(pid))
		countries_list.add_child(btn)
		_country_buttons[pid] = btn


func _select_country(country_id: String) -> void:
	_selected_country_id = country_id
	for pid_var in _country_buttons.keys():
		var b: Button = _country_buttons[pid_var] as Button
		if b != null:
			b.set_pressed_no_signal(str(pid_var) == country_id)

	var terr: Dictionary = _territories_by_id.get(country_id, {})
	var nid: int = int(terr.get("numeric_id", 1))
	if _map_shader_mat != null:
		_map_shader_mat.set_shader_parameter("selected_territory_id", nid)

	_update_capital_marker_pos()
	_update_map_country_labels()
	_refresh_dossier(country_id)


func _update_capital_marker_pos() -> void:
	if capital_marker == null or map_canvas == null:
		return
	var uv: Vector2 = _capitals_uv.get(_selected_country_id, Vector2(0.5, 0.5))
	var prov: Dictionary = GameData.get_province(_selected_country_id)
	if marker_flag != null:
		marker_flag.texture = GameAssets.get_country_flag(_selected_country_id)
	if marker_name != null:
		marker_name.text = str(prov.get("capital", _selected_country_id))
	var pos: Vector2 = Vector2(uv.x * map_canvas.size.x, uv.y * map_canvas.size.y)
	var m_sz: Vector2 = capital_marker.get_combined_minimum_size()
	capital_marker.position = Vector2(
		clampf(pos.x - m_sz.x * 0.5, 4.0, maxf(4.0, map_canvas.size.x - m_sz.x - 4.0)),
		clampf(pos.y - m_sz.y - 8.0, 4.0, maxf(4.0, map_canvas.size.y - m_sz.y - 4.0))
	)


func _refresh_dossier(country_id: String) -> void:
	var prov: Dictionary = GameData.get_province(country_id)
	var terr: Dictionary = _territories_by_id.get(country_id, {})
	if prov.is_empty():
		return

	flag_rect.texture = GameAssets.get_country_flag(country_id)
	country_name_label.text = str(prov.get("country_name", country_id))
	province_sub_label.text = "Провинция: %s  •  Столица: %s" % [
		str(prov.get("province_name", "")),
		str(prov.get("capital", ""))
	]

	var gov_id: String = str(prov.get("starting_government", "monarchy"))
	var gov: Dictionary = GameData.get_government(gov_id)
	gov_icon.texture = GameAssets.get_government_icon(gov_id)
	gov_info.text = "[b]%s[/b]\n[color=#9aa3ad]Стартовая форма правления[/color]" % str(gov.get("name", gov_id))

	var pop: Dictionary = prov.get("starting_population", {})
	var citizens: int = int(pop.get("citizens", 1000))
	var senators: int = int(pop.get("senators", 15))
	var slaves: int = int(pop.get("slaves_foreigners", 100))
	pop_label.text = (
		"[b]Население на старте[/b]\n"
		+ "Граждане: [color=#e8c97e]%d[/color]   |   Сенаторы: [color=#759bd6]%d[/color]   |   Рабы/Иноземцы: [color=#d98a64]%d[/color]" % [
			citizens, senators, slaves
		]
	)

	for child in deposits_grid.get_children():
		child.queue_free()
	var deposits: Dictionary = prov.get("trade_resource_deposits", {})
	var res_names := _get_resource_names_map()
	if deposits.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.theme_type_variation = &"MutedLabel"
		empty_lbl.text = "Нет природных залежей"
		deposits_grid.add_child(empty_lbl)
	else:
		for rid_var in deposits.keys():
			var rid: String = str(rid_var)
			var val: int = int(deposits[rid_var])
			var item := HBoxContainer.new()
			item.add_theme_constant_override("separation", 8)
			var icon := TextureRect.new()
			icon.custom_minimum_size = Vector2(28, 28)
			icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			icon.texture = GameAssets.get_resource_icon(rid)
			item.add_child(icon)
			var lbl := Label.new()
			lbl.text = "%s (%d)" % [str(res_names.get(rid, rid)), val]
			item.add_child(lbl)
			deposits_grid.add_child(item)

	var prov_cities: Array = GameData.get_province_cities(country_id)
	var city_lines: PackedStringArray = PackedStringArray()
	var total_slots: int = 0
	for c_var in prov_cities:
		var c: Dictionary = c_var
		var slots: int = int(c.get("slots", 3))
		total_slots += slots
		var role: String = "Столица" if bool(c.get("is_capital", false)) else "Полис"
		var coast: String = "Прибрежный" if bool(c.get("is_coastal", false)) else "Внутренний"
		city_lines.append("• [b]%s[/b] (%s, %s, %d сл.)" % [str(c.get("name", "")), role, coast, slots])
	cities_label.text = "[b]Города (%d) • Всего слотов: %d[/b]\n%s" % [
		prov_cities.size(), total_slots, "\n".join(city_lines)
	]

	var bio_id: String = str(terr.get("dominant_biome", "mediterranean_hills"))
	var bio: Dictionary = GameData.get_biome(bio_id)
	var stats: Dictionary = terr.get("terrain_stats", {})
	if biome_icon != null:
		biome_icon.texture = GameAssets.get_biome_icon(bio_id)
		biome_icon.tooltip_text = GameAssets.format_biome_tooltip(bio_id)
	terrain_label.text = (
		"[b]%s[/b]\n" % str(bio.get("name", bio_id))
		+ "Плодородие: [color=#e8c97e]%.0f%%[/color]" % (float(stats.get("fertility", 0.5)) * 100.0)
	)

	if neighbors_row != null:
		for ch in neighbors_row.get_children():
			ch.queue_free()
		for n_var in prov.get("neighbors", []):
			var nid: String = str(n_var)
			var np: Dictionary = GameData.get_province(nid)
			var nbtn := TextureButton.new()
			nbtn.custom_minimum_size = Vector2(36, 36)
			nbtn.ignore_texture_size = true
			nbtn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
			nbtn.texture_normal = GameAssets.get_country_flag(nid)
			nbtn.tooltip_text = str(np.get("country_name", nid))
			nbtn.pressed.connect(_select_country.bind(nid))
			neighbors_row.add_child(nbtn)


func _get_resource_names_map() -> Dictionary:
	var out: Dictionary = {}
	for r_var in GameData.primary_resources:
		var r: Dictionary = r_var
		out[str(r.get("id", ""))] = str(r.get("name", ""))
	for r_var in GameData.trade_resources:
		var r: Dictionary = r_var
		out[str(r.get("id", ""))] = str(r.get("name", ""))
	return out


func _on_start_map_pressed() -> void:
	GameState.start_new_game(_selected_country_id)
	get_tree().change_scene_to_file("res://scenes/ui/loading_screen.tscn")
