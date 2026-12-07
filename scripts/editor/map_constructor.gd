class_name MapConstructorController
extends Node

## Interactive Map Constructor for PreHistory: Greece.
## Supports PBR biome material painting, 3D building asset placement/editing,
## nature prop scatter brushes, real-time terrain sculpting, Hoplite army spawning,
## Undo/Redo, Sun lighting presets, and saving/loading custom maps.

signal constructor_closed(return_to_menu: bool)
signal toast_requested(message: String, is_error: bool)

const CUSTOM_MAPS_DIR := "user://custom_maps"
const ACTIVE_MAP_PTR := "user://custom_maps/_active_map.txt"

const BiomePackType = preload("res://scripts/terrain/biome_material_pack.gd")
const PropScatterType = preload("res://scripts/terrain/prop_scatter_manager.gd")
const PlacedBuildingsType = preload("res://scripts/world/placed_buildings_manager.gd")
const BuildingLibType = preload("res://scripts/world/building_assets_library.gd")
const ArmyManagerType = preload("res://scripts/world/army_manager.gd")

enum Tab { MATERIALS, BUILDINGS, PROPS, TERRAIN, ARMY }

var world_manager: Node
var camera: MapCamera
var coords: MapCoordinates
var terrain_manager: TerrainManager
var territory_manager: TerritoryManager
var biome_pack: BiomePackType
var prop_scatter: PropScatterType
var placed_buildings: PlacedBuildingsType
var army_manager: ArmyManagerType
var terrain_material: ShaderMaterial
var ocean_material: ShaderMaterial
var sun_light: DirectionalLight3D
var ui_layer: CanvasLayer
var map_config: Dictionary = {}

var is_active: bool = false
var _launched_from_menu: bool = false
var _active_tab: int = Tab.MATERIALS

# Material brush state
var _mat_slot: int = 0 # 0..5, or -1 for smooth
var _brush_radius_uv: float = 0.024
var _brush_strength: float = 0.65
var _brush_softness: float = 0.65
var _uv_scale: float = 38.0

# Building tool state
var _bld_mode: String = "place" # place, select, delete
var _bld_type: String = "acropolis"
var _bld_rot_deg: float = 0.0
var _bld_scale: float = 1.0
var _dragging_bld_id: String = ""

# Props tool state
var _prop_mode: String = "scatter" # scatter, single, erase
var _prop_type: String = "olive"
var _prop_density: int = 5
var _prop_min_scale: float = 0.85
var _prop_max_scale: float = 1.25

# Terrain sculpt state
var _sculpt_mode: String = "raise" # raise, lower, smooth, flatten
var _sculpt_strength_m: float = 65.0
var _flatten_target_m: float = 120.0
var _terrain_modified: bool = false

# Army tool state
var _army_mode: String = "spawn" # spawn, move, delete
var _army_country_id: String = "sparta"
var _army_strength: int = 1200
var _army_with_general: bool = true
var _dragging_army_id: String = ""

# Stroke & Undo/Redo state
var _is_painting: bool = false
var _last_paint_uv: Vector2 = Vector2(-1.0, -1.0)
var _undo_stack: Array[Dictionary] = []
var _redo_stack: Array[Dictionary] = []
var _pending_terrain_patch: Dictionary = {}

# Preserved game state when toggling from live campaign
var _prev_political_opacity: float = 0.42
var _prev_map_mode: String = "political"
var _show_politics: bool = false
var _show_borders: bool = true

# UI references
var _root_ui: Control
var _top_bar: PanelContainer
var _left_palette: PanelContainer
var _tab_content: VBoxContainer
var _map_name_edit: LineEdit
var _load_popup: PanelContainer
var _load_list_vbox: VBoxContainer
var _btn_undo: Button
var _btn_redo: Button
var _btn_politics: Button
var _btn_borders: Button
var _tab_buttons: Array[Button] = []
var _rot_slider: HSlider
var _scale_slider: HSlider
var _rot_val_lbl: Label
var _scale_val_lbl: Label


func setup(refs: Dictionary) -> void:
	world_manager = refs.get("world_manager")
	camera = refs.get("camera") as MapCamera
	coords = refs.get("coords") as MapCoordinates
	terrain_manager = refs.get("terrain_manager") as TerrainManager
	territory_manager = refs.get("territory_manager") as TerritoryManager
	biome_pack = refs.get("biome_pack") as BiomePackType
	prop_scatter = refs.get("prop_scatter") as PropScatterType
	placed_buildings = refs.get("placed_buildings") as PlacedBuildingsType
	army_manager = refs.get("army_manager") as ArmyManagerType
	terrain_material = refs.get("terrain_material") as ShaderMaterial
	ocean_material = refs.get("ocean_material") as ShaderMaterial
	sun_light = refs.get("sun_light") as DirectionalLight3D
	ui_layer = refs.get("ui_layer") as CanvasLayer
	map_config = refs.get("map_config", {})

	_build_ui()
	_root_ui.visible = false


func open(from_menu: bool = false) -> void:
	_launched_from_menu = from_menu
	is_active = true
	if _root_ui != null:
		_root_ui.visible = true

	if territory_manager != null:
		_prev_political_opacity = territory_manager.user_political_opacity
		_prev_map_mode = territory_manager.current_map_mode
		territory_manager.set_hovered_numeric_id(0)
		territory_manager.set_hovered_subprovince_id(0)
		territory_manager.set_selected_numeric_id(0)
		territory_manager.set_selected_subprovince_id(0)
		_show_politics = false
		_sync_politics_and_borders()

	if terrain_material != null:
		terrain_material.set_shader_parameter("use_fog", false)
	if ocean_material != null:
		ocean_material.set_shader_parameter("use_fog", false)
	if prop_scatter != null:
		prop_scatter.set_ignore_fog(true)
	if placed_buildings != null:
		placed_buildings.set_ignore_fog(true)
	if army_manager != null:
		army_manager.set_ignore_fog(true)
		army_manager.sync_armies()

	_update_brush_shader(Vector2(-1.0, -1.0), false)
	_select_tab(_active_tab)


func close() -> void:
	is_active = false
	_is_painting = false
	_dragging_bld_id = ""
	_dragging_army_id = ""
	if _root_ui != null:
		_root_ui.visible = false
	if _load_popup != null:
		_load_popup.visible = false

	_update_brush_shader(Vector2(-1.0, -1.0), false)
	if placed_buildings != null:
		placed_buildings.set_selected("")

	if not _launched_from_menu:
		if terrain_material != null:
			terrain_material.set_shader_parameter("use_fog", true)
			terrain_material.set_shader_parameter("border_opacity", 0.92)
			terrain_material.set_shader_parameter("sub_border_opacity", 0.48)
		if ocean_material != null:
			ocean_material.set_shader_parameter("use_fog", true)
		if prop_scatter != null:
			prop_scatter.set_ignore_fog(false)
		if placed_buildings != null:
			placed_buildings.set_ignore_fog(false)
		if army_manager != null:
			army_manager.set_ignore_fog(false)
			army_manager.sync_armies()
		if territory_manager != null:
			territory_manager.set_political_opacity(_prev_political_opacity)
			territory_manager.set_map_mode(_prev_map_mode)

	constructor_closed.emit(_launched_from_menu)


