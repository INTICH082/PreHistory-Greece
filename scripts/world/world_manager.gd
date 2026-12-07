class_name WorldManager
extends Node3D

## Coordinates the 2.5D Greece map scene, GameData/GameState, HUD controllers, and hotkeys.

const ArmyManagerType = preload("res://scripts/world/army_manager.gd")
const RoadNetworkType = preload("res://scripts/world/road_network.gd")
const BiomePackType = preload("res://scripts/terrain/biome_material_pack.gd")
const PropScatterType = preload("res://scripts/terrain/prop_scatter_manager.gd")
const PlacedBuildingsType = preload("res://scripts/world/placed_buildings_manager.gd")
const MapConstructorType = preload("res://scripts/editor/map_constructor.gd")

@onready var camera: MapCamera = $Camera3D
@onready var terrain_manager: TerrainManager = $Terrain/TerrainManager
@onready var territory_manager: TerritoryManager = $MapLayers/TerritoryManager
@onready var history_manager: HistoryManager = $Objects/HistoryManager
@onready var territory_selector: TerritorySelector = $Interaction/TerritorySelector
@onready var map_renderer: MapRenderer = $MapLayers/MapRenderer
@onready var army_manager: ArmyManagerType = $Objects/ArmyManager

@onready var player_flag: TextureRect = $UI/TopBar/Margin/HBox/PlayerFlag
@onready var player_gov_icon: TextureRect = $UI/TopBar/Margin/HBox/PlayerGovIcon
@onready var header_label: Label = $UI/TopBar/Margin/HBox/HeaderLabel
@onready var resources_row: HBoxContainer = $UI/TopBar/Margin/HBox/ResourcesRow
@onready var turn_label: Label = $UI/TopBar/Margin/HBox/TurnLabel
@onready var reports_quick_btn: Button = $UI/TopBar/Margin/HBox/ReportsQuickBtn
@onready var stats_quick_btn: Button = $UI/TopBar/Margin/HBox/StatsQuickBtn
@onready var next_turn_btn: Button = $UI/TopBar/Margin/HBox/NextTurnBtn

@onready var left_nav_rail: PanelContainer = $UI/LeftNavRail
@onready var btn_country: Button = $UI/LeftNavRail/Margin/NavScroll/NavVBox/BtnCountry
@onready var btn_province: Button = $UI/LeftNavRail/Margin/NavScroll/NavVBox/BtnProvince
@onready var btn_government: Button = $UI/LeftNavRail/Margin/NavScroll/NavVBox/BtnGovernment
@onready var btn_laws: Button = $UI/LeftNavRail/Margin/NavScroll/NavVBox/BtnLaws
@onready var btn_senate: Button = $UI/LeftNavRail/Margin/NavScroll/NavVBox/BtnSenate
@onready var btn_resources: Button = $UI/LeftNavRail/Margin/NavScroll/NavVBox/BtnResources
@onready var btn_tech: Button = $UI/LeftNavRail/Margin/NavScroll/NavVBox/BtnTech
@onready var btn_diplomacy: Button = $UI/LeftNavRail/Margin/NavScroll/NavVBox/BtnDiplomacy
@onready var btn_stats: Button = $UI/LeftNavRail/Margin/NavScroll/NavVBox/BtnStats
@onready var btn_reports: Button = $UI/LeftNavRail/Margin/NavScroll/NavVBox/BtnReports
@onready var btn_layers: Button = $UI/LeftNavRail/Margin/NavScroll/NavVBox/BtnLayers
@onready var btn_constructor: Button = $UI/LeftNavRail/Margin/NavScroll/NavVBox/BtnConstructor
@onready var btn_save_load: Button = $UI/LeftNavRail/Margin/NavScroll/NavVBox/BtnSaveLoad
@onready var btn_settings: Button = $UI/LeftNavRail/Margin/NavScroll/NavVBox/BtnSettings
@onready var btn_menu: Button = $UI/LeftNavRail/Margin/NavScroll/NavVBox/BtnMenu

@onready var side_panel: PanelContainer = $UI/SidePanel
@onready var province_owner_flag: TextureRect = $UI/SidePanel/Margin/VBox/ProvinceHeaderRow/ProvinceOwnerFlag
@onready var province_owner_gov: TextureRect = $UI/SidePanel/Margin/VBox/ProvinceHeaderRow/ProvinceOwnerGov
@onready var province_biome_icon: TextureRect = $UI/SidePanel/Margin/VBox/ProvinceHeaderRow/ProvinceBiomeIcon
@onready var close_side_btn: Button = $UI/SidePanel/Margin/VBox/ProvinceHeaderRow/CloseSideBtn
@onready var province_info_label: RichTextLabel = $UI/SidePanel/Margin/VBox/ProvinceInfoLabel
@onready var deposits_row: HBoxContainer = $UI/SidePanel/Margin/VBox/DepositsRow
@onready var city_select: OptionButton = $UI/SidePanel/Margin/VBox/CitySelectRow/CitySelect
@onready var city_summary_label: RichTextLabel = $UI/SidePanel/Margin/VBox/CitySummaryLabel
@onready var buildings_list: VBoxContainer = $UI/SidePanel/Margin/VBox/BuildingsScroll/BuildingsList

@onready var layers_popover: PanelContainer = $UI/LayersPopover
@onready var hover_label: Label = $UI/BottomBar/HoverLabel
@onready var opacity_slider: HSlider = $UI/LayersPopover/Margin/VBox/OpacityRow/OpacitySlider
@onready var exag_slider: HSlider = $UI/LayersPopover/Margin/VBox/ExagRow/ExagSlider
@onready var show_rivers_check: CheckBox = $UI/LayersPopover/Margin/VBox/LayersGrid/ShowRiversCheck
@onready var show_roads_check: CheckBox = $UI/LayersPopover/Margin/VBox/LayersGrid/ShowRoadsCheck
@onready var show_labels_check: CheckBox = $UI/LayersPopover/Margin/VBox/LayersGrid/ShowLabelsCheck
@onready var show_cities_check: CheckBox = $UI/LayersPopover/Margin/VBox/LayersGrid/ShowCitiesCheck
@onready var reset_cam_btn: Button = $UI/LayersPopover/Margin/VBox/ButtonsRow/ResetCamBtn

@onready var toast_panel: PanelContainer = $UI/ToastPanel
@onready var toast_label: Label = $UI/ToastPanel/ToastLabel
@onready var modals_layer: GameModals = $UI/ModalsLayer
@onready var settings_modal: SettingsModal = $UI/SettingsModal

@onready var foreign_panel: PanelContainer = $UI/ForeignPanel
@onready var foreign_flag: TextureRect = $UI/ForeignPanel/Margin/VBox/Header/Flag
@onready var foreign_country_name: Label = $UI/ForeignPanel/Margin/VBox/Header/TitleVBox/CountryName
@onready var foreign_prov_sub: Label = $UI/ForeignPanel/Margin/VBox/Header/TitleVBox/ProvSub
@onready var foreign_gov_icon: TextureRect = $UI/ForeignPanel/Margin/VBox/Header/GovIcon
@onready var close_foreign_btn: Button = $UI/ForeignPanel/Margin/VBox/Header/CloseForeignBtn
@onready var foreign_info_label: RichTextLabel = $UI/ForeignPanel/Margin/VBox/InfoLabel
@onready var btn_embassy: Button = $UI/ForeignPanel/Margin/VBox/BtnEmbassy
@onready var btn_alliance: Button = $UI/ForeignPanel/Margin/VBox/BtnAlliance
@onready var btn_war: Button = $UI/ForeignPanel/Margin/VBox/BtnWar
@onready var btn_open_dip: Button = $UI/ForeignPanel/Margin/VBox/BtnOpenDip

