class_name WorldManager
extends Node3D

## Coordinates the 2.5D Greece map scene, GameData/GameState, HUD controllers, and hotkeys.

const ArmyManagerType = preload("res://scripts/world/army_manager.gd")
const RoadNetworkType = preload("res://scripts/world/road_network.gd")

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
@onready var btn_country: Button = $UI/LeftNavRail/Margin/NavVBox/BtnCountry
@onready var btn_province: Button = $UI/LeftNavRail/Margin/NavVBox/BtnProvince
@onready var btn_government: Button = $UI/LeftNavRail/Margin/NavVBox/BtnGovernment
@onready var btn_laws: Button = $UI/LeftNavRail/Margin/NavVBox/BtnLaws
@onready var btn_resources: Button = $UI/LeftNavRail/Margin/NavVBox/BtnResources
@onready var btn_tech: Button = $UI/LeftNavRail/Margin/NavVBox/BtnTech
@onready var btn_diplomacy: Button = $UI/LeftNavRail/Margin/NavVBox/BtnDiplomacy
@onready var btn_stats: Button = $UI/LeftNavRail/Margin/NavVBox/BtnStats
@onready var btn_reports: Button = $UI/LeftNavRail/Margin/NavVBox/BtnReports
@onready var btn_layers: Button = $UI/LeftNavRail/Margin/NavVBox/BtnLayers
@onready var btn_save_load: Button = $UI/LeftNavRail/Margin/NavVBox/BtnSaveLoad
@onready var btn_settings: Button = $UI/LeftNavRail/Margin/NavVBox/BtnSettings
@onready var btn_menu: Button = $UI/LeftNavRail/Margin/NavVBox/BtnMenu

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
var _toast_tween: Tween
var _cycle_army_idx: int = -1

var _city_panel_ctrl: CitySidePanelController = CitySidePanelController.new()
var _foreign_ctrl: ForeignPanelController = ForeignPanelController.new()
var _army_hud_ctrl: ArmyHudController = ArmyHudController.new()
var _minimap_ctrl: MinimapController = MinimapController.new()
var _save_load_modal: SaveLoadModal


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
	terrain_manager.setup(coords, map_config, terrain_material, ocean_material)
	territory_manager.setup(map_config, terrain_material)
	history_manager.setup()
	camera.configure(coords)
	territory_selector.setup(camera, coords, terrain_manager, territory_manager)
	territory_selector.intercept_left_click = _try_pick_army_at_uv
	map_renderer.setup(coords, terrain_manager, camera, history_manager, territory_manager)
	if army_manager != null:
		army_manager.setup(coords, terrain_manager, road_network, camera, map_labels_layer)

	_setup_save_load_modal()
	_setup_hud_controllers()
	_connect_signals()
	_setup_resources_bar()
	_setup_nav_rail()
	_setup_layers_controls()
	_setup_map_modes_bar()
	_on_map_mode_changed("political")

	_update_header(GameState.current_turn, GameState.current_year)
	_update_reports_badge()

	var start_prov: Dictionary = territory_manager.provinces_by_id.get(GameState.player_country_id, {})
	var start_nid: int = int(start_prov.get("numeric_id", 1))
	territory_manager.set_selected_numeric_id(start_nid)
	_focus_on_player_capital()
	_animate_hud_intro()


func _setup_save_load_modal() -> void:
	var ui_layer: CanvasLayer = $UI
	if ui_layer == null:
		return
	_save_load_modal = SaveLoadModal.new()
	_save_load_modal.toast_requested.connect(_show_toast)
	_save_load_modal.save_loaded.connect(func() -> void:
		territory_manager.refresh_ownership_colors()
		territory_manager.refresh_fog_mask()
		_update_header(GameState.current_turn, GameState.current_year)
		_update_reports_badge()
		_army_hud_ctrl.refresh()
		_foreign_ctrl.hide()
		_set_side_panel_open(false)
		_focus_on_player_capital()
	)
	ui_layer.add_child(_save_load_modal)