func _build_ui() -> void:
	if ui_layer == null:
		return
	_root_ui = Control.new()
	_root_ui.name = "MapConstructorUI"
	_root_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_layer.add_child(_root_ui)

	_build_top_bar()
	_build_left_palette()
	_build_load_popup()


func _build_top_bar() -> void:
	_top_bar = PanelContainer.new()
	_top_bar.anchor_left = 0.0
	_top_bar.anchor_right = 1.0
	_top_bar.anchor_top = 0.0
	_top_bar.anchor_bottom = 0.0
	_top_bar.offset_bottom = 54.0
	_top_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	_root_ui.add_child(_top_bar)

	var mg := MarginContainer.new()
	mg.add_theme_constant_override("margin_left", 12)
	mg.add_theme_constant_override("margin_right", 12)
	mg.add_theme_constant_override("margin_top", 6)
	mg.add_theme_constant_override("margin_bottom", 6)
	_top_bar.add_child(mg)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	mg.add_child(hb)

	var title := Label.new()
	title.text = "КОНСТРУКТОР КАРТЫ"
	title.theme_type_variation = &"SectionHeader"
	hb.add_child(title)

	_map_name_edit = LineEdit.new()
	_map_name_edit.text = "custom_greece"
	_map_name_edit.placeholder_text = "Имя карты..."
	_map_name_edit.custom_minimum_size = Vector2(150, 0)
	hb.add_child(_map_name_edit)

	var save_btn := Button.new()
	save_btn.text = "Сохранить"
	save_btn.theme_type_variation = &"PrimaryButton"
	save_btn.pressed.connect(_on_save_pressed)
	hb.add_child(save_btn)

	var load_btn := Button.new()
	load_btn.text = "Карты..."
	load_btn.pressed.connect(_open_load_popup)
	hb.add_child(load_btn)

	hb.add_child(VSeparator.new())

	_btn_undo = Button.new()
	_btn_undo.text = "Отмена"
	_btn_undo.tooltip_text = "Отменить (Ctrl+Z)"
	_btn_undo.pressed.connect(undo)
	hb.add_child(_btn_undo)

	_btn_redo = Button.new()
	_btn_redo.text = "Повтор"
	_btn_redo.tooltip_text = "Повторить (Ctrl+Y)"
	_btn_redo.pressed.connect(redo)
	hb.add_child(_btn_redo)

	hb.add_child(VSeparator.new())

	_btn_politics = Button.new()
	_btn_politics.text = "Политика"
	_btn_politics.toggle_mode = true
	_btn_politics.button_pressed = false
	_btn_politics.toggled.connect(func(on: bool) -> void:
		_show_politics = on
		_sync_politics_and_borders()
	)
	hb.add_child(_btn_politics)

	_btn_borders = Button.new()
	_btn_borders.text = "Границы"
	_btn_borders.toggle_mode = true
	_btn_borders.button_pressed = true
	_btn_borders.toggled.connect(func(on: bool) -> void:
		_show_borders = on
		_sync_politics_and_borders()
	)
	hb.add_child(_btn_borders)

	var props_chk := Button.new()
	props_chk.text = "Природа"
	props_chk.toggle_mode = true
	props_chk.button_pressed = true
	props_chk.toggled.connect(func(on: bool) -> void:
		if prop_scatter != null:
			prop_scatter.visible = on
	)
	hb.add_child(props_chk)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(spacer)

	var sun_lbl := Label.new()
	sun_lbl.text = "Солнце:"
	hb.add_child(sun_lbl)

	var sun_slider := HSlider.new()
	sun_slider.custom_minimum_size = Vector2(96, 0)
	sun_slider.min_value = 0.0
	sun_slider.max_value = 1.0
	sun_slider.step = 0.02
	sun_slider.value = 0.45
	sun_slider.tooltip_text = "Время суток / угол освещения"
	sun_slider.value_changed.connect(_on_sun_time_changed)
	hb.add_child(sun_slider)

	var exit_btn := Button.new()
	exit_btn.text = "Закрыть конструктор"
	exit_btn.pressed.connect(close)
	hb.add_child(exit_btn)


func _build_left_palette() -> void:
	_left_palette = PanelContainer.new()
	_left_palette.anchor_left = 0.0
	_left_palette.anchor_top = 0.0
	_left_palette.anchor_bottom = 1.0
	_left_palette.offset_left = 12.0
	_left_palette.offset_top = 64.0
	_left_palette.offset_right = 342.0
	_left_palette.offset_bottom = -46.0
	_left_palette.mouse_filter = Control.MOUSE_FILTER_STOP
	_root_ui.add_child(_left_palette)

	var mg := MarginContainer.new()
	mg.add_theme_constant_override("margin_left", 10)
	mg.add_theme_constant_override("margin_right", 10)
	mg.add_theme_constant_override("margin_top", 10)
	mg.add_theme_constant_override("margin_bottom", 10)
	_left_palette.add_child(mg)

	var root_vb := VBoxContainer.new()
	root_vb.add_theme_constant_override("separation", 8)
	mg.add_child(root_vb)

	var tabs_grid := GridContainer.new()
	tabs_grid.columns = 3
	tabs_grid.add_theme_constant_override("h_separation", 4)
	tabs_grid.add_theme_constant_override("v_separation", 4)
	root_vb.add_child(tabs_grid)

	_tab_buttons.clear()
	var tab_names := ["Материалы", "Строения", "Природа", "Рельеф", "Армия"]
	for i in range(tab_names.size()):
		var b := Button.new()
		b.text = tab_names[i]
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 12)
		b.pressed.connect(_select_tab.bind(i))
		tabs_grid.add_child(b)
		_tab_buttons.append(b)

	root_vb.add_child(HSeparator.new())

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vb.add_child(scroll)

	_tab_content = VBoxContainer.new()
	_tab_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tab_content.add_theme_constant_override("separation", 8)
	scroll.add_child(_tab_content)