@onready var map_modes_bar: GridContainer = $UI/BottomRightDock/MapModesPanel/Margin/VBox/ModesRow
@onready var legend_label: RichTextLabel = $UI/BottomRightDock/MapModesPanel/Margin/VBox/LegendLabel
@onready var minimap_rect: TextureRect = $UI/BottomRightDock/MinimapPanel/Margin/MinimapAspect/MinimapRect
@onready var camera_box: ReferenceRect = $UI/BottomRightDock/MinimapPanel/Margin/MinimapAspect/MinimapRect/CameraBox
@onready var top_bar: PanelContainer = $UI/TopBar
@onready var bottom_right_dock: VBoxContainer = $UI/BottomRightDock
@onready var sun_light: DirectionalLight3D = $Lighting/DirectionalLight3D
@onready var rivers_layer: MeshInstance3D = $MapLayers/Rivers
@onready var roads_layer: MeshInstance3D = $MapLayers/Roads
@onready var map_labels_layer: Control = $UI/MapLabels
@onready var cities_layer: MultiMeshInstance3D = $Objects/Cities
@onready var secondary_cities_layer: MultiMeshInstance3D = $Objects/SecondaryCities

var coords: MapCoordinates = MapCoordinates.new()
var road_network: RoadNetworkType = RoadNetworkType.new()
var map_config: Dictionary = {}
var terrain_material: ShaderMaterial
var ocean_material: ShaderMaterial

var _selected_province_id: String = ""
var _selected_subprovince_id: String = ""
var _resource_value_labels: Dictionary = {}
var _resource_containers: Dictionary = {}
var _cycle_army_idx: int = -1
var _selection_box_overlay: Panel
var _toast_stack: VBoxContainer
var _ai_turn_banner: PanelContainer
var _ai_banner_flag: TextureRect
var _ai_banner_title: Label
var _ai_banner_sub: Label
var _ai_banner_pb: ProgressBar
var _is_ai_playback_active: bool = false
var _skip_ai_playback: bool = false
var _ai_playback_tween: Tween
var _ai_actions_queue: Array[Dictionary] = []
var _ai_actions_idx: int = 0

var _city_panel_ctrl: CitySidePanelController = CitySidePanelController.new()
var _foreign_ctrl: ForeignPanelController = ForeignPanelController.new()
var _army_hud_ctrl: ArmyHudController = ArmyHudController.new()
var _minimap_ctrl: MinimapController = MinimapController.new()
var _save_load_modal: SaveLoadModal
var _biome_pack: BiomePackType = BiomePackType.new()
var _prop_scatter: PropScatterType
var _placed_buildings: PlacedBuildingsType
var _map_constructor: MapConstructorType


func _ready() -> void:
	map_config = _load_json("res://data/map/map_config.json")
	if map_config.is_empty():
		push_error("WorldManager: map_config.json is missing! Run python greece_map_generator/main.py --stage all first.")
		return

	coords.configure(map_config)
	road_network = GameState.get_road_network()
	if road_network == null:
		road_network = RoadNetworkType.new()
		road_network.configure(_load_json("res://data/map/road_network.json"))

	if not GameState.is_game_active:
		GameState.start_new_game("attica")

	_create_materials()
	_setup_background_desk()
	terrain_manager.setup(coords, map_config, terrain_material, ocean_material)
	territory_manager.setup(map_config, terrain_material, ocean_material)
	history_manager.setup()
	_setup_biome_pack_and_objects()
	camera.configure(coords)
	territory_selector.setup(camera, coords, terrain_manager, territory_manager)
	territory_selector.intercept_left_click = _try_pick_army_at_uv
	if army_manager != null:
		army_manager.setup(coords, terrain_manager, road_network, camera, map_labels_layer)
	map_renderer.setup(coords, terrain_manager, camera, history_manager, territory_manager, army_manager)

	_setup_overlay_widgets()
	_setup_save_load_modal()
	_setup_hud_controllers()
	_setup_map_constructor()
	_connect_signals()
	_setup_resources_bar()
	_setup_nav_rail()
	_setup_layers_controls()
	_setup_map_modes_bar()
	_on_map_mode_changed("political")

	_update_header(GameState.current_turn, GameState.current_year)
	_update_reports_badge()
	territory_manager.refresh_siege_overlay()
	_on_viewport_resized()

	var start_prov: Dictionary = territory_manager.provinces_by_id.get(GameState.player_country_id, {})
	var start_nid: int = int(start_prov.get("numeric_id", 1))
	territory_manager.set_selected_numeric_id(start_nid)
	_focus_on_player_capital()
	_animate_hud_intro()

	if GameState.launch_constructor_mode:
		GameState.launch_constructor_mode = false
		_open_map_constructor(true)


func _setup_overlay_widgets() -> void:
	var ui_layer: CanvasLayer = $UI
	if ui_layer == null:
		return
	if toast_panel != null:
		toast_panel.visible = false

	# Drag box-selection rectangle
	_selection_box_overlay = Panel.new()
	_selection_box_overlay.name = "SelectionBoxOverlay"
	_selection_box_overlay.visible = false
	_selection_box_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box_sb := StyleBoxFlat.new()
	box_sb.bg_color = Color(0.91, 0.79, 0.49, 0.16)
	box_sb.border_color = Color(0.95, 0.84, 0.52, 0.92)
	box_sb.set_border_width_all(2)
	box_sb.set_corner_radius_all(3)
	_selection_box_overlay.add_theme_stylebox_override("panel", box_sb)
	ui_layer.add_child(_selection_box_overlay)
	ui_layer.move_child(_selection_box_overlay, 1)

	# Stacked toast container (top-center below TopBar)
	_toast_stack = VBoxContainer.new()
	_toast_stack.name = "ToastStack"
	_toast_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast_stack.anchor_left = 0.5
	_toast_stack.anchor_right = 0.5
	_toast_stack.anchor_top = 0.0
	_toast_stack.anchor_bottom = 0.0
	_toast_stack.offset_left = -250.0
	_toast_stack.offset_right = 250.0
	_toast_stack.offset_top = 64.0
	_toast_stack.offset_bottom = 260.0
	_toast_stack.add_theme_constant_override("separation", 6)
	ui_layer.add_child(_toast_stack)

	# AI Turn Indicator Banner (top-center above toasts)
	_ai_turn_banner = PanelContainer.new()
	_ai_turn_banner.name = "AITurnBanner"
	_ai_turn_banner.visible = false
	_ai_turn_banner.mouse_filter = Control.MOUSE_FILTER_STOP
	_ai_turn_banner.theme_type_variation = &"SubtlePanel"
	_ai_turn_banner.anchor_left = 0.5
	_ai_turn_banner.anchor_right = 0.5
	_ai_turn_banner.anchor_top = 0.0
	_ai_turn_banner.anchor_bottom = 0.0
	_ai_turn_banner.offset_left = -240.0
	_ai_turn_banner.offset_right = 240.0
	_ai_turn_banner.offset_top = 64.0
	_ai_turn_banner.offset_bottom = 136.0
	ui_layer.add_child(_ai_turn_banner)

	var mg := MarginContainer.new()
	mg.add_theme_constant_override("margin_left", 14)
	mg.add_theme_constant_override("margin_right", 14)
	mg.add_theme_constant_override("margin_top", 8)
	mg.add_theme_constant_override("margin_bottom", 8)
	_ai_turn_banner.add_child(mg)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	mg.add_child(hb)

	_ai_banner_flag = TextureRect.new()
	_ai_banner_flag.custom_minimum_size = Vector2(36, 36)
	_ai_banner_flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ai_banner_flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hb.add_child(_ai_banner_flag)

	var tvb := VBoxContainer.new()
	tvb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tvb.add_theme_constant_override("separation", 3)
	hb.add_child(tvb)

	_ai_banner_title = Label.new()
	_ai_banner_title.theme_type_variation = &"SectionHeader"
	_ai_banner_title.text = "Ход держав Эллады..."
	tvb.add_child(_ai_banner_title)

	_ai_banner_sub = Label.new()
	_ai_banner_sub.theme_type_variation = &"MutedLabel"
	_ai_banner_sub.text = ""
	tvb.add_child(_ai_banner_sub)

	_ai_banner_pb = ProgressBar.new()
	_ai_banner_pb.custom_minimum_size = Vector2(0, 8)
	_ai_banner_pb.show_percentage = false
	tvb.add_child(_ai_banner_pb)

	var skip_btn := Button.new()
	skip_btn.text = "Пропустить"
	skip_btn.pressed.connect(func() -> void:
		_skip_ai_playback = true
		_finish_ai_playback()
	)
	hb.add_child(skip_btn)