func _setup_hud_controllers() -> void:
	var ask_cb: Callable = func(title: String, msg: String, cb: Callable, ok_txt: String) -> void:
		if modals_layer != null:
			modals_layer.ask_confirm(title, msg, cb, ok_txt)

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
		func(aid: String) -> void:
			if army_manager != null:
				army_manager.set_selected_army(aid)
		,
		ask_cb
	)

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
		func() -> void: _open_modal("diplomacy"),
		_issue_army_march_to,
		ask_cb,
		func() -> bool: return _army_hud_ctrl.has_player_army_selected()
	)

	_army_hud_ctrl.setup(
		$UI,
		army_manager,
		_show_toast,
		func() -> void: _city_panel_ctrl.refresh_side_army_box(),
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
	if army_manager != null:
		army_manager.army_selected.connect(_on_army_selected)

	GameState.turn_changed.connect(_on_turn_changed)
	GameState.city_updated.connect(_on_city_updated)
	GameState.armies_updated.connect(func() -> void:
		_army_hud_ctrl.refresh()
		_city_panel_ctrl.refresh_side_army_box()
	)
	GameState.turn_events_updated.connect(func(_evs: Array) -> void:
		_update_reports_badge()
	)
	GameState.battle_resolved.connect(func(rep: Dictionary) -> void:
		var win_id: String = str(rep.get("winner_id", ""))
		var win_name: String = str(GameData.get_province(win_id).get("country_name", win_id))
		_show_toast("⚔ Битва при %s — победа %s" % [str(rep.get("subprovince_name", "")), win_name])
	)
	GameState.mini_province_captured.connect(func(sub_id: String, _old_o: String, new_o: String) -> void:
		var sdata: Dictionary = GameData.get_subprovince(sub_id)
		var cname: String = str(GameData.get_province(new_o).get("country_name", new_o))
		_show_toast("Область «%s» перешла под контроль %s" % [str(sdata.get("name", sub_id)), cname])
		_army_hud_ctrl.refresh()
		_foreign_ctrl.refresh()
	)
	GameState.country_updated.connect(func(_cid: String) -> void:
		_update_header(GameState.current_turn, GameState.current_year)
		if not _selected_province_id.is_empty():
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
		next_turn_btn.pressed.connect(func() -> void: GameState.end_player_turn())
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
			layers_popover.visible = on
			if on:
				UIAnimator.animate_panel_in.call_deferred(layers_popover, Vector2(-12.0, 0.0), 0.18)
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
		modals_layer.ask_confirm(
			"Выход в главное меню",
			"У вас есть несохранённый прогресс (автосохранение делается каждый ход). Выйти в главное меню?",
			func() -> void:
				get_tree().change_scene_to_file("res://scenes/menu/title_menu.tscn")
			,
			"Выйти"
		)
	else:
		get_tree().change_scene_to_file("res://scenes/menu/title_menu.tscn")


func _open_modal(modal_id: String) -> void:
	_set_side_panel_open(false)
	_foreign_ctrl.hide()
	if modals_layer != null:
		modals_layer.open_modal(modal_id)


func _sync_nav_buttons() -> void:
	pass


func _show_toast(message: String, is_error: bool = false) -> void:
	if toast_panel == null or toast_label == null:
		return
	toast_label.text = message
	toast_label.modulate = Color(1.0, 0.55, 0.50, 1.0) if is_error else Color(0.95, 0.88, 0.65, 1.0)
	toast_panel.visible = true
	toast_panel.modulate.a = 1.0
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(2.4)
	_toast_tween.tween_property(toast_panel, "modulate:a", 0.0, 0.4)
	_toast_tween.tween_callback(func() -> void: toast_panel.visible = false)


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
		KEY_1: territory_manager.set_map_mode("political")
		KEY_2: territory_manager.set_map_mode("diplomacy")
		KEY_3: territory_manager.set_map_mode("empire")
		KEY_4: territory_manager.set_map_mode("resources")
		KEY_5: territory_manager.set_map_mode("army")
		KEY_6: territory_manager.set_map_mode("government")
		KEY_7: territory_manager.set_map_mode("biomes")
		KEY_SPACE:
			if modals_layer == null or not modals_layer.visible:
				GameState.end_player_turn()
				get_viewport().set_input_as_handled()
		KEY_TAB:
			_cycle_next_army()
			get_viewport().set_input_as_handled()
		KEY_ESCAPE:
			if army_manager != null and not army_manager.selected_army_id.is_empty():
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


func _create_materials() -> void:
	var assets: Dictionary = map_config.get("assets", {})

	terrain_material = ShaderMaterial.new()
	terrain_material.shader = load("res://shaders/terrain.gdshader")
	terrain_material.set_shader_parameter("albedo_relief_tex", _load_tex(str(assets.get("albedo_relief", ""))))
	terrain_material.set_shader_parameter("normal_map_tex", _load_tex(str(assets.get("normal_map", ""))))
	var b_path: String = str(assets.get("subprovince_borders", assets.get("territory_borders", "")))
	terrain_material.set_shader_parameter("subprovince_borders_tex", _load_tex(b_path))

	ocean_material = ShaderMaterial.new()
	ocean_material.shader = load("res://shaders/water.gdshader")
	ocean_material.set_shader_parameter("water_depth_tex", _load_tex(str(assets.get("water_depth", ""))))
	ocean_material.set_shader_parameter("land_mask_tex", _load_tex(str(assets.get("land_mask", ""))))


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
	territory_manager.refresh_ownership_colors()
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
		reports_quick_btn.text = "⚔ Бои (%d) / События (%d)" % [b_cnt, e_cnt] if b_cnt > 0 else "События (%d)" % e_cnt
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
	for rid_var in _resource_value_labels.keys():
		var rid: String = str(rid_var)
		var lbl: Label = _resource_value_labels[rid] as Label
		if lbl != null:
			lbl.text = "%d (%+d)" % [int(res.get(rid, 0)), int(inc.get(rid, 0))]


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
	var parent_pid: String = str(sub.get("parent_province_id", ""))
	if not GameState.is_province_explored(GameState.player_country_id, parent_pid):
		hover_label.text = "Неизведанные земли — отправьте войска для разведки"
		return
	var sid: String = str(sub.get("id", ""))
	var owner_id: String = GameState.get_subprovince_owner(sid)
	var owner_prov: Dictionary = GameData.get_province(owner_id)
	var prov: Dictionary = GameData.get_province(parent_pid)
	var bio_id: String = str(sub.get("dominant_biome", "mediterranean_hills"))
	var bio: Dictionary = GameData.get_biome(bio_id)
	var req_t: int = GameState.get_subprovince_capture_required(sid)
	var cap_tag: String = "★ Столица (%d х.)" % req_t if bool(sub.get("is_capital", false)) else "Область (%d х.)" % req_t

	var path_hint: String = ""
	if _army_hud_ctrl.has_player_army_selected() and road_network != null:
		var army: Dictionary = GameState.armies.get(army_manager.selected_army_id, {})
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
	army_manager.set_selected_army(picked_aid)
	if str(a.get("country_id", "")) == GameState.player_country_id:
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
	var aid: String = army_manager.selected_army_id
	var res: Dictionary = GameState.order_army_move(aid, target_sub_id, road_network)
	if not bool(res.get("ok", false)):
		_show_toast(str(res.get("reason", "Нельзя переместить армию")), true)
		return
	var pts: Array = res.get("waypoints", [])
	var pts_vec: Array[Vector2] = []
	for p_var in pts:
		pts_vec.append(p_var as Vector2)
	if pts_vec.size() >= 2:
		army_manager.animate_army_along_points(aid, pts_vec)
	var dest_name: String = str(GameData.get_subprovince(target_sub_id).get("name", target_sub_id))
	var rem: int = int(res.get("remaining", 0))
	if rem > 0:
		_show_toast("Армия выступила к «%s» (осталось этапов пути: %d)" % [dest_name, rem])
	else:
		_show_toast("Армия прибыла в «%s»" % dest_name)
	_army_hud_ctrl.refresh()


func _on_province_selected(prov: Dictionary) -> void:
	if prov.is_empty():
		_selected_province_id = ""
		_city_panel_ctrl.render_province({}, "")
		return

	var pid: String = str(prov.get("id", ""))
	_selected_province_id = pid
	_minimap_ctrl.set_selected_territory(int(prov.get("numeric_id", 1)))

	if not GameState.is_province_explored(GameState.player_country_id, pid):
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