func _build_load_popup() -> void:
	_load_popup = PanelContainer.new()
	_load_popup.visible = false
	_load_popup.anchor_left = 0.5
	_load_popup.anchor_right = 0.5
	_load_popup.anchor_top = 0.5
	_load_popup.anchor_bottom = 0.5
	_load_popup.offset_left = -220.0
	_load_popup.offset_right = 220.0
	_load_popup.offset_top = -200.0
	_load_popup.offset_bottom = 200.0
	_load_popup.mouse_filter = Control.MOUSE_FILTER_STOP
	_root_ui.add_child(_load_popup)

	var mg := MarginContainer.new()
	mg.add_theme_constant_override("margin_left", 14)
	mg.add_theme_constant_override("margin_right", 14)
	mg.add_theme_constant_override("margin_top", 12)
	mg.add_theme_constant_override("margin_bottom", 12)
	_load_popup.add_child(mg)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 8)
	mg.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var lbl := Label.new()
	lbl.text = "Сохранённые карты"
	lbl.theme_type_variation = &"SectionHeader"
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(lbl)
	var close_b := Button.new()
	close_b.text = "X"
	close_b.pressed.connect(func() -> void: _load_popup.visible = false)
	hdr.add_child(close_b)

	vb.add_child(HSeparator.new())

	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vb.add_child(sc)

	_load_list_vbox = VBoxContainer.new()
	_load_list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_load_list_vbox.add_theme_constant_override("separation", 6)
	sc.add_child(_load_list_vbox)

	var reset_btn := Button.new()
	reset_btn.text = "Сбросить карту к исходной Греции"
	reset_btn.pressed.connect(_reset_to_default_map)
	vb.add_child(reset_btn)


func _select_tab(tab_idx: int) -> void:
	_active_tab = tab_idx
	for i in range(_tab_buttons.size()):
		_tab_buttons[i].set_pressed_no_signal(i == tab_idx)

	for ch in _tab_content.get_children():
		ch.queue_free()

	match tab_idx:
		Tab.MATERIALS: _populate_materials_tab()
		Tab.BUILDINGS: _populate_buildings_tab()
		Tab.PROPS: _populate_props_tab()
		Tab.TERRAIN: _populate_terrain_tab()
		Tab.ARMY: _populate_army_tab()

	_sync_undo_buttons()


func _populate_materials_tab() -> void:
	var info := Label.new()
	info.text = "Кисть материалов из Ancient Greece Biome Pack:"
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tab_content.add_child(info)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(grid)

	var grp := ButtonGroup.new()
	for i in range(BiomePackType.BIOME_MATERIALS.size()):
		var m: Dictionary = BiomePackType.BIOME_MATERIALS[i]
		var btn := Button.new()
		btn.toggle_mode = true
		btn.button_group = grp
		btn.button_pressed = (_mat_slot == i)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 48)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 11)
		btn.text = str(m["name"])
		if biome_pack != null and i < biome_pack.swatches.size():
			btn.icon = biome_pack.swatches[i]
			btn.expand_icon = true
		btn.pressed.connect(func() -> void: _mat_slot = i)
		grid.add_child(btn)

	var smooth_btn := Button.new()
	smooth_btn.toggle_mode = true
	smooth_btn.button_group = grp
	smooth_btn.button_pressed = (_mat_slot == -1)
	smooth_btn.text = "Сгладить стыки материалов"
	smooth_btn.pressed.connect(func() -> void: _mat_slot = -1)
	_tab_content.add_child(smooth_btn)

	_add_slider_row("Радиус кисти", 0.005, 0.080, 0.002, _brush_radius_uv, func(v: float) -> void: _brush_radius_uv = v)
	_add_slider_row("Сила кисти", 0.10, 1.0, 0.05, _brush_strength, func(v: float) -> void: _brush_strength = v)
	_add_slider_row("Мягкость края", 0.10, 1.0, 0.05, _brush_softness, func(v: float) -> void: _brush_softness = v)
	_add_slider_row("Тайлинг (UV)", 12.0, 76.0, 2.0, _uv_scale, func(v: float) -> void:
		_uv_scale = v
		if terrain_material != null:
			terrain_material.set_shader_parameter("biome_uv_scale", v)
	)

	var auto_btn := Button.new()
	auto_btn.text = "Авто-генерация по рельефу"
	auto_btn.theme_type_variation = &"PrimaryButton"
	auto_btn.pressed.connect(func() -> void:
		if biome_pack != null:
			_push_undo_splats()
			biome_pack.generate_splats_from_map(terrain_manager, map_config)
			biome_pack.apply_to_terrain_material(terrain_material)
			toast_requested.emit("Материалы биомов пересчитаны по рельефу!", false)
	)
	_tab_content.add_child(auto_btn)


func _populate_buildings_tab() -> void:
	var mode_hb := HBoxContainer.new()
	mode_hb.add_theme_constant_override("separation", 4)
	_tab_content.add_child(mode_hb)

	var mode_grp := ButtonGroup.new()
	for entry in [["place", "Ставить"], ["select", "Двигать"], ["delete", "Удалить"]]:
		var m_id: String = entry[0]
		var b := Button.new()
		b.text = entry[1]
		b.toggle_mode = true
		b.button_group = mode_grp
		b.button_pressed = (_bld_mode == m_id)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void:
			_bld_mode = m_id
			if _bld_mode != "select" and placed_buildings != null:
				placed_buildings.set_selected("")
		)
		mode_hb.add_child(b)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(grid)

	var b_grp := ButtonGroup.new()
	for bd_var in BuildingLibType.BUILDING_DEFS:
		var bd: Dictionary = bd_var
		var bid := str(bd["id"])
		var btn := Button.new()
		btn.toggle_mode = true
		btn.button_group = b_grp
		btn.button_pressed = (_bld_type == bid)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 40)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 11)
		btn.text = str(bd["name"])
		btn.icon = GameAssets.get_building_icon(str(bd["icon_id"]), int(bd["icon_lvl"]))
		btn.expand_icon = true
		btn.pressed.connect(func() -> void:
			_bld_type = bid
			_bld_mode = "place"
		)
		grid.add_child(btn)

	_rot_slider = _add_slider_row("Поворот (°)", 0.0, 360.0, 5.0, _bld_rot_deg, func(v: float) -> void:
		_bld_rot_deg = v
		_apply_selected_building_transform()
	)
	_scale_slider = _add_slider_row("Масштаб", 0.4, 3.0, 0.05, _bld_scale, func(v: float) -> void:
		_bld_scale = v
		_apply_selected_building_transform()
	)

	var act_hb := HBoxContainer.new()
	act_hb.add_theme_constant_override("separation", 6)
	_tab_content.add_child(act_hb)

	var del_sel := Button.new()
	del_sel.text = "Удалить выбр."
	del_sel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	del_sel.pressed.connect(_delete_selected_building)
	act_hb.add_child(del_sel)

	var snap_btn := Button.new()
	snap_btn.text = "К рельефу"
	snap_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	snap_btn.pressed.connect(func() -> void:
		if placed_buildings != null:
			placed_buildings.refresh_heights()
			toast_requested.emit("Высота строений обновлена", false)
	)
	act_hb.add_child(snap_btn)

	var clr_btn := Button.new()
	clr_btn.text = "Очистить все строения"
	clr_btn.pressed.connect(func() -> void:
		if placed_buildings != null:
			_push_undo_buildings()
			placed_buildings.clear_all()
			toast_requested.emit("Пользовательские строения очищены", false)
	)
	_tab_content.add_child(clr_btn)