func _setup_save_load_modal() -> void:
	var ui_layer: CanvasLayer = $UI
	if ui_layer == null:
		return
	_save_load_modal = SaveLoadModal.new()
	_save_load_modal.toast_requested.connect(_show_toast)
	_save_load_modal.save_loaded.connect(func() -> void:
		territory_manager.refresh_ownership_colors()
		territory_manager.refresh_fog_mask()
		territory_manager.refresh_siege_overlay()
		map_renderer.rebuild_country_labels()
		map_renderer.refresh_siege_badges()
		_update_header(GameState.current_turn, GameState.current_year)
		_update_reports_badge()
		_army_hud_ctrl.refresh()
		_foreign_ctrl.hide()
		_set_side_panel_open(false)
		_focus_on_player_capital()
	)
	ui_layer.add_child(_save_load_modal)


func _setup_hud_controllers() -> void:
	var ask_cb: Callable = func(title: String, msg: String, cb: Callable, ok_txt: String, is_danger: bool = true) -> void:
		if modals_layer != null:
			modals_layer.ask_confirm(title, msg, cb, ok_txt, is_danger)

	var on_army_pick := func(aid: String) -> void:
		if army_manager != null:
			army_manager.set_selected_army(aid)

	_city_panel_ctrl.setup(
		{
			"side_panel": side_panel,
			"province_owner_flag": province_owner_flag,
			"province_owner_gov": province_owner_gov,
			"province_biome_icon": province_biome_icon,
			"province_info_label": province_info_label,
			"deposits_row": deposits_row,
			"city_select": city_select,
			"city_summary_label": city_summary_label,
			"buildings_list": buildings_list,
		},
		_show_toast,
		on_army_pick,
		ask_cb
	)

	var open_dip := func() -> void:
		_open_modal("diplomacy")
	var has_army := func() -> bool:
		return _army_hud_ctrl.has_player_army_selected()

	_foreign_ctrl.setup(
		{
			"foreign_panel": foreign_panel,
			"foreign_flag": foreign_flag,
			"foreign_country_name": foreign_country_name,
			"foreign_prov_sub": foreign_prov_sub,
			"foreign_gov_icon": foreign_gov_icon,
			"close_foreign_btn": close_foreign_btn,
			"foreign_info_label": foreign_info_label,
			"btn_embassy": btn_embassy,
			"btn_alliance": btn_alliance,
			"btn_war": btn_war,
			"btn_open_dip": btn_open_dip,
		},
		_show_toast,
		open_dip,
		_issue_army_march_to,
		ask_cb,
		has_army
	)

	var refresh_side := func() -> void:
		_city_panel_ctrl.refresh_side_army_box()

	_army_hud_ctrl.setup(
		$UI,
		army_manager,
		_show_toast,
		refresh_side,
		ask_cb
	)

	_minimap_ctrl.setup(minimap_rect, camera_box, coords, camera, territory_manager, map_config, _load_tex)


func _connect_signals() -> void:
	camera.view_changed.connect(_on_camera_view_changed)
	territory_manager.province_hovered.connect(_on_province_hovered)
	territory_manager.province_selected.connect(_on_province_selected)
	territory_manager.subprovince_hovered.connect(_on_subprovince_hovered)
	territory_manager.subprovince_selected.connect(_on_subprovince_selected)
	territory_manager.map_mode_changed.connect(_on_map_mode_changed)
	territory_selector.uv_picked.connect(_on_uv_picked)
	territory_selector.move_order_requested.connect(_on_move_order_requested)
	territory_selector.box_selection_updated.connect(_on_box_selection_updated)
	territory_selector.box_selection_finished.connect(_on_box_selection_finished)
	territory_selector.army_hover_uv.connect(_on_army_hover_uv)
	if army_manager != null:
		army_manager.army_selected.connect(_on_army_selected)
		army_manager.selection_changed.connect(func(_ids: Array[String]) -> void:
			_army_hud_ctrl.refresh()
			_foreign_ctrl.refresh()
		)

	GameState.turn_changed.connect(_on_turn_changed)
	GameState.city_updated.connect(_on_city_updated)
	GameState.armies_updated.connect(func() -> void:
		territory_manager.refresh_siege_overlay()
		map_renderer.refresh_siege_badges()
		_army_hud_ctrl.refresh()
		_city_panel_ctrl.refresh_side_army_box()
	)
	GameState.turn_events_updated.connect(func(_evs: Array) -> void:
		_update_reports_badge()
	)
	GameState.battle_resolved.connect(func(rep: Dictionary) -> void:
		var win_id: String = str(rep.get("winner_id", ""))
		var win_name: String = str(GameData.get_province(win_id).get("country_name", win_id))
		_show_toast("Битва при %s — победа %s" % [str(rep.get("subprovince_name", "")), win_name])
	)
	GameState.mini_province_captured.connect(func(sub_id: String, _old_o: String, new_o: String) -> void:
		var sdata: Dictionary = GameData.get_subprovince(sub_id)
		var cname: String = str(GameData.get_province(new_o).get("country_name", new_o))
		_show_toast("Область «%s» перешла под контроль %s" % [str(sdata.get("name", sub_id)), cname])
		territory_manager.refresh_siege_overlay()
		map_renderer.rebuild_country_labels()
		map_renderer.refresh_siege_badges()
		_army_hud_ctrl.refresh()
		_foreign_ctrl.refresh()
	)
	if get_viewport() != null:
		get_viewport().size_changed.connect(_on_viewport_resized)
	GameState.country_updated.connect(func(cid: String) -> void:
		if cid == GameState.player_country_id:
			_update_header(GameState.current_turn, GameState.current_year)
		if not _selected_province_id.is_empty():
			if (side_panel != null and side_panel.visible) or _foreign_ctrl.is_open():
				var p: Dictionary = territory_manager.provinces_by_id.get(_selected_province_id, {})
				if not p.is_empty():
					_on_province_selected(p)
	)


func _setup_layers_controls() -> void:
	if close_side_btn != null:
		close_side_btn.pressed.connect(func() -> void: _set_side_panel_open(false))
	if opacity_slider != null:
		opacity_slider.value_changed.connect(func(val: float) -> void:
			territory_manager.set_political_opacity(val)
		)
	if exag_slider != null:
		exag_slider.min_value = 0.5
		exag_slider.max_value = 3.0
		exag_slider.value = terrain_manager.current_exaggeration
		exag_slider.value_changed.connect(func(val: float) -> void:
			terrain_manager.set_elevation_exaggeration(val)
		)
	if reset_cam_btn != null:
		reset_cam_btn.pressed.connect(func() -> void: camera.reset_view())
	if next_turn_btn != null:
		next_turn_btn.pressed.connect(_on_end_turn_pressed)
	if show_rivers_check != null and rivers_layer != null:
		show_rivers_check.toggled.connect(func(on: bool) -> void: rivers_layer.visible = on)
	if show_roads_check != null and roads_layer != null:
		show_roads_check.toggled.connect(func(on: bool) -> void: roads_layer.visible = on)
	if show_labels_check != null and map_labels_layer != null:
		show_labels_check.toggled.connect(func(on: bool) -> void: map_labels_layer.visible = on)
	if show_cities_check != null:
		show_cities_check.toggled.connect(func(on: bool) -> void:
			if cities_layer != null:
				cities_layer.visible = on
			if secondary_cities_layer != null:
				secondary_cities_layer.visible = on
		)


func _focus_on_player_capital() -> void:
	var prov: Dictionary = territory_manager.provinces_by_id.get(GameState.player_country_id, {})
	if prov.is_empty():
		return
	var cuv: Array = prov.get("capital_uv", [0.5, 0.5])
	camera.focus_uv(coords, Vector2(float(cuv[0]), float(cuv[1])), 320.0)