func _populate_props_tab() -> void:
	var mode_hb := HBoxContainer.new()
	mode_hb.add_theme_constant_override("separation", 4)
	_tab_content.add_child(mode_hb)

	var mode_grp := ButtonGroup.new()
	for entry in [["scatter", "Кисть"], ["single", "Штучно"], ["erase", "Ластик"]]:
		var m_id: String = entry[0]
		var b := Button.new()
		b.text = entry[1]
		b.toggle_mode = true
		b.button_group = mode_grp
		b.button_pressed = (_prop_mode == m_id)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: _prop_mode = m_id)
		mode_hb.add_child(b)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(grid)

	var p_grp := ButtonGroup.new()
	for pd_var in PropScatterType.PROP_DEFS:
		var pd: Dictionary = pd_var
		var pid := str(pd["id"])
		var btn := Button.new()
		btn.toggle_mode = true
		btn.button_group = p_grp
		btn.button_pressed = (_prop_type == pid)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 40)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.add_theme_font_size_override("font_size", 11)
		btn.text = str(pd["name"])
		if prop_scatter != null and prop_scatter.prop_textures.has(pid):
			btn.icon = prop_scatter.prop_textures[pid] as Texture2D
			btn.expand_icon = true
		btn.pressed.connect(func() -> void:
			_prop_type = pid
			if _prop_mode == "erase":
				_prop_mode = "scatter"
		)
		grid.add_child(btn)

	_add_slider_row("Радиус", 0.005, 0.070, 0.002, _brush_radius_uv, func(v: float) -> void: _brush_radius_uv = v)
	_add_slider_row("Плотность", 1.0, 20.0, 1.0, float(_prop_density), func(v: float) -> void: _prop_density = int(v))
	_add_slider_row("Мин. масштаб", 0.4, 2.0, 0.05, _prop_min_scale, func(v: float) -> void: _prop_min_scale = v)
	_add_slider_row("Макс. масштаб", 0.5, 2.5, 0.05, _prop_max_scale, func(v: float) -> void: _prop_max_scale = v)

	var auto_btn := Button.new()
	auto_btn.text = "Авто-рассеивание по биомам"
	auto_btn.theme_type_variation = &"PrimaryButton"
	auto_btn.pressed.connect(func() -> void:
		if prop_scatter != null and biome_pack != null:
			_push_undo_props()
			prop_scatter.auto_scatter_from_splats(biome_pack, GameData.cities, 2200)
			toast_requested.emit("Рассеяно %d объектов природы" % prop_scatter.props.size(), false)
	)
	_tab_content.add_child(auto_btn)

	var clr_btn := Button.new()
	clr_btn.text = "Очистить всю природу"
	clr_btn.pressed.connect(func() -> void:
		if prop_scatter != null:
			_push_undo_props()
			prop_scatter.clear_all()
			toast_requested.emit("Природа очищена", false)
	)
	_tab_content.add_child(clr_btn)


func _populate_terrain_tab() -> void:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	_tab_content.add_child(grid)

	var s_grp := ButtonGroup.new()
	for entry in [["raise", "Поднять"], ["lower", "Опустить"], ["smooth", "Сгладить"], ["flatten", "Выровнять"]]:
		var m_id: String = entry[0]
		var b := Button.new()
		b.text = entry[1]
		b.toggle_mode = true
		b.button_group = s_grp
		b.button_pressed = (_sculpt_mode == m_id)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: _sculpt_mode = m_id)
		grid.add_child(b)

	_add_slider_row("Радиус", 0.008, 0.080, 0.002, _brush_radius_uv, func(v: float) -> void: _brush_radius_uv = v)
	_add_slider_row("Сила (м)", 15.0, 260.0, 5.0, _sculpt_strength_m, func(v: float) -> void: _sculpt_strength_m = v)
	var cur_exag := terrain_manager.current_exaggeration if terrain_manager != null else 1.0
	_add_slider_row("Рельеф (x)", 0.5, 3.0, 0.1, cur_exag, func(v: float) -> void:
		if terrain_manager != null:
			terrain_manager.set_elevation_exaggeration(v)
			if placed_buildings != null:
				placed_buildings.refresh_heights()
			if prop_scatter != null:
				prop_scatter.rebuild_multimeshes()
			if army_manager != null:
				army_manager.sync_armies()
	)

	var snap_all := Button.new()
	snap_all.text = "Обновить высоты объектов"
	snap_all.pressed.connect(func() -> void:
		if placed_buildings != null:
			placed_buildings.refresh_heights()
		if prop_scatter != null:
			prop_scatter.rebuild_multimeshes()
		if army_manager != null:
			army_manager.sync_armies()
		toast_requested.emit("Объекты привязаны к новому рельефу", false)
	)
	_tab_content.add_child(snap_all)


func _populate_army_tab() -> void:
	var mode_hb := HBoxContainer.new()
	mode_hb.add_theme_constant_override("separation", 4)
	_tab_content.add_child(mode_hb)

	var mode_grp := ButtonGroup.new()
	for entry in [["spawn", "Создать"], ["move", "Двигать"], ["delete", "Удалить"]]:
		var m_id: String = entry[0]
		var b := Button.new()
		b.text = entry[1]
		b.toggle_mode = true
		b.button_group = mode_grp
		b.button_pressed = (_army_mode == m_id)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(func() -> void: _army_mode = m_id)
		mode_hb.add_child(b)

	var fac_lbl := Label.new()
	fac_lbl.text = "Полис / Держава (палитра гоплитов):"
	_tab_content.add_child(fac_lbl)

	var opt := OptionButton.new()
	var sel_idx := 0
	for i in range(GameData.provinces.size()):
		var p: Dictionary = GameData.provinces[i]
		var cid := str(p["id"])
		opt.add_item(str(p.get("country_name", cid)), i)
		opt.set_item_metadata(i, cid)
		opt.set_item_icon(i, GameAssets.get_country_flag(cid))
		if cid == _army_country_id:
			sel_idx = i
	opt.selected = sel_idx
	opt.item_selected.connect(func(idx: int) -> void:
		_army_country_id = str(opt.get_item_metadata(idx))
	)
	_tab_content.add_child(opt)

	_add_slider_row("Численность", 100.0, 5000.0, 100.0, float(_army_strength), func(v: float) -> void: _army_strength = int(v))

	var gen_chk := CheckBox.new()
	gen_chk.text = "Стратег (гребень полководца)"
	gen_chk.button_pressed = _army_with_general
	gen_chk.toggled.connect(func(on: bool) -> void: _army_with_general = on)
	_tab_content.add_child(gen_chk)

	var note := Label.new()
	note.theme_type_variation = &"MutedLabel"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.text = "Используется модульная 3D-модель гоплита (Hoplite_Modular_UV_PBR_Pack) с уникальной палитрой полиса."
	_tab_content.add_child(note)


func _add_slider_row(title: String, min_v: float, max_v: float, step_v: float, init_v: float, on_change: Callable) -> HSlider:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	_tab_content.add_child(box)

	var hdr := HBoxContainer.new()
	box.add_child(hdr)
	var lbl := Label.new()
	lbl.text = title
	lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lbl.add_theme_font_size_override("font_size", 12)
	hdr.add_child(lbl)

	var val_lbl := Label.new()
	val_lbl.text = "%.3f" % init_v if step_v < 0.02 else ("%.2f" % init_v if step_v < 1.0 else "%d" % int(round(init_v)))
	val_lbl.add_theme_font_size_override("font_size", 12)
	hdr.add_child(val_lbl)

	var sl := HSlider.new()
	sl.min_value = min_v
	sl.max_value = max_v
	sl.step = step_v
	sl.value = init_v
	sl.value_changed.connect(func(v: float) -> void:
		val_lbl.text = "%.3f" % v if step_v < 0.02 else ("%.2f" % v if step_v < 1.0 else "%d" % int(round(v)))
		on_change.call(v)
	)
	box.add_child(sl)
	return sl


func _unhandled_input(event: InputEvent) -> void:
	if not is_active or camera == null or coords == null:
		return

	if event is InputEventKey:
		var ke := event as InputEventKey
		if ke.pressed and not ke.echo:
			if ke.ctrl_pressed and ke.keycode == KEY_Z:
				undo()
				get_viewport().set_input_as_handled()
				return
			elif ke.ctrl_pressed and ke.keycode == KEY_Y:
				redo()
				get_viewport().set_input_as_handled()
				return
			elif ke.keycode == KEY_DELETE and _active_tab == Tab.BUILDINGS:
				_delete_selected_building()
				get_viewport().set_input_as_handled()
				return
			elif ke.keycode == KEY_Q and _active_tab == Tab.BUILDINGS and not placed_buildings.selected_id.is_empty():
				_bld_rot_deg = fmod(_bld_rot_deg + 15.0, 360.0)
				if _rot_slider != null:
					_rot_slider.value = _bld_rot_deg
				_apply_selected_building_transform()
				get_viewport().set_input_as_handled()
				return
			elif ke.keycode == KEY_E and _active_tab == Tab.BUILDINGS and not placed_buildings.selected_id.is_empty():
				_bld_rot_deg = fmod(_bld_rot_deg + 345.0, 360.0)
				if _rot_slider != null:
					_rot_slider.value = _bld_rot_deg
				_apply_selected_building_transform()
				get_viewport().set_input_as_handled()
				return

	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		var hit := _pick_terrain_uv(mm.position)
		if bool(hit.get("valid", false)):
			var uv: Vector2 = hit["uv"]
			_update_brush_shader(uv, _should_show_brush_ring())
			_update_hover_info(uv)
			if _is_painting and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
				_handle_drag(uv)
		else:
			_update_brush_shader(Vector2(-1.0, -1.0), false)

	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.alt_pressed:
				return
			if mb.pressed:
				var hit := _pick_terrain_uv(mb.position)
				if bool(hit.get("valid", false)):
					var uv: Vector2 = hit["uv"]
					_is_painting = true
					_last_paint_uv = uv
					_handle_press(uv)
					get_viewport().set_input_as_handled()
			else:
				if _is_painting:
					_finish_stroke()
				_is_painting = false
				_dragging_bld_id = ""
				_dragging_army_id = ""


func _should_show_brush_ring() -> bool:
	return _active_tab in [Tab.MATERIALS, Tab.PROPS, Tab.TERRAIN]


func _update_brush_shader(uv: Vector2, active: bool) -> void:
	if terrain_material == null:
		return
	terrain_material.set_shader_parameter("brush_active", active)
	if active:
		terrain_material.set_shader_parameter("brush_uv", uv)
		terrain_material.set_shader_parameter("brush_radius_uv", _brush_radius_uv)
		var col := Color(0.98, 0.84, 0.36, 0.92)
		if _active_tab == Tab.MATERIALS and _mat_slot >= 0 and _mat_slot < BiomePackType.BIOME_MATERIALS.size():
			col = (BiomePackType.BIOME_MATERIALS[_mat_slot] as Dictionary)["color"] as Color
		elif _active_tab == Tab.TERRAIN:
			col = Color(0.45, 0.85, 1.0, 0.92) if _sculpt_mode == "raise" else Color(1.0, 0.55, 0.42, 0.92)
		elif _active_tab == Tab.PROPS:
			col = Color(0.48, 0.92, 0.54, 0.92) if _prop_mode != "erase" else Color(0.95, 0.38, 0.36, 0.92)
		terrain_material.set_shader_parameter("brush_color", col)


func _update_hover_info(uv: Vector2) -> void:
	if world_manager == null:
		return
	var hover_lbl := world_manager.get("hover_label") as Label
	if hover_lbl == null:
		return
	var elev := terrain_manager.sample_elevation_m(uv.x, uv.y) if terrain_manager != null else 0.0
	var bname := ""
	if biome_pack != null:
		var slot := biome_pack.get_dominant_biome_slot_at_uv(uv)
		bname = str((BiomePackType.BIOME_MATERIALS[slot] as Dictionary)["name"])
	hover_lbl.text = "Конструктор | UV: (%.3f, %.3f) | Высота: %d м | Материал: %s | ЛКМ — применить, ПКМ — камера" % [
		uv.x, uv.y, int(round(elev)), bname
	]