func _animate_hud_intro() -> void:
	if left_nav_rail != null:
		left_nav_rail.modulate.a = 0.0
		var tw := left_nav_rail.create_tween()
		tw.tween_property(left_nav_rail, "modulate:a", 1.0, 0.25)


func _set_side_panel_open(open: bool) -> void:
	if open:
		if modals_layer != null and modals_layer.visible:
			modals_layer.close_modal()
		_foreign_ctrl.hide()
	if side_panel != null:
		side_panel.visible = open
	if btn_province != null:
		btn_province.set_pressed_no_signal(open)


func _setup_resources_bar() -> void:
	if resources_row == null:
		return
	for ch in resources_row.get_children():
		ch.queue_free()
	_resource_value_labels.clear()
	_resource_containers.clear()

	for r_var in GameData.primary_resources:
		var r: Dictionary = r_var
		var rid: String = str(r.get("id", ""))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 5)
		hb.tooltip_text = "%s\n%s" % [str(r.get("name", rid)), str(r.get("description", ""))]

		var ico := TextureRect.new()
		ico.custom_minimum_size = Vector2(24, 24)
		ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ico.texture = GameAssets.get_resource_icon(rid)
		hb.add_child(ico)

		var lbl := Label.new()
		lbl.text = "0"
		hb.add_child(lbl)
		_resource_value_labels[rid] = lbl
		_resource_containers[rid] = hb
		resources_row.add_child(hb)


func _setup_nav_rail() -> void:
	if modals_layer != null:
		modals_layer.toast_requested.connect(_show_toast)
		modals_layer.modal_closed.connect(_sync_nav_buttons)

	if btn_country != null:
		btn_country.pressed.connect(func() -> void: _open_modal("country"))
	if btn_province != null:
		btn_province.pressed.connect(func() -> void:
			if btn_province.button_pressed:
				_foreign_ctrl.hide()
				var pid: String = GameState.player_country_id
				var own_provs: Array[String] = GameState.get_owned_provinces(pid)
				if not own_provs.is_empty() and (_selected_province_id.is_empty() or str(GameState.province_owners.get(_selected_province_id, "")) != pid):
					var p: Dictionary = territory_manager.provinces_by_id.get(own_provs[0], {})
					if not p.is_empty():
						territory_manager.set_selected_numeric_id(int(p.get("numeric_id", 1)))
			_set_side_panel_open(btn_province.button_pressed)
		)
	if btn_government != null:
		btn_government.pressed.connect(func() -> void: _open_modal("government"))
	if btn_laws != null:
		btn_laws.pressed.connect(func() -> void: _open_modal("laws"))
	if btn_senate != null:
		btn_senate.pressed.connect(func() -> void: _open_modal("senate"))
	if btn_resources != null:
		btn_resources.pressed.connect(func() -> void: _open_modal("resources"))
	if btn_tech != null:
		btn_tech.pressed.connect(func() -> void: _open_modal("tech"))
	if btn_diplomacy != null:
		btn_diplomacy.pressed.connect(func() -> void: _open_modal("diplomacy"))
	if btn_stats != null:
		btn_stats.pressed.connect(func() -> void: _open_modal("statistics"))
	if stats_quick_btn != null:
		stats_quick_btn.pressed.connect(func() -> void: _open_modal("statistics"))
	if btn_reports != null:
		btn_reports.pressed.connect(func() -> void: _open_modal("reports"))
	if reports_quick_btn != null:
		reports_quick_btn.pressed.connect(func() -> void: _open_modal("reports"))
	if btn_layers != null and layers_popover != null:
		btn_layers.toggled.connect(func(on: bool) -> void:
			if on:
				layers_popover.visible = true
				UIAnimator.animate_panel_in.call_deferred(layers_popover, Vector2.ZERO, 0.18)
			else:
				UIAnimator.animate_panel_out(layers_popover, 0.14)
		)
	if btn_constructor != null:
		btn_constructor.pressed.connect(func() -> void:
			_open_map_constructor(false)
		)
	if btn_save_load != null:
		btn_save_load.pressed.connect(func() -> void:
			if _save_load_modal != null:
				_save_load_modal.open(true)
		)
	if btn_settings != null and settings_modal != null:
		btn_settings.pressed.connect(func() -> void:
			settings_modal.open()
		)
	if btn_menu != null:
		btn_menu.pressed.connect(_request_return_to_menu)


func _request_return_to_menu() -> void:
	if GameState.is_dirty_unsaved and modals_layer != null:
		var on_exit := func() -> void:
			get_tree().change_scene_to_file("res://scenes/menu/title_menu.tscn")
		modals_layer.ask_confirm(
			"Выход в главное меню",
			"У вас есть несохранённый прогресс (автосохранение делается каждый ход). Выйти в главное меню?",
			on_exit,
			"Выйти"
		)
	else:
		get_tree().change_scene_to_file("res://scenes/menu/title_menu.tscn")


func _open_modal(modal_id: String) -> void:
	_set_side_panel_open(false)
	_foreign_ctrl.hide()
	if modals_layer != null:
		modals_layer.open_modal(modal_id)
	_sync_nav_buttons()


func _sync_nav_buttons() -> void:
	var active_id: String = modals_layer.get_current_modal_id() if modals_layer != null else ""
	var map := {
		"country": btn_country,
		"government": btn_government,
		"laws": btn_laws,
		"senate": btn_senate,
		"resources": btn_resources,
		"tech": btn_tech,
		"diplomacy": btn_diplomacy,
		"statistics": btn_stats,
		"reports": btn_reports,
	}
	for k in map.keys():
		var b: Button = map[k] as Button
		if b != null:
			b.modulate = Color(1.0, 0.88, 0.56, 1.0) if str(k) == active_id else Color.WHITE


func _show_toast(message: String, is_error: bool = false) -> void:
	if _toast_stack == null:
		return
	var guard := 0
	while _toast_stack.get_child_count() >= 3 and guard < 12:
		guard += 1
		var oldest := _toast_stack.get_child(0)
		_toast_stack.remove_child(oldest)
		if is_instance_valid(oldest):
			oldest.queue_free()

	var card := PanelContainer.new()
	card.theme_type_variation = &"SubtlePanel"
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.modulate.a = 0.0
	var mg := MarginContainer.new()
	mg.add_theme_constant_override("margin_left", 14)
	mg.add_theme_constant_override("margin_right", 14)
	mg.add_theme_constant_override("margin_top", 6)
	mg.add_theme_constant_override("margin_bottom", 6)
	card.add_child(mg)

	var lbl := Label.new()
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.modulate = Color(0.95, 0.50, 0.46, 1.0) if is_error else Color(0.95, 0.88, 0.68, 1.0)
	lbl.text = message
	mg.add_child(lbl)
	_toast_stack.add_child(card)

	var tw := card.create_tween()
	tw.tween_property(card, "modulate:a", 1.0, 0.16)
	tw.tween_interval(2.5)
	tw.tween_property(card, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func() -> void:
		if is_instance_valid(card):
			card.queue_free()
	)


func _setup_map_modes_bar() -> void:
	if map_modes_bar == null:
		return
	for child in map_modes_bar.get_children():
		child.queue_free()
	var modes: Array = [
		{"id": "political", "label": "1. Политика"},
		{"id": "diplomacy", "label": "2. Отношения"},
		{"id": "empire", "label": "3. Империя"},
		{"id": "resources", "label": "4. Ресурсы"},
		{"id": "army", "label": "5. Армия"},
		{"id": "government", "label": "6. Правление"},
		{"id": "biomes", "label": "7. Биомы"},
	]
	for m_var in modes:
		var m: Dictionary = m_var
		var btn: Button = Button.new()
		btn.text = str(m["label"])
		btn.add_theme_font_size_override("font_size", 11)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.toggle_mode = true
		btn.button_pressed = (str(m["id"]) == territory_manager.current_map_mode)
		btn.pressed.connect(_on_map_mode_btn_pressed.bind(str(m["id"])))
		map_modes_bar.add_child(btn)