func _handle_press(uv: Vector2) -> void:
	match _active_tab:
		Tab.MATERIALS:
			_push_undo_splats()
			_apply_material_paint(uv)
		Tab.PROPS:
			_push_undo_props()
			_apply_prop_paint(uv, true)
		Tab.TERRAIN:
			if terrain_manager != null:
				_flatten_target_m = terrain_manager.sample_elevation_m(uv.x, uv.y)
				_begin_terrain_undo_patch(uv)
				_apply_terrain_sculpt(uv)
		Tab.BUILDINGS:
			if placed_buildings == null:
				return
			if _bld_mode == "place":
				_push_undo_buildings()
				var entry := placed_buildings.add_building(_bld_type, uv, _bld_rot_deg, _bld_scale)
				placed_buildings.set_selected(str(entry["id"]))
			elif _bld_mode == "select":
				var picked := placed_buildings.pick_building_near_uv(uv, 0.018)
				placed_buildings.set_selected(picked)
				if not picked.is_empty():
					_push_undo_buildings()
					_dragging_bld_id = picked
					var b := placed_buildings.get_building(picked)
					_bld_rot_deg = float(b.get("rot_deg", 0.0))
					_bld_scale = float(b.get("scale", 1.0))
					if _rot_slider != null:
						_rot_slider.set_value_no_signal(_bld_rot_deg)
					if _scale_slider != null:
						_scale_slider.set_value_no_signal(_bld_scale)
			elif _bld_mode == "delete":
				var picked_d := placed_buildings.pick_building_near_uv(uv, 0.018)
				if not picked_d.is_empty():
					_push_undo_buildings()
					placed_buildings.remove_building(picked_d)
		Tab.ARMY:
			if army_manager == null:
				return
			var sub := territory_manager.get_subprovince_at_uv(uv) if territory_manager != null else {}
			var sid := str(sub.get("id", ""))
			if _army_mode == "spawn":
				GameState.spawn_constructor_army(_army_country_id, sid, uv, _army_strength, _army_with_general)
				toast_requested.emit("Отряд гоплитов размещён!", false)
			elif _army_mode == "move":
				_dragging_army_id = army_manager.pick_army_near_uv(uv, 0.025)
			elif _army_mode == "delete":
				var aid := army_manager.pick_army_near_uv(uv, 0.025)
				if not aid.is_empty():
					GameState.remove_constructor_army(aid)


func _handle_drag(uv: Vector2) -> void:
	match _active_tab:
		Tab.MATERIALS:
			if uv.distance_to(_last_paint_uv) >= _brush_radius_uv * 0.22:
				_apply_material_paint(uv)
				_last_paint_uv = uv
		Tab.PROPS:
			if _prop_mode != "single" and uv.distance_to(_last_paint_uv) >= _brush_radius_uv * 0.35:
				_apply_prop_paint(uv, false)
				_last_paint_uv = uv
		Tab.TERRAIN:
			if uv.distance_to(_last_paint_uv) >= _brush_radius_uv * 0.20:
				_expand_terrain_undo_patch(uv)
				_apply_terrain_sculpt(uv)
				_last_paint_uv = uv
		Tab.BUILDINGS:
			if not _dragging_bld_id.is_empty() and placed_buildings != null:
				placed_buildings.update_building(_dragging_bld_id, uv, _bld_rot_deg, _bld_scale)
		Tab.ARMY:
			if not _dragging_army_id.is_empty():
				var sub := territory_manager.get_subprovince_at_uv(uv) if territory_manager != null else {}
				GameState.move_army_uv(_dragging_army_id, str(sub.get("id", "")), uv)


func _finish_stroke() -> void:
	if _active_tab == Tab.TERRAIN:
		_commit_terrain_undo_patch()
		if placed_buildings != null:
			placed_buildings.refresh_heights()
		if prop_scatter != null:
			prop_scatter.rebuild_multimeshes()
		if army_manager != null:
			army_manager.sync_armies()


func _apply_material_paint(uv: Vector2) -> void:
	if biome_pack == null:
		return
	if _mat_slot >= 0:
		biome_pack.paint_brush(uv, _mat_slot, _brush_radius_uv, _brush_strength, _brush_softness)
	else:
		biome_pack.smooth_splats_in_brush(uv, _brush_radius_uv, _brush_strength)


func _apply_prop_paint(uv: Vector2, is_click: bool) -> void:
	if prop_scatter == null:
		return
	if _prop_mode == "erase":
		prop_scatter.erase_brush(uv, _brush_radius_uv)
	elif _prop_mode == "single" and is_click:
		prop_scatter.add_prop(_prop_type, uv, randf_range(_prop_min_scale, _prop_max_scale))
	elif _prop_mode == "scatter":
		prop_scatter.scatter_brush(_prop_type, uv, _brush_radius_uv, _prop_density, _prop_min_scale, _prop_max_scale)


func _apply_terrain_sculpt(uv: Vector2) -> void:
	if terrain_manager == null:
		return
	_terrain_modified = true
	terrain_manager.sculpt_brush(uv, _sculpt_mode, _brush_radius_uv, _sculpt_strength_m * 0.25, _flatten_target_m)


func _apply_selected_building_transform() -> void:
	if placed_buildings == null or placed_buildings.selected_id.is_empty():
		return
	var b := placed_buildings.get_building(placed_buildings.selected_id)
	if b.is_empty():
		return
	placed_buildings.update_building(placed_buildings.selected_id, Vector2(float(b["u"]), float(b["v"])), _bld_rot_deg, _bld_scale)


func _delete_selected_building() -> void:
	if placed_buildings == null or placed_buildings.selected_id.is_empty():
		return
	_push_undo_buildings()
	placed_buildings.remove_building(placed_buildings.selected_id)


func _sync_politics_and_borders() -> void:
	if terrain_material == null:
		return
	if territory_manager != null:
		territory_manager.set_political_opacity(_prev_political_opacity if _show_politics else 0.0)
	terrain_material.set_shader_parameter("border_opacity", 0.92 if _show_borders else 0.0)
	terrain_material.set_shader_parameter("sub_border_opacity", 0.48 if _show_borders else 0.0)


func _on_sun_time_changed(t: float) -> void:
	if sun_light == null:
		return
	var yaw := lerpf(-1.1, 1.1, t)
	var pitch := lerpf(-0.45, -1.05, sin(t * PI))
	sun_light.rotation = Vector3(pitch, yaw, 0.0)
	var morning := Color(0.95, 0.88, 0.82)
	var noon := Color(1.0, 0.98, 0.94)
	var sunset := Color(1.0, 0.72, 0.48)
	sun_light.light_color = morning.lerp(noon, t * 2.0) if t < 0.5 else noon.lerp(sunset, (t - 0.5) * 2.0)
	sun_light.light_energy = lerpf(1.1, 1.55, sin(t * PI))


# ---- Undo / Redo ----

func _push_undo_item(item: Dictionary) -> void:
	_undo_stack.append(item)
	if _undo_stack.size() > 16:
		_undo_stack.pop_front()
	_redo_stack.clear()
	_sync_undo_buttons()


func _push_undo_buildings() -> void:
	if placed_buildings != null:
		_push_undo_item({"type": "buildings", "data": placed_buildings.serialize_all()})


func _push_undo_props() -> void:
	if prop_scatter != null:
		_push_undo_item({"type": "props", "data": prop_scatter.props.duplicate(true)})


func _push_undo_splats() -> void:
	if biome_pack != null and biome_pack.splat0_image != null and biome_pack.splat1_image != null:
		_push_undo_item({
			"type": "splats",
			"s0": biome_pack.splat0_image.duplicate(),
			"s1": biome_pack.splat1_image.duplicate(),
		})


func _begin_terrain_undo_patch(uv: Vector2) -> void:
	if terrain_manager == null or terrain_manager._raw_heights.is_empty():
		return
	var gw := coords.grid_width
	var gh := coords.grid_height
	var r := _brush_radius_uv + 0.01
	var x0 := clampi(int(floor((uv.x - r) * float(gw))), 0, gw - 1)
	var y0 := clampi(int(floor((uv.y - r) * float(gh))), 0, gh - 1)
	var x1 := clampi(int(ceil((uv.x + r) * float(gw))), 0, gw - 1)
	var y1 := clampi(int(ceil((uv.y + r) * float(gh))), 0, gh - 1)
	_pending_terrain_patch = _capture_height_rect(x0, y0, x1, y1)


func _expand_terrain_undo_patch(uv: Vector2) -> void:
	if _pending_terrain_patch.is_empty() or terrain_manager == null:
		return
	var gw := coords.grid_width
	var gh := coords.grid_height
	var r := _brush_radius_uv + 0.01
	var nx0 := mini(int(_pending_terrain_patch["x0"]), clampi(int(floor((uv.x - r) * float(gw))), 0, gw - 1))
	var ny0 := mini(int(_pending_terrain_patch["y0"]), clampi(int(floor((uv.y - r) * float(gh))), 0, gh - 1))
	var nx1 := maxi(int(_pending_terrain_patch["x1"]), clampi(int(ceil((uv.x + r) * float(gw))), 0, gw - 1))
	var ny1 := maxi(int(_pending_terrain_patch["y1"]), clampi(int(ceil((uv.y + r) * float(gh))), 0, gh - 1))
	if nx0 != int(_pending_terrain_patch["x0"]) or ny0 != int(_pending_terrain_patch["y0"]) or nx1 != int(_pending_terrain_patch["x1"]) or ny1 != int(_pending_terrain_patch["y1"]):
		# Expand preserving already-captured pre-stroke heights inside old rect
		var old_x0: int = int(_pending_terrain_patch["x0"])
		var old_y0: int = int(_pending_terrain_patch["y0"])
		var old_x1: int = int(_pending_terrain_patch["x1"])
		var old_y1: int = int(_pending_terrain_patch["y1"])
		var old_data: PackedFloat32Array = _pending_terrain_patch["data"]
		var expanded := _capture_height_rect(nx0, ny0, nx1, ny1)
		var new_data: PackedFloat32Array = expanded["data"]
		var nw := nx1 - nx0 + 1
		var ow := old_x1 - old_x0 + 1
		for py in range(old_y0, old_y1 + 1):
			for px in range(old_x0, old_x1 + 1):
				new_data[(py - ny0) * nw + (px - nx0)] = old_data[(py - old_y0) * ow + (px - old_x0)]
		expanded["data"] = new_data
		_pending_terrain_patch = expanded


func _commit_terrain_undo_patch() -> void:
	if _pending_terrain_patch.is_empty():
		return
	_push_undo_item(_pending_terrain_patch)
	_pending_terrain_patch = {}


func _capture_height_rect(x0: int, y0: int, x1: int, y1: int) -> Dictionary:
	var gw := coords.grid_width
	var w := x1 - x0 + 1
	var h := y1 - y0 + 1
	var buf := PackedFloat32Array()
	buf.resize(w * h)
	for py in range(h):
		var src_off := (y0 + py) * gw + x0
		var dst_off := py * w
		for px in range(w):
			buf[dst_off + px] = terrain_manager._raw_heights[src_off + px]
	return {"type": "terrain", "x0": x0, "y0": y0, "x1": x1, "y1": y1, "data": buf}


func _apply_undo_redo_item(item: Dictionary, push_to: Array[Dictionary]) -> void:
	var t := str(item.get("type", ""))
	match t:
		"buildings":
			if placed_buildings != null:
				push_to.append({"type": "buildings", "data": placed_buildings.serialize_all()})
				placed_buildings.restore_all(item["data"] as Array)
		"props":
			if prop_scatter != null:
				push_to.append({"type": "props", "data": prop_scatter.props.duplicate(true)})
				prop_scatter.props.clear()
				for p_var in (item["data"] as Array):
					prop_scatter.props.append((p_var as Dictionary).duplicate(true))
				prop_scatter.rebuild_multimeshes()
		"splats":
			if biome_pack != null:
				push_to.append({
					"type": "splats",
					"s0": biome_pack.splat0_image.duplicate(),
					"s1": biome_pack.splat1_image.duplicate(),
				})
				biome_pack.splat0_image = (item["s0"] as Image).duplicate()
				biome_pack.splat1_image = (item["s1"] as Image).duplicate()
				biome_pack.splat0_texture.update(biome_pack.splat0_image)
				biome_pack.splat1_texture.update(biome_pack.splat1_image)
		"terrain":
			if terrain_manager != null:
				var x0: int = int(item["x0"])
				var y0: int = int(item["y0"])
				var x1: int = int(item["x1"])
				var y1: int = int(item["y1"])
				push_to.append(_capture_height_rect(x0, y0, x1, y1))
				var data: PackedFloat32Array = item["data"]
				var w := x1 - x0 + 1
				var h := y1 - y0 + 1
				var gw := coords.grid_width
				for py in range(h):
					var dst_off := (y0 + py) * gw + x0
					var src_off := py * w
					for px in range(w):
						terrain_manager._raw_heights[dst_off + px] = data[src_off + px]
				terrain_manager.rebuild_chunks_in_uv_rect(
					float(x0) / float(gw), float(y0) / float(coords.grid_height),
					float(x1) / float(gw), float(y1) / float(coords.grid_height)
				)
				if placed_buildings != null:
					placed_buildings.refresh_heights()
				if prop_scatter != null:
					prop_scatter.rebuild_multimeshes()
				if army_manager != null:
					army_manager.sync_armies()


func undo() -> void:
	if _undo_stack.is_empty():
		return
	var item: Dictionary = _undo_stack.pop_back()
	_apply_undo_redo_item(item, _redo_stack)
	_sync_undo_buttons()