func _on_map_mode_btn_pressed(mode_id: String) -> void:
	territory_manager.set_map_mode(mode_id)


func _on_map_mode_changed(mode_id: String) -> void:
	if legend_label != null:
		legend_label.text = territory_manager.get_map_mode_legend(mode_id)
	if map_modes_bar != null:
		var ids: Array[String] = ["political", "diplomacy", "empire", "resources", "army", "government", "biomes"]
		var children: Array = map_modes_bar.get_children()
		for i in range(mini(children.size(), ids.size())):
			var b: Button = children[i] as Button
			if b != null:
				b.set_pressed_no_signal(ids[i] == mode_id)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var ke: InputEventKey = event as InputEventKey
	if not ke.pressed or ke.echo:
		return
	if (_save_load_modal != null and _save_load_modal.visible) or (settings_modal != null and settings_modal.visible):
		return
	if modals_layer != null and modals_layer.is_confirm_open():
		return

	match ke.keycode:
		KEY_F9:
			if _map_constructor != null:
				if _map_constructor.is_active:
					_map_constructor.close()
				else:
					_open_map_constructor(false)
			get_viewport().set_input_as_handled()
		KEY_1:
			if _map_constructor == null or not _map_constructor.is_active:
				territory_manager.set_map_mode("political")
		KEY_2:
			if _map_constructor == null or not _map_constructor.is_active:
				territory_manager.set_map_mode("diplomacy")
		KEY_3:
			if _map_constructor == null or not _map_constructor.is_active:
				territory_manager.set_map_mode("empire")
		KEY_4:
			if _map_constructor == null or not _map_constructor.is_active:
				territory_manager.set_map_mode("resources")
		KEY_5:
			if _map_constructor == null or not _map_constructor.is_active:
				territory_manager.set_map_mode("army")
		KEY_6:
			if _map_constructor == null or not _map_constructor.is_active:
				territory_manager.set_map_mode("government")
		KEY_7:
			if _map_constructor == null or not _map_constructor.is_active:
				territory_manager.set_map_mode("biomes")
		KEY_SPACE:
			if _map_constructor != null and _map_constructor.is_active:
				return
			if modals_layer == null or not modals_layer.visible:
				if _is_ai_playback_active:
					_skip_ai_playback = true
					_finish_ai_playback()
				else:
					_on_end_turn_pressed()
				get_viewport().set_input_as_handled()
		KEY_TAB:
			if _map_constructor != null and _map_constructor.is_active:
				return
			_cycle_next_army()
			get_viewport().set_input_as_handled()
		KEY_ESCAPE:
			if _map_constructor != null and _map_constructor.is_active:
				_map_constructor.close()
				get_viewport().set_input_as_handled()
				return
			if _is_ai_playback_active:
				_skip_ai_playback = true
				_finish_ai_playback()
			elif army_manager != null and (not army_manager.selected_army_id.is_empty() or not army_manager.selected_army_ids.is_empty()):
				army_manager.set_selected_army("")
			elif side_panel != null and side_panel.visible:
				_set_side_panel_open(false)
			elif _foreign_ctrl.is_open():
				_foreign_ctrl.hide()
			elif layers_popover != null and layers_popover.visible:
				layers_popover.visible = false
				if btn_layers != null:
					btn_layers.set_pressed_no_signal(false)
			else:
				_request_return_to_menu()
			get_viewport().set_input_as_handled()


func _cycle_next_army() -> void:
	if army_manager == null:
		return
	var my_armies: Array[Dictionary] = GameState.get_country_armies(GameState.player_country_id)
	if my_armies.is_empty():
		_show_toast("Нет доступных армий", true)
		return
	var ready_armies: Array[Dictionary] = []
	for a in my_armies:
		if int(a.get("moves_left", 0)) > 0:
			ready_armies.append(a)
	var pool: Array[Dictionary] = ready_armies if not ready_armies.is_empty() else my_armies
	_cycle_army_idx = (_cycle_army_idx + 1) % pool.size()
	var picked: Dictionary = pool[_cycle_army_idx]
	army_manager.set_selected_army(str(picked["id"]))
	var uv_arr: Array = picked.get("current_uv", [0.5, 0.5])
	camera.focus_uv(coords, Vector2(float(uv_arr[0]), float(uv_arr[1])), minf(camera.size, 260.0))
	_show_toast("Армия: %s (ходов: %d)" % [str(picked.get("name", "")), int(picked.get("moves_left", 0))])


func _setup_background_desk() -> void:
	var bg_tex: ImageTexture = _load_tex("res://assets/images/strategiekarte_bg.jpg")
	if bg_tex == null:
		return
	var bg_layer := CanvasLayer.new()
	bg_layer.name = "BackgroundCanvas"
	bg_layer.layer = -10
	add_child(bg_layer)
	move_child(bg_layer, 0)

	var bg_rect := TextureRect.new()
	bg_rect.name = "BackgroundDesk"
	bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg_rect.texture = bg_tex

	var bg_shader: Shader = load("res://shaders/blurred_desk_bg.gdshader") as Shader
	if bg_shader != null:
		var sm := ShaderMaterial.new()
		sm.shader = bg_shader
		sm.set_shader_parameter("blur_radius", 7.0)
		sm.set_shader_parameter("darken", 0.18)
		bg_rect.material = sm
	bg_layer.add_child(bg_rect)


func _create_materials() -> void:
	var assets: Dictionary = map_config.get("assets", {})
	var water_data_tex: ImageTexture = _load_tex(str(assets.get("water_data", "res://assets/map/water_data.png")))
	var fog_clouds_tex: ImageTexture = _load_tex("res://assets/textures/map/fog_clouds.png")
	var terrain_detail_tex: ImageTexture = _load_tex("res://assets/textures/map/terrain_detail.png")
	var water_na_tex: ImageTexture = _load_tex("res://assets/textures/map/water_normal_a.png")
	var water_nb_tex: ImageTexture = _load_tex("res://assets/textures/map/water_normal_b.png")
	var water_foam_tex: ImageTexture = _load_tex("res://assets/textures/map/water_foam.png")

	terrain_material = ShaderMaterial.new()
	terrain_material.shader = load("res://shaders/terrain.gdshader")
	terrain_material.set_shader_parameter("albedo_relief_tex", _load_tex(str(assets.get("albedo_relief", ""))))
	terrain_material.set_shader_parameter("normal_map_tex", _load_tex(str(assets.get("normal_map", ""))))
	var b_path: String = str(assets.get("subprovince_borders", assets.get("territory_borders", "")))
	terrain_material.set_shader_parameter("subprovince_borders_tex", _load_tex(b_path))
	if water_data_tex != null:
		terrain_material.set_shader_parameter("water_data_tex", water_data_tex)
		terrain_material.set_shader_parameter("has_water_data", true)
	if terrain_detail_tex != null:
		terrain_material.set_shader_parameter("terrain_detail_tex", terrain_detail_tex)
		terrain_material.set_shader_parameter("has_terrain_detail", true)
	if fog_clouds_tex != null:
		terrain_material.set_shader_parameter("fog_clouds_tex", fog_clouds_tex)
		terrain_material.set_shader_parameter("has_fog_clouds", true)

	ocean_material = ShaderMaterial.new()
	ocean_material.shader = load("res://shaders/water.gdshader")
	ocean_material.set_shader_parameter("water_depth_tex", _load_tex(str(assets.get("water_depth", ""))))
	ocean_material.set_shader_parameter("land_mask_tex", _load_tex(str(assets.get("land_mask", ""))))
	if water_data_tex != null:
		ocean_material.set_shader_parameter("water_data_tex", water_data_tex)
		ocean_material.set_shader_parameter("has_water_data", true)
	if water_na_tex != null and water_nb_tex != null and water_foam_tex != null:
		ocean_material.set_shader_parameter("water_normal_a_tex", water_na_tex)
		ocean_material.set_shader_parameter("water_normal_b_tex", water_nb_tex)
		ocean_material.set_shader_parameter("water_foam_tex", water_foam_tex)
		ocean_material.set_shader_parameter("has_water_textures", true)
	if fog_clouds_tex != null:
		ocean_material.set_shader_parameter("fog_clouds_tex", fog_clouds_tex)
		ocean_material.set_shader_parameter("has_fog_clouds", true)


func _load_tex(path: String) -> ImageTexture:
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var img: Image = Image.load_from_file(ProjectSettings.globalize_path(path))
	if img == null:
		return null
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	return parsed as Dictionary if typeof(parsed) == TYPE_DICTIONARY else {}


func _on_camera_view_changed(focus_pos: Vector3, ortho_size: float) -> void:
	terrain_manager.update_lod(focus_pos, ortho_size)
	_minimap_ctrl.update_camera_box(focus_pos, ortho_size)


func _on_turn_changed(turn: int, year: int) -> void:
	_update_header(turn, year)
	if turn_label != null:
		UIAnimator.pulse_flash(turn_label, Color(1.35, 1.25, 0.85, 1.0), 0.45)
	territory_manager.refresh_ownership_colors()
	territory_manager.refresh_siege_overlay()
	map_renderer.refresh_siege_badges()
	map_renderer.rebuild_country_labels()
	_city_panel_ctrl.refresh_selected_city_ui()
	_foreign_ctrl.refresh()
	_minimap_ctrl.refresh_markers()


func _on_city_updated(city_id: String) -> void:
	if city_id == _city_panel_ctrl.selected_city_id:
		_city_panel_ctrl.refresh_city_dropdown_labels()
		_city_panel_ctrl.refresh_selected_city_ui()
	_update_header(GameState.current_turn, GameState.current_year)


func _update_reports_badge() -> void:
	var b_cnt: int = GameState.battle_reports.size()
	var e_cnt: int = GameState.turn_events_log.size()
	if reports_quick_btn != null:
		reports_quick_btn.text = "Бои (%d) / События (%d)" % [b_cnt, e_cnt] if b_cnt > 0 else "События (%d)" % e_cnt
	if btn_reports != null:
		btn_reports.text = "События (%d)" % (b_cnt + e_cnt) if (b_cnt + e_cnt) > 0 else "События и бои"


func _update_header(turn: int, year: int) -> void:
	var pid: String = GameState.player_country_id
	var player_prov: Dictionary = GameData.get_province(pid)
	var player_name: String = str(player_prov.get("country_name", pid))
	var country: Dictionary = GameState.countries.get(pid, {})
	var gov_id: String = str(country.get("government", "monarchy"))
	var gov_data: Dictionary = GameData.get_government(gov_id)

	if player_flag != null:
		player_flag.texture = GameAssets.get_country_flag(pid)
	if player_gov_icon != null:
		player_gov_icon.texture = GameAssets.get_government_icon(gov_id)
		player_gov_icon.tooltip_text = str(gov_data.get("name", gov_id))
	if header_label != null:
		header_label.text = player_name
	if turn_label != null:
		turn_label.text = "%s  |  Ход %d / 200" % [GameState.format_year(year), turn]

	var res: Dictionary = country.get("resources", {})
	var inc: Dictionary = GameState.get_turn_income_preview(pid)
	var mods: Dictionary = inc.get("modifiers", {})
	var max_stock: int = int(round(5000.0 * (1.0 + float(mods.get("resource_storage_cap", 0.0)))))

	for rid_var in _resource_value_labels.keys():
		var rid: String = str(rid_var)
		var lbl: Label = _resource_value_labels[rid] as Label
		var hb: Control = _resource_containers.get(rid) as Control
		var amt: int = int(res.get(rid, 0))
		var delta: int = int(inc.get(rid, 0))
		if lbl != null:
			lbl.text = "%d (%+d)" % [amt, delta]
			if (rid == "food" or rid == "production") and amt >= int(float(max_stock) * 0.92):
				lbl.modulate = Color(0.95, 0.78, 0.38, 1.0)
			elif delta < 0:
				lbl.modulate = Color(0.92, 0.48, 0.44, 1.0)
			elif delta > 0:
				lbl.modulate = Color(0.62, 0.88, 0.68, 1.0)
			else:
				lbl.modulate = Color(0.94, 0.90, 0.82, 1.0)
		if hb != null:
			var r_data: Dictionary = GameData.get_primary_resource(rid)
			var cap_note: String = "\nСклад: %d / %d" % [amt, max_stock] if (rid == "food" or rid == "production") else ""
			hb.tooltip_text = "%s: %d (%+d/ход)%s\n%s" % [
				str(r_data.get("name", rid)), amt, delta, cap_note, str(r_data.get("description", ""))
			]


func _on_end_turn_pressed() -> void:
	if _is_ai_playback_active:
		return
	if next_turn_btn != null:
		next_turn_btn.disabled = true
	GameState.end_player_turn()
	_play_ai_turn_sequence()


func _play_ai_turn_sequence() -> void:
	var acts: Array[Dictionary] = GameState.ai_turn_actions
	if acts.is_empty() or not GameState.is_game_active:
		_finish_ai_playback()
		return
	_is_ai_playback_active = true
	_skip_ai_playback = false
	_ai_actions_queue = acts.duplicate()
	_ai_actions_idx = 0
	if _ai_turn_banner != null:
		_ai_turn_banner.visible = true
		UIAnimator.animate_panel_in.call_deferred(_ai_turn_banner, Vector2.ZERO, 0.16)
	_advance_ai_playback()


func _advance_ai_playback() -> void:
	if _skip_ai_playback or not is_inside_tree() or _ai_actions_idx >= _ai_actions_queue.size():
		_finish_ai_playback()
		return
	var act: Dictionary = _ai_actions_queue[_ai_actions_idx]
	var cid: String = str(act.get("country_id", ""))
	var cname: String = str(act.get("country_name", cid))
	var nid: int = int(act.get("numeric_id", 0))
	var summary: String = str(act.get("action_summary", "Развивает владения"))

	territory_manager.set_ai_active_territory_id(nid)
	if _ai_banner_flag != null:
		_ai_banner_flag.texture = GameAssets.get_country_flag(cid)
	if _ai_banner_title != null:
		_ai_banner_title.text = "Ход ИИ (%d / %d): %s" % [_ai_actions_idx + 1, _ai_actions_queue.size(), cname]
	if _ai_banner_sub != null:
		_ai_banner_sub.text = summary
	if _ai_banner_pb != null:
		_ai_banner_pb.max_value = float(maxi(1, _ai_actions_queue.size()))
		_ai_banner_pb.value = float(_ai_actions_idx + 1)

	# Animate visible explored AI troop marches smoothly along terrain roads
	if army_manager != null:
		var moves_arr: Variant = act.get("army_moves", [])
		if typeof(moves_arr) == TYPE_ARRAY:
			for mv_var in (moves_arr as Array):
				if typeof(mv_var) != TYPE_DICTIONARY:
					continue
				var mv: Dictionary = mv_var
				var pts_arr: Array = mv.get("waypoints", [])
				if pts_arr.size() >= 2:
					var pts_vec: Array[Vector2] = []
					for pv in pts_arr:
						pts_vec.append(pv as Vector2)
					army_manager.animate_army_along_points(str(mv.get("army_id", "")), pts_vec)

	_ai_actions_idx += 1
	if _ai_playback_tween != null and _ai_playback_tween.is_valid():
		_ai_playback_tween.kill()
	_ai_playback_tween = create_tween()
	_ai_playback_tween.tween_interval(0.32)
	_ai_playback_tween.tween_callback(_advance_ai_playback)


func _finish_ai_playback() -> void:
	_is_ai_playback_active = false
	if _ai_playback_tween != null and _ai_playback_tween.is_valid():
		_ai_playback_tween.kill()
	territory_manager.set_ai_active_territory_id(0)
	if _ai_turn_banner != null and _ai_turn_banner.visible:
		_ai_turn_banner.visible = false
	if next_turn_btn != null:
		next_turn_btn.disabled = false