func redo() -> void:
	if _redo_stack.is_empty():
		return
	var item: Dictionary = _redo_stack.pop_back()
	_apply_undo_redo_item(item, _undo_stack)
	_sync_undo_buttons()


func _sync_undo_buttons() -> void:
	if _btn_undo != null:
		_btn_undo.disabled = _undo_stack.is_empty()
	if _btn_redo != null:
		_btn_redo.disabled = _redo_stack.is_empty()


# ---- Save / Load Custom Maps ----

func _sanitize_map_name(raw: String) -> String:
	var s := raw.strip_edges()
	if s.is_empty():
		return "custom_greece"
	var out := ""
	for i in range(s.length()):
		var ch := s.substr(i, 1)
		var code := ch.unicode_at(0)
		var is_digit := code >= 48 and code <= 57
		if is_digit or ch.is_valid_identifier() or ch == "-" or ch == " ":
			out += "_" if ch == " " else ch
	return out if not out.is_empty() else "custom_greece"


func _on_save_pressed() -> void:
	var map_name := _sanitize_map_name(_map_name_edit.text if _map_name_edit != null else "custom_greece")
	if _map_name_edit != null:
		_map_name_edit.text = map_name
	var dir_path := "%s/%s" % [CUSTOM_MAPS_DIR, map_name]
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))

	if biome_pack != null:
		biome_pack.save_splats_to_dir(dir_path)
	if placed_buildings != null:
		placed_buildings.save_to_file(dir_path.path_join("buildings.json"))
	if prop_scatter != null:
		prop_scatter.save_to_file(dir_path.path_join("props.json"))
	if terrain_manager != null and _terrain_modified:
		terrain_manager.save_heightmap_to_dir(dir_path)

	_set_active_custom_map(map_name)
	toast_requested.emit("Карта «%s» сохранена и назначена активной!" % map_name, false)


func _set_active_custom_map(map_name: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(CUSTOM_MAPS_DIR))
	var f := FileAccess.open(ProjectSettings.globalize_path(ACTIVE_MAP_PTR), FileAccess.WRITE)
	if f != null:
		f.store_string(map_name)


func _open_load_popup() -> void:
	if _load_popup == null or _load_list_vbox == null:
		return
	for ch in _load_list_vbox.get_children():
		ch.queue_free()

	var abs_dir := ProjectSettings.globalize_path(CUSTOM_MAPS_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)
	var da := DirAccess.open(abs_dir)
	var dirs: Array[String] = []
	if da != null:
		da.list_dir_begin()
		var fn := da.get_next()
		while not fn.is_empty():
			if da.current_is_dir() and not fn.begins_with("."):
				dirs.append(fn)
			fn = da.get_next()
		da.list_dir_end()
	dirs.sort()

	if dirs.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.text = "Сохранённых пользовательских карт пока нет."
		empty_lbl.theme_type_variation = &"MutedLabel"
		_load_list_vbox.add_child(empty_lbl)
	else:
		for dname in dirs:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			_load_list_vbox.add_child(row)

			var lbl := Label.new()
			lbl.text = dname
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(lbl)

			var load_b := Button.new()
			load_b.text = "Загрузить"
			load_b.pressed.connect(func() -> void:
				_load_custom_map(dname)
				_load_popup.visible = false
			)
			row.add_child(load_b)

			var del_b := Button.new()
			del_b.text = "X"
			del_b.pressed.connect(func() -> void:
				_delete_custom_map(dname)
				_open_load_popup()
			)
			row.add_child(del_b)

	_load_popup.visible = true


func _load_custom_map(map_name: String) -> void:
	var dir_path := "%s/%s" % [CUSTOM_MAPS_DIR, map_name]
	if terrain_manager != null:
		terrain_manager.load_heightmap_from_dir(dir_path)
	if biome_pack != null and biome_pack.load_splats_from_dir(dir_path):
		biome_pack.apply_to_terrain_material(terrain_material)
	if placed_buildings != null:
		placed_buildings.load_from_file(dir_path.path_join("buildings.json"))
	if prop_scatter != null:
		prop_scatter.load_from_file(dir_path.path_join("props.json"))
	if army_manager != null:
		army_manager.sync_armies()
	if _map_name_edit != null:
		_map_name_edit.text = map_name
	_set_active_custom_map(map_name)
	toast_requested.emit("Загружена карта «%s»" % map_name, false)


func _delete_custom_map(map_name: String) -> void:
	var abs_dir := ProjectSettings.globalize_path("%s/%s" % [CUSTOM_MAPS_DIR, map_name])
	var da := DirAccess.open(abs_dir)
	if da != null:
		for fn in da.get_files():
			da.remove(fn)
		DirAccess.remove_absolute(abs_dir)


func _reset_to_default_map() -> void:
	if FileAccess.file_exists(ProjectSettings.globalize_path(ACTIVE_MAP_PTR)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(ACTIVE_MAP_PTR))
	if biome_pack != null:
		biome_pack.generate_splats_from_map(terrain_manager, map_config)
		biome_pack.apply_to_terrain_material(terrain_material)
	if placed_buildings != null:
		placed_buildings.clear_all()
	if prop_scatter != null and biome_pack != null:
		prop_scatter.auto_scatter_from_splats(biome_pack, GameData.cities, 2200)
	_load_popup.visible = false
	toast_requested.emit("Карта сброшена к исходной Греции!", false)


func _pick_terrain_uv(screen_pos: Vector2) -> Dictionary:
	var ray_orig := camera.project_ray_origin(screen_pos)
	var ray_dir := camera.project_ray_normal(screen_pos)
	if absf(ray_dir.y) < 0.0001:
		return {"valid": false}

	var t := -ray_orig.y / ray_dir.y
	if t <= 0.0:
		return {"valid": false}

	var hit_pos := ray_orig + ray_dir * t
	for _i in range(4):
		var uv_try := coords.world_xz_to_uv(hit_pos.x, hit_pos.z)
		if uv_try.x < 0.0 or uv_try.x > 1.0 or uv_try.y < 0.0 or uv_try.y > 1.0:
			break
		var target_y := terrain_manager.sample_world_y(uv_try.x, uv_try.y)
		var t_new := (target_y - ray_orig.y) / ray_dir.y
		if t_new > 0.0:
			hit_pos = ray_orig + ray_dir * t_new

	var uv := coords.world_xz_to_uv(hit_pos.x, hit_pos.z)
	var valid := uv.x >= 0.0 and uv.x <= 1.0 and uv.y >= 0.0 and uv.y <= 1.0
	return {"valid": valid, "uv": uv, "world": hit_pos}