func _on_viewport_resized() -> void:
	if not is_inside_tree() or get_viewport() == null:
		return
	var vp := get_viewport().get_visible_rect().size
	if vp.x <= 0.0:
		return
	if resources_row != null:
		resources_row.add_theme_constant_override("separation", 8 if vp.x < 1420.0 else 16)
	if side_panel != null:
		var max_r: float = clampf(610.0, 440.0, maxf(460.0, vp.x - 310.0))
		side_panel.offset_right = max_r
	if foreign_panel != null and foreign_panel.visible:
		_foreign_ctrl._refit_panel.call_deferred()
	if _toast_stack != null:
		var tw: float = minf(500.0, vp.x - 420.0)
		_toast_stack.offset_left = -tw * 0.5
		_toast_stack.offset_right = tw * 0.5
	if _ai_turn_banner != null:
		var bw: float = clampf(480.0, 340.0, vp.x - 420.0)
		_ai_turn_banner.offset_left = -bw * 0.5
		_ai_turn_banner.offset_right = bw * 0.5


func _on_box_selection_updated(rect: Rect2, active: bool) -> void:
	if _selection_box_overlay == null:
		return
	_selection_box_overlay.visible = active
	if active:
		_selection_box_overlay.position = rect.position
		_selection_box_overlay.size = rect.size


func _on_box_selection_finished(rect: Rect2, additive: bool) -> void:
	if army_manager == null:
		return
	var in_box: Array[String] = army_manager.get_armies_in_screen_rect(rect, true)
	if in_box.is_empty():
		return
	if additive:
		var combined: Array[String] = army_manager.selected_army_ids.duplicate()
		for aid in in_box:
			if not combined.has(aid):
				combined.append(aid)
		army_manager.set_selected_armies(combined)
	else:
		army_manager.set_selected_armies(in_box)
	if in_box.size() > 1:
		_show_toast("Выбрано отрядов рамкой: %d (ПКМ по карте — марш)" % in_box.size())
	elif in_box.size() == 1:
		var a: Dictionary = GameState.armies.get(in_box[0], {})
		_show_toast("Выбрана армия: %s" % str(a.get("name", "")))


func _on_army_hover_uv(uv: Vector2) -> void:
	if army_manager == null:
		return
	if uv.x < 0.0:
		army_manager.set_hovered_army("")
	else:
		army_manager.set_hovered_army(army_manager.pick_army_near_uv(uv, 0.022))


func _on_province_hovered(prov: Dictionary) -> void:
	if hover_label == null:
		return
	if prov.is_empty():
		hover_label.text = "Эгейское / Ионическое море"
	else:
		var pid: String = str(prov.get("id", ""))
		if not GameState.is_province_explored(GameState.player_country_id, pid):
			hover_label.text = "Неизведанные земли — отправьте войска для разведки"
			return
		var city_cnt: int = GameData.get_province_cities(pid).size()
		var bio_id: String = str(prov.get("dominant_biome", "mediterranean_hills"))
		var bio: Dictionary = GameData.get_biome(bio_id)
		hover_label.text = "%s (%s) — столица %s | Биом: %s | Городов: %d" % [
			str(prov.get("province_name", "")),
			str(prov.get("country_name", "")),
			str(prov.get("capital", "")),
			str(bio.get("name", bio_id)),
			city_cnt
		]


func _on_subprovince_hovered(sub: Dictionary) -> void:
	if hover_label == null or sub.is_empty():
		return
	var sid: String = str(sub.get("id", ""))
	if not territory_manager.is_subprovince_visible(sid):
		hover_label.text = "Неизведанные земли — отправьте войска для разведки"
		return
	var parent_pid: String = str(sub.get("parent_province_id", ""))
	var owner_id: String = GameState.get_subprovince_owner(sid)
	var owner_prov: Dictionary = GameData.get_province(owner_id)
	var prov: Dictionary = GameData.get_province(parent_pid)
	var bio_id: String = str(sub.get("dominant_biome", "mediterranean_hills"))
	var bio: Dictionary = GameData.get_biome(bio_id)
	var req_t: int = GameState.get_subprovince_capture_required(sid)
	var cap_tag: String = "Столица (%d х.)" % req_t if bool(sub.get("is_capital", false)) else "Область (%d х.)" % req_t

	var path_hint: String = ""
	var sel_army_ids: Array[String] = army_manager.get_selected_player_armies() if army_manager != null else ([] as Array[String])
	if not sel_army_ids.is_empty() and road_network != null:
		var army: Dictionary = GameState.armies.get(sel_army_ids[0], {})
		var from_sub: String = str(army.get("subprovince_id", ""))
		if not from_sub.is_empty() and from_sub != sid:
			var pcost: Dictionary = road_network.get_path_turn_cost(from_sub, sid, int(army.get("moves_left", 0)), int(army.get("max_moves", 2)))
			if bool(pcost.get("ok", false)):
				var sea_tag: String = " (море)" if bool(pcost.get("has_sea", false)) else ""
				var turns_need: int = int(pcost.get("turns", 0))
				path_hint = " | Марш%s: %d шаг. (%s)" % [
					sea_tag,
					int(pcost.get("steps", 0)),
					"за этот ход" if turns_need == 0 else "%d х." % turns_need
				]

	hover_label.text = "%s — [%s] %s (%s) | Биом: %s%s" % [
		str(prov.get("province_name", parent_pid)),
		str(sub.get("name", sid)),
		cap_tag,
		str(owner_prov.get("country_name", owner_id)),
		str(bio.get("name", bio_id)),
		path_hint
	]


func _on_subprovince_selected(sub: Dictionary) -> void:
	_selected_subprovince_id = str(sub.get("id", ""))
	_army_hud_ctrl.refresh()
	if not _selected_province_id.is_empty():
		var p: Dictionary = territory_manager.provinces_by_id.get(_selected_province_id, {})
		if not p.is_empty():
			_on_province_selected(p)


func _try_pick_army_at_uv(uv: Vector2) -> bool:
	if army_manager == null:
		return false
	var picked_aid: String = army_manager.pick_army_near_uv(uv, 0.024)
	if picked_aid.is_empty():
		return false
	var a: Dictionary = GameState.armies.get(picked_aid, {})
	if a.is_empty():
		return false
	var is_mine: bool = str(a.get("country_id", "")) == GameState.player_country_id
	if is_mine and territory_selector.last_click_shift:
		army_manager.toggle_army_selection(picked_aid)
	else:
		army_manager.set_selected_army(picked_aid)
	if is_mine:
		var cnt: int = army_manager.get_selected_player_armies().size()
		if cnt > 1:
			_show_toast("Выбрано отрядов: %d (ПКМ по карте — марш)" % cnt)
		else:
			_show_toast("Выбрана армия: %s (ПКМ по карте — марш по дороге)" % str(a.get("name", "")))
	else:
		var cname: String = str(GameData.get_province(str(a.get("country_id", ""))).get("country_name", ""))
		_show_toast("Осмотр армии (%s): %d воинов" % [cname, int(a.get("strength", 0))])
	return true


func _on_uv_picked(uv: Vector2, _hit_world: Vector3) -> void:
	if _selected_province_id.is_empty():
		return
	var active_owner: String = GameState.get_subprovince_owner(_selected_subprovince_id) if not _selected_subprovince_id.is_empty() else str(GameState.province_owners.get(_selected_province_id, _selected_province_id))
	if active_owner != GameState.player_country_id:
		return

	var best_city_id: String = ""
	var best_dist: float = 0.032
	for c_var in history_manager.cities:
		var c: Dictionary = c_var
		if GameState.get_city_owner(str(c.get("id", ""))) != GameState.player_country_id:
			continue
		var cu: float = float(c.get("u", 0.5))
		var cv: float = float(c.get("v", 0.5))
		var d: float = uv.distance_to(Vector2(cu, cv))
		if d < best_dist:
			best_dist = d
			best_city_id = str(c.get("id", ""))

	if not best_city_id.is_empty() and _city_panel_ctrl.select_city_by_id(best_city_id):
		_set_side_panel_open(true)
	elif not (side_panel != null and side_panel.visible):
		_set_side_panel_open(true)


func _on_move_order_requested(uv: Vector2, _hit_world: Vector3) -> void:
	if not _army_hud_ctrl.has_player_army_selected():
		return
	var dest_sub: Dictionary = territory_manager.get_subprovince_at_uv(uv)
	if dest_sub.is_empty():
		_show_toast("Укажите сушу или порт мини-провинции для марша", true)
		return
	_issue_army_march_to(str(dest_sub.get("id", "")))


func _issue_army_march_to(target_sub_id: String) -> void:
	if not _army_hud_ctrl.has_player_army_selected() or target_sub_id.is_empty():
		return
	var sel_army_ids: Array[String] = army_manager.get_selected_player_armies()
	if sel_army_ids.is_empty():
		return
	var dest_name: String = str(GameData.get_subprovince(target_sub_id).get("name", target_sub_id))
	var moved_cnt: int = 0
	var max_rem: int = 0
	var last_err: String = ""
	for aid in sel_army_ids:
		var res: Dictionary = GameState.order_army_move(aid, target_sub_id, road_network)
		if bool(res.get("ok", false)):
			moved_cnt += 1
			max_rem = maxi(max_rem, int(res.get("remaining", 0)))
			var pts: Array = res.get("waypoints", [])
			var pts_vec: Array[Vector2] = []
			for p_var in pts:
				pts_vec.append(p_var as Vector2)
			if pts_vec.size() >= 2:
				army_manager.animate_army_along_points(aid, pts_vec)
		else:
			last_err = str(res.get("reason", "Нельзя переместить армию"))

	if moved_cnt == 0:
		_show_toast(last_err, true)
	elif moved_cnt == 1:
		if max_rem > 0:
			_show_toast("Армия выступила к «%s» (осталось этапов пути: %d)" % [dest_name, max_rem])
		else:
			_show_toast("Армия прибыла в «%s»" % dest_name)
	else:
		_show_toast("Отправлено отрядов к «%s»: %d" % [dest_name, moved_cnt])
	_army_hud_ctrl.refresh()


func _on_province_selected(prov: Dictionary) -> void:
	if prov.is_empty():
		_selected_province_id = ""
		_city_panel_ctrl.render_province({}, "")
		return

	var pid: String = str(prov.get("id", ""))
	_selected_province_id = pid
	_minimap_ctrl.set_selected_territory(int(prov.get("numeric_id", 1)))

	var is_vis: bool = territory_manager.is_subprovince_visible(_selected_subprovince_id) if not _selected_subprovince_id.is_empty() else GameState.is_province_explored(GameState.player_country_id, pid)
	if not is_vis:
		_set_side_panel_open(false)
		_foreign_ctrl.hide()
		_show_toast("Неизведанные земли — отправьте войска для разведки", true)
		return

	var owner_id: String = GameState.get_subprovince_owner(_selected_subprovince_id) if not _selected_subprovince_id.is_empty() else str(GameState.province_owners.get(pid, pid))
	if owner_id.is_empty():
		owner_id = str(GameState.province_owners.get(pid, pid))
	if owner_id != GameState.player_country_id:
		_set_side_panel_open(false)
		if modals_layer != null and modals_layer.visible:
			modals_layer.close_modal()
		_foreign_ctrl.show_for(owner_id, _selected_subprovince_id)
		return

	_foreign_ctrl.hide()
	_city_panel_ctrl.render_province(prov, _selected_subprovince_id)


func _on_army_selected(_army_id: String) -> void:
	_army_hud_ctrl.refresh()
	_foreign_ctrl.refresh()


func _setup_biome_pack_and_objects() -> void:
	var objects_root: Node3D = $Objects
	_prop_scatter = PropScatterType.new()
	_prop_scatter.name = "PropScatterManager"
	objects_root.add_child(_prop_scatter)
	_prop_scatter.setup(coords, terrain_manager, territory_manager, map_config)

	_placed_buildings = PlacedBuildingsType.new()
	_placed_buildings.name = "PlacedBuildingsManager"
	objects_root.add_child(_placed_buildings)
	_placed_buildings.setup(coords, terrain_manager, territory_manager)

	var active_dir := ""
	var ptr_abs := ProjectSettings.globalize_path(MapConstructorType.ACTIVE_MAP_PTR)
	if FileAccess.file_exists(ptr_abs):
		var f := FileAccess.open(ptr_abs, FileAccess.READ)
		if f != null:
			var mname := f.get_as_text().strip_edges()
			if not mname.is_empty():
				var cand := "%s/%s" % [MapConstructorType.CUSTOM_MAPS_DIR, mname]
				if DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(cand)):
					active_dir = cand

	if not active_dir.is_empty():
		terrain_manager.load_heightmap_from_dir(active_dir)

	if _biome_pack.load_pack():
		if not active_dir.is_empty() and _biome_pack.load_splats_from_dir(active_dir):
			pass
		else:
			_biome_pack.init_splats(terrain_manager, map_config)
		_biome_pack.apply_to_terrain_material(terrain_material)

	if not active_dir.is_empty():
		_placed_buildings.load_from_file(active_dir.path_join("buildings.json"))
		if not _prop_scatter.load_from_file(active_dir.path_join("props.json")):
			_prop_scatter.auto_scatter_from_splats(_biome_pack, history_manager.cities, 2200)
	else:
		if FileAccess.file_exists(ProjectSettings.globalize_path("res://data/map/default_props.json")):
			_prop_scatter.load_from_file("res://data/map/default_props.json")
		else:
			_prop_scatter.auto_scatter_from_splats(_biome_pack, history_manager.cities, 2200)

	if not GameState.fog_updated.is_connected(_on_fog_refresh_world_objects):
		GameState.fog_updated.connect(_on_fog_refresh_world_objects)
	if not GameState.armies_updated.is_connected(_on_fog_refresh_world_objects):
		GameState.armies_updated.connect(_on_fog_refresh_world_objects)


func _on_fog_refresh_world_objects() -> void:
	if _prop_scatter != null:
		_prop_scatter.rebuild_multimeshes()
	if _placed_buildings != null:
		_placed_buildings.refresh_visibility()


func _setup_map_constructor() -> void:
	_map_constructor = MapConstructorType.new()
	_map_constructor.name = "MapConstructorController"
	add_child(_map_constructor)
	_map_constructor.setup({
		"world_manager": self,
		"camera": camera,
		"coords": coords,
		"terrain_manager": terrain_manager,
		"territory_manager": territory_manager,
		"biome_pack": _biome_pack,
		"prop_scatter": _prop_scatter,
		"placed_buildings": _placed_buildings,
		"army_manager": army_manager,
		"terrain_material": terrain_material,
		"ocean_material": ocean_material,
		"sun_light": sun_light,
		"ui_layer": $UI,
		"map_config": map_config,
	})
	_map_constructor.toast_requested.connect(_show_toast)
	_map_constructor.constructor_closed.connect(_on_constructor_closed)


func _open_map_constructor(from_menu: bool) -> void:
	if _map_constructor == null:
		return
	_set_side_panel_open(false)
	_foreign_ctrl.hide()
	if modals_layer != null and modals_layer.visible:
		modals_layer.close_modal()
	if layers_popover != null:
		layers_popover.visible = false
	if btn_layers != null:
		btn_layers.set_pressed_no_signal(false)
	if army_manager != null:
		army_manager.set_selected_army("")

	if top_bar != null:
		top_bar.visible = false
	if left_nav_rail != null:
		left_nav_rail.visible = false
	if bottom_right_dock != null:
		bottom_right_dock.visible = false
	if territory_selector != null:
		territory_selector.disabled = true

	_map_constructor.open(from_menu)


func _on_constructor_closed(return_to_menu: bool) -> void:
	if return_to_menu:
		get_tree().change_scene_to_file("res://scenes/menu/title_menu.tscn")
		return
	if top_bar != null:
		top_bar.visible = true
	if left_nav_rail != null:
		left_nav_rail.visible = true
	if bottom_right_dock != null:
		bottom_right_dock.visible = true
	if territory_selector != null:
		territory_selector.disabled = false
	_army_hud_ctrl.refresh()
	_update_header(GameState.current_turn, GameState.current_year)
