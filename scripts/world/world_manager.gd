class_name WorldManager
extends Node3D

## Coordinates the 2.5D Greece map scene, GameData/GameState cities & slots, and interactive HUD.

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
@onready var btn_layers: Button = $UI/LeftNavRail/Margin/NavVBox/BtnLayers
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
@onready var owner_select: OptionButton = $UI/LayersPopover/Margin/VBox/OwnerRow/OwnerSelect
@onready var apply_owner_btn: Button = $UI/LayersPopover/Margin/VBox/OwnerRow/ApplyOwnerBtn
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

@onready var bottom_right_dock: VBoxContainer = $UI/BottomRightDock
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
var _selected_city_id: String = ""
var _resource_value_labels: Dictionary = {}
var _toast_tween: Tween
var _minimap_mat: ShaderMaterial
var _minimap_dragging: bool = false
var _selected_foreign_id: String = ""
var _army_hud_panel: PanelContainer
var _army_hud_label: RichTextLabel
var _army_split_btn: Button
var _army_merge_btn: Button
var _army_cancel_btn: Button
var _side_army_box: VBoxContainer
var _foreign_march_btn: Button


func _ready() -> void:
	map_config = _load_json("res://data/map/map_config.json")
	if map_config.is_empty():
		push_error("WorldManager: map_config.json is missing! Run python greece_map_generator/main.py --stage all first.")
		return

	coords.configure(map_config)
	var rn_data: Dictionary = GameData.road_network_data
	if rn_data.is_empty():
		rn_data = _load_json("res://data/map/road_network.json")
	road_network.configure(rn_data)

	if not GameState.is_game_active:
		GameState.start_new_game("attica")

	_create_materials()
	terrain_manager.setup(coords, map_config, terrain_material, ocean_material)
	territory_manager.setup(map_config, terrain_material)
	history_manager.setup()
	camera.configure(coords)
	territory_selector.setup(camera, coords, terrain_manager, territory_manager)
	map_renderer.setup(coords, terrain_manager, camera, history_manager, territory_manager)
	if army_manager != null:
		army_manager.setup(coords, terrain_manager, road_network, camera, map_labels_layer)

	camera.view_changed.connect(_on_camera_view_changed)
	territory_manager.province_hovered.connect(_on_province_hovered)
	territory_manager.province_selected.connect(_on_province_selected)
	territory_manager.subprovince_hovered.connect(_on_subprovince_hovered)
	territory_manager.subprovince_selected.connect(_on_subprovince_selected)
	territory_selector.uv_picked.connect(_on_uv_picked)
	territory_selector.move_order_requested.connect(_on_move_order_requested)
	if army_manager != null:
		army_manager.army_selected.connect(_on_army_selected)
	GameState.turn_changed.connect(_on_turn_changed)
	GameState.city_updated.connect(_on_city_updated)
	GameState.armies_updated.connect(_refresh_army_hud)
	GameState.mini_province_captured.connect(func(sub_id: String, _old_o: String, new_o: String) -> void:
		var sdata: Dictionary = GameData.get_subprovince(sub_id)
		var cname: String = str(GameData.get_province(new_o).get("country_name", new_o))
		_show_toast("Область «%s» перешла под контроль %s" % [str(sdata.get("name", sub_id)), cname])
		_refresh_army_hud()
		_refresh_foreign_panel()
	)
	GameState.country_updated.connect(func(_cid: String) -> void:
		_update_header(GameState.current_turn, GameState.current_year)
		if not _selected_province_id.is_empty():
			var p: Dictionary = territory_manager.provinces_by_id.get(_selected_province_id, {})
			if not p.is_empty():
				_on_province_selected(p)
	)

	_setup_resources_bar()
	_setup_nav_rail()
	_setup_minimap()
	_setup_foreign_panel()
	_setup_army_hud()
	_setup_side_army_controls()
	if close_side_btn != null:
		close_side_btn.pressed.connect(func() -> void:
			_set_side_panel_open(false)
		)

	if opacity_slider != null:
		opacity_slider.value_changed.connect(func(val: float) -> void:
			territory_manager.set_political_opacity(val)
		)
	if exag_slider != null:
		exag_slider.value_changed.connect(func(val: float) -> void:
			terrain_manager.set_elevation_exaggeration(val)
		)
	if reset_cam_btn != null:
		reset_cam_btn.pressed.connect(func() -> void:
			camera.reset_view()
		)
	if next_turn_btn != null:
		next_turn_btn.pressed.connect(func() -> void:
			GameState.end_player_turn()
		)
	if show_rivers_check != null and rivers_layer != null:
		show_rivers_check.toggled.connect(func(on: bool) -> void:
			rivers_layer.visible = on
		)
	if show_roads_check != null and roads_layer != null:
		show_roads_check.toggled.connect(func(on: bool) -> void:
			roads_layer.visible = on
		)
	if show_labels_check != null and map_labels_layer != null:
		show_labels_check.toggled.connect(func(on: bool) -> void:
			map_labels_layer.visible = on
		)
	if show_cities_check != null:
		show_cities_check.toggled.connect(func(on: bool) -> void:
			if cities_layer != null:
				cities_layer.visible = on
			if secondary_cities_layer != null:
				secondary_cities_layer.visible = on
		)

	if city_select != null:
		city_select.item_selected.connect(_on_city_dropdown_selected)

	if owner_select != null:
		owner_select.clear()
		for i in range(GameData.provinces.size()):
			var p: Dictionary = GameData.provinces[i]
			owner_select.add_item(str(p["country_name"]), i)
			owner_select.set_item_metadata(i, str(p["id"]))
	if apply_owner_btn != null:
		apply_owner_btn.pressed.connect(_on_apply_owner_pressed)

	_setup_map_modes_bar()
	territory_manager.map_mode_changed.connect(_on_map_mode_changed)
	_on_map_mode_changed("political")

	_update_header(GameState.current_turn, GameState.current_year)

	var start_prov: Dictionary = territory_manager.provinces_by_id.get(GameState.player_country_id, {})
	var start_nid: int = int(start_prov.get("numeric_id", 1))
	territory_manager.set_selected_numeric_id(start_nid)

	_animate_hud_intro()


func _animate_hud_intro() -> void:
	# Keep anchored bars (TopBar, BottomRightDock, BottomBar) untouched by position tweens so their anchors never drift.
	if left_nav_rail != null:
		left_nav_rail.modulate.a = 0.0
		var tw := left_nav_rail.create_tween()
		tw.tween_property(left_nav_rail, "modulate:a", 1.0, 0.25)


func _set_side_panel_open(open: bool) -> void:
	if open:
		if modals_layer != null and modals_layer.visible:
			modals_layer.close_modal()
		if foreign_panel != null:
			foreign_panel.visible = false
	if side_panel != null:
		side_panel.visible = open
	if btn_country != null:
		btn_country.pressed.connect(func() -> void: _open_modal("country"))
	if btn_province != null:
		btn_province.set_pressed_no_signal(open)


func _setup_minimap() -> void:
	if minimap_rect == null:
		return
	var assets: Dictionary = map_config.get("assets", {})
	var relief_tex: Texture2D = _load_tex(str(assets.get("albedo_relief", "")))
	minimap_rect.texture = relief_tex

	_minimap_mat = ShaderMaterial.new()
	_minimap_mat.shader = load("res://shaders/country_select_map.gdshader")
	_minimap_mat.set_shader_parameter("albedo_relief_tex", relief_tex)
	_minimap_mat.set_shader_parameter("water_depth_tex", _load_tex(str(assets.get("water_depth", ""))))
	_minimap_mat.set_shader_parameter("territory_id_tex", _load_tex(str(assets.get("territory_id_map", ""))))
	_minimap_mat.set_shader_parameter("territory_palette_tex", territory_manager.palette_texture)
	_minimap_mat.set_shader_parameter("territory_borders_tex", _load_tex(str(assets.get("territory_borders", ""))))
	_minimap_mat.set_shader_parameter("fog_mask_tex", territory_manager.fog_texture)
	_minimap_mat.set_shader_parameter("use_fog", true)
	_minimap_mat.set_shader_parameter("selected_territory_id", 1)
	_minimap_mat.set_shader_parameter("hovered_territory_id", 0)
	minimap_rect.material = _minimap_mat

	minimap_rect.gui_input.connect(_on_minimap_gui_input)
	minimap_rect.resized.connect(func() -> void:
		if camera != null:
			_update_minimap_camera_box(camera.focus_point, camera.size)
	)


func _on_minimap_gui_input(event: InputEvent) -> void:
	if minimap_rect == null or minimap_rect.size.x <= 1.0 or minimap_rect.size.y <= 1.0:
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_minimap_dragging = mb.pressed
			if mb.pressed:
				_jump_camera_to_minimap_pos(mb.position)
	elif event is InputEventMouseMotion and _minimap_dragging:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		_jump_camera_to_minimap_pos(mm.position)


func _jump_camera_to_minimap_pos(local_pos: Vector2) -> void:
	if camera == null or minimap_rect == null:
		return
	var uv := Vector2(
		clampf(local_pos.x / minimap_rect.size.x, 0.0, 1.0),
		clampf(local_pos.y / minimap_rect.size.y, 0.0, 1.0)
	)
	camera.focus_uv(coords, uv, camera.target_size)


func _update_minimap_camera_box(focus_pos: Vector3, ortho_size: float) -> void:
	if camera_box == null or minimap_rect == null or minimap_rect.size.x <= 1.0:
		return
	var uv: Vector2 = coords.world_xz_to_uv(focus_pos.x, focus_pos.z)
	var aspect: float = maxf(get_viewport().get_visible_rect().size.x / maxf(get_viewport().get_visible_rect().size.y, 1.0), 0.5)
	var span_v: float = clampf(ortho_size / maxf(coords.world_height, 1.0), 0.04, 1.0)
	var span_u: float = clampf((ortho_size * aspect) / maxf(coords.world_width, 1.0), 0.04, 1.0)
	var box_size := Vector2(span_u * minimap_rect.size.x, span_v * minimap_rect.size.y)
	var center_px := Vector2(uv.x * minimap_rect.size.x, uv.y * minimap_rect.size.y)
	camera_box.size = box_size
	camera_box.position = center_px - box_size * 0.5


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
				if foreign_panel != null:
					foreign_panel.visible = false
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
	if btn_layers != null and layers_popover != null:
		btn_layers.toggled.connect(func(on: bool) -> void:
			layers_popover.visible = on
			if on:
				UIAnimator.animate_panel_in.call_deferred(layers_popover, Vector2(-12.0, 0.0), 0.18)
		)
	if btn_settings != null and settings_modal != null:
		btn_settings.pressed.connect(func() -> void:
			settings_modal.open()
		)
	if btn_menu != null:
		btn_menu.pressed.connect(func() -> void:
			get_tree().change_scene_to_file("res://scenes/menu/title_menu.tscn")
		)


func _setup_foreign_panel() -> void:
	if close_foreign_btn != null:
		close_foreign_btn.pressed.connect(func() -> void:
			if foreign_panel != null:
				foreign_panel.visible = false
		)
	if btn_embassy != null:
		btn_embassy.pressed.connect(func() -> void:
			if _selected_foreign_id.is_empty():
				return
			var res: Dictionary = GameState.improve_relations(GameState.player_country_id, _selected_foreign_id)
			_show_toast("Отношения улучшены" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
			_refresh_foreign_panel()
		)
	if btn_alliance != null:
		btn_alliance.pressed.connect(func() -> void:
			if _selected_foreign_id.is_empty():
				return
			var res: Dictionary = GameState.toggle_alliance(GameState.player_country_id, _selected_foreign_id)
			_show_toast("Союз обновлён" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
			_refresh_foreign_panel()
		)
	if btn_war != null:
		btn_war.pressed.connect(func() -> void:
			if _selected_foreign_id.is_empty():
				return
			var res: Dictionary = GameState.declare_war(GameState.player_country_id, _selected_foreign_id)
			_show_toast("Объявлена война!" if bool(res.get("ok", false)) else str(res.get("reason", "")), not bool(res.get("ok", false)))
			_refresh_foreign_panel()
		)
	if btn_open_dip != null:
		btn_open_dip.pressed.connect(func() -> void:
			_open_modal("diplomacy")
		)
	if foreign_panel != null:
		var fv: VBoxContainer = btn_open_dip.get_parent() as VBoxContainer if btn_open_dip != null else null
		if fv != null:
			_foreign_march_btn = Button.new()
			_foreign_march_btn.text = "⚔ Марш выбранной армии сюда"
			_foreign_march_btn.theme_type_variation = &"PrimaryButton"
			_foreign_march_btn.visible = false
			_foreign_march_btn.pressed.connect(func() -> void:
				if not _selected_subprovince_id.is_empty():
					_issue_army_march_to(_selected_subprovince_id)
			)
			fv.add_child(_foreign_march_btn)


func _refresh_foreign_panel() -> void:
	if foreign_panel == null or _selected_foreign_id.is_empty():
		return
	var player_id: String = GameState.player_country_id
	var prov: Dictionary = GameData.get_province(_selected_foreign_id)
	var oc: Dictionary = GameState.countries.get(_selected_foreign_id, {})
	var gov_id: String = str(oc.get("government", "monarchy"))
	var gov: Dictionary = GameData.get_government(gov_id)
	var rel: int = GameState.get_relation(player_id, _selected_foreign_id)
	var allied: bool = GameState.are_allied(player_id, _selected_foreign_id)
	var at_war: bool = GameState.are_at_war(player_id, _selected_foreign_id)
	var st: Dictionary = GameState.get_country_statistics(_selected_foreign_id)

	if foreign_flag != null:
		foreign_flag.texture = GameAssets.get_country_flag(_selected_foreign_id)
	if foreign_gov_icon != null:
		foreign_gov_icon.texture = GameAssets.get_government_icon(gov_id)
	if foreign_country_name != null:
		foreign_country_name.text = str(prov.get("country_name", _selected_foreign_id))
	if foreign_prov_sub != null:
		foreign_prov_sub.text = "%s • %s" % [str(prov.get("province_name", "")), str(gov.get("name", ""))]

	var status_str: String = "[color=#d96b64]⚔ Война[/color]" if at_war else ("[color=#5cba86]★ Союзник[/color]" if allied else "Нейтралитет")
	var rel_col: String = "#5cba86" if rel >= 20 else ("#d96b64" if rel <= -20 else "#e8c97e")
	var sub_txt: String = ""
	if not _selected_subprovince_id.is_empty():
		var sub_d: Dictionary = GameData.get_subprovince(_selected_subprovince_id)
		var req_t: int = GameState.get_subprovince_capture_required(_selected_subprovince_id)
		var cap_st: Dictionary = GameState.get_subprovince_capture_state(_selected_subprovince_id)
		var siege_str: String = ""
		if not cap_st.is_empty():
			siege_str = " | [color=#facc15]Осада: %d/%d ход.[/color]" % [int(cap_st.get("turns", 0)), req_t]
		sub_txt = "\nОбласть: [b]%s[/b] (захват: %d х.)%s" % [str(sub_d.get("name", _selected_subprovince_id)), req_t, siege_str]
	if foreign_info_label != null:
		foreign_info_label.text = (
			"Статус: %s   |   Отношения: [color=%s]%+d[/color]%s\n" % [status_str, rel_col, rel, sub_txt]
			+ "Провинций: %d  |  Городов: %d  |  Военная мощь: %.1f" % [
				int(st.get("provinces", 1)), int(st.get("cities", 1)), float(st.get("military", 1.0))
			]
		)
	if _foreign_march_btn != null:
		_foreign_march_btn.visible = (army_manager != null and not army_manager.selected_army_id.is_empty() and not _selected_subprovince_id.is_empty())
	if btn_alliance != null:
		btn_alliance.text = "Разорвать союз" if allied else "Заключить союз (20 Вл.)"
		btn_alliance.disabled = at_war
	if btn_war != null:
		btn_war.disabled = at_war


func _open_modal(modal_id: String) -> void:
	_set_side_panel_open(false)
	if foreign_panel != null:
		foreign_panel.visible = false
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
	if event is InputEventKey:
		var ke: InputEventKey = event as InputEventKey
		if ke.pressed and not ke.echo:
			match ke.keycode:
				KEY_1: territory_manager.set_map_mode("political")
				KEY_2: territory_manager.set_map_mode("diplomacy")
				KEY_3: territory_manager.set_map_mode("empire")
				KEY_4: territory_manager.set_map_mode("resources")
				KEY_5: territory_manager.set_map_mode("army")
				KEY_6: territory_manager.set_map_mode("government")
				KEY_7: territory_manager.set_map_mode("biomes")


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
	_update_minimap_camera_box(focus_pos, ortho_size)


func _on_turn_changed(turn: int, year: int) -> void:
	_update_header(turn, year)
	territory_manager.refresh_ownership_colors()
	_refresh_selected_city_ui()


func _on_city_updated(city_id: String) -> void:
	if city_id == _selected_city_id:
		_refresh_city_dropdown_labels()
		_refresh_selected_city_ui()
	_update_header(GameState.current_turn, GameState.current_year)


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
	hover_label.text = "%s — [%s] %s (%s) | Биом: %s" % [
		str(prov.get("province_name", parent_pid)),
		str(sub.get("name", sid)),
		cap_tag,
		str(owner_prov.get("country_name", owner_id)),
		str(bio.get("name", bio_id))
	]


func _on_subprovince_selected(sub: Dictionary) -> void:
	_selected_subprovince_id = str(sub.get("id", ""))
	_refresh_army_hud()
	if not _selected_province_id.is_empty():
		var p: Dictionary = territory_manager.provinces_by_id.get(_selected_province_id, {})
		if not p.is_empty():
			_on_province_selected(p)


func _on_uv_picked(uv: Vector2, _hit_world: Vector3) -> void:
	if army_manager != null:
		var picked_aid: String = army_manager.pick_army_near_uv(uv, 0.024)
		if not picked_aid.is_empty():
			var a: Dictionary = GameState.armies.get(picked_aid, {})
			if str(a.get("country_id", "")) == GameState.player_country_id:
				army_manager.set_selected_army(picked_aid)
				_show_toast("Выбрана армия: %s (ПКМ по карте — марш по дороге)" % str(a.get("name", "")))
				return

	if _selected_province_id.is_empty():
		return
	var active_owner: String = GameState.get_subprovince_owner(_selected_subprovince_id) if not _selected_subprovince_id.is_empty() else str(GameState.province_owners.get(_selected_province_id, _selected_province_id))
	if active_owner != GameState.player_country_id:
		return

	# If click is close to a specific city inside the player's province, open City/Construction panel for it!
	var best_city_id: String = ""
	var best_dist: float = 0.032
	for c_var in history_manager.cities:
		var c: Dictionary = c_var
		if str(c.get("province_id", "")) != _selected_province_id:
			continue
		var cu: float = float(c.get("u", 0.5))
		var cv: float = float(c.get("v", 0.5))
		var d: float = uv.distance_to(Vector2(cu, cv))
		if d < best_dist:
			best_dist = d
			best_city_id = str(c.get("id", ""))

	if not best_city_id.is_empty() and city_select != null:
		for i in range(city_select.item_count):
			if str(city_select.get_item_metadata(i)) == best_city_id:
				city_select.select(i)
				_selected_city_id = best_city_id
				_refresh_selected_city_ui()
				_set_side_panel_open(true)
				break
	else:
		# Clicked on own country's territory (outside a city) -> open SidePanel if closed, or Country modal if already open!
		if not (side_panel != null and side_panel.visible):
			if modals_layer == null or modals_layer.get_current_modal_id() != "country":
				_open_modal("country")


func _on_move_order_requested(uv: Vector2, _hit_world: Vector3) -> void:
	if army_manager == null or army_manager.selected_army_id.is_empty():
		return
	var dest_sub: Dictionary = territory_manager.get_subprovince_at_uv(uv)
	if dest_sub.is_empty():
		_show_toast("Укажите сушу или порт мини-провинции для марша", true)
		return
	_issue_army_march_to(str(dest_sub.get("id", "")))


func _issue_army_march_to(target_sub_id: String) -> void:
	if army_manager == null or army_manager.selected_army_id.is_empty() or target_sub_id.is_empty():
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
	_refresh_army_hud()


func _on_province_selected(prov: Dictionary) -> void:
	if province_info_label == null:
		return
	if prov.is_empty():
		_selected_province_id = ""
		_selected_city_id = ""
		province_info_label.text = "[b]Море[/b]\nВыберите одну из 15 провинций Эллады."
		if city_select != null:
			city_select.clear()
		_refresh_selected_city_ui()
		return

	var pid: String = str(prov.get("id", ""))
	_selected_province_id = pid
	if _minimap_mat != null:
		_minimap_mat.set_shader_parameter("selected_territory_id", int(prov.get("numeric_id", 1)))
	if not GameState.is_province_explored(GameState.player_country_id, pid):
		_set_side_panel_open(false)
		if foreign_panel != null:
			foreign_panel.visible = false
		_show_toast("Неизведанные земли — отправьте войска для разведки", true)
		return
	var gp: Dictionary = GameData.get_province(pid)
	var owner_id: String = GameState.get_subprovince_owner(_selected_subprovince_id) if not _selected_subprovince_id.is_empty() else str(GameState.province_owners.get(pid, pid))
	if owner_id.is_empty():
		owner_id = str(GameState.province_owners.get(pid, pid))
	if owner_id != GameState.player_country_id:
		_set_side_panel_open(false)
		if modals_layer != null and modals_layer.visible:
			modals_layer.close_modal()
		_selected_foreign_id = owner_id
		_refresh_foreign_panel()
		if foreign_panel != null:
			foreign_panel.visible = true
		return
	if foreign_panel != null:
		foreign_panel.visible = false
	var owner_gp: Dictionary = GameData.get_province(owner_id)
	var stats: Dictionary = prov.get("terrain_stats", {})
	var deposits: Dictionary = gp.get("trade_resource_deposits", {})
	var bio_id: String = str(prov.get("dominant_biome", "mediterranean_hills"))
	var bio: Dictionary = GameData.get_biome(bio_id)
	var bio_fx: Dictionary = bio.get("effects", {})

	var dep_lines: PackedStringArray = PackedStringArray()
	for k_var in deposits.keys():
		var k: String = str(k_var)
		dep_lines.append("%s (%s)" % [k, str(deposits[k_var])])

	var mod_parts: PackedStringArray = PackedStringArray()
	var atk_m: int = int(round(float(bio_fx.get("attacker_mod", 0.0)) * 100.0))
	var def_m: int = int(round(float(bio_fx.get("defender_mod", 0.0)) * 100.0))
	var spd_m: int = int(round(float(bio_fx.get("movement_speed_mod", 0.0)) * 100.0))
	var att_m: int = int(round(float(bio_fx.get("attrition_per_turn", 0.0)) * 100.0))
	if atk_m != 0:
		mod_parts.append("Атака %+d%%" % atk_m)
	if def_m != 0:
		mod_parts.append("Оборона %+d%%" % def_m)
	if spd_m != 0:
		mod_parts.append("Марш %+d%%" % spd_m)
	if att_m > 0:
		mod_parts.append("Истощение %d%%" % att_m)

	var coastal_str: String = "Прибрежная" if bool(prov.get("is_coastal_actual", true)) else "Континентальная"
	var prov_cities: Array = GameData.get_province_cities(pid)
	var owner_c: Dictionary = GameState.countries.get(owner_id, {})
	var owner_gov_id: String = str(owner_c.get("government", "monarchy"))
	var gov_data: Dictionary = GameData.get_government(owner_gov_id)

	if province_owner_flag != null:
		province_owner_flag.texture = GameAssets.get_country_flag(owner_id)
	if province_owner_gov != null:
		province_owner_gov.texture = GameAssets.get_government_icon(owner_gov_id)
		province_owner_gov.tooltip_text = str(gov_data.get("name", owner_gov_id))
	if province_biome_icon != null:
		province_biome_icon.texture = GameAssets.get_biome_icon(bio_id)
		province_biome_icon.tooltip_text = GameAssets.format_biome_tooltip(bio_id)

	if deposits_row != null:
		for ch in deposits_row.get_children():
			ch.queue_free()
		for k_var in deposits.keys():
			var rk: String = str(k_var)
			var box := HBoxContainer.new()
			box.add_theme_constant_override("separation", 4)
			var r_ico := TextureRect.new()
			r_ico.custom_minimum_size = Vector2(22, 22)
			r_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			r_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			r_ico.texture = GameAssets.get_resource_icon(rk)
			box.add_child(r_ico)
			var r_lbl := Label.new()
			r_lbl.theme_type_variation = &"MutedLabel"
			r_lbl.text = "%s" % str(deposits[k_var])
			box.add_child(r_lbl)
			box.tooltip_text = "Залежи: %s (%s)" % [rk, str(deposits[k_var])]
			deposits_row.add_child(box)

	province_info_label.text = (
		"[b]%s[/b] — %s (%s)\n" % [
			str(prov.get("province_name", pid)),
			str(owner_gp.get("country_name", owner_id)),
			str(gov_data.get("name", ""))
		]
		+ "%s | Городов: %d | Плодородие: %.0f%%\n" % [coastal_str, prov_cities.size(), float(stats.get("fertility", 0.0)) * 100.0]
		+ "Биом: [b]%s[/b] (%s)" % [
			str(bio.get("name", bio_id)),
			", ".join(mod_parts) if not mod_parts.is_empty() else "без штрафов"
		]
	)
	if not _selected_subprovince_id.is_empty():
		var sub_d: Dictionary = GameData.get_subprovince(_selected_subprovince_id)
		var req_t: int = GameState.get_subprovince_capture_required(_selected_subprovince_id)
		var cap_st: Dictionary = GameState.get_subprovince_capture_state(_selected_subprovince_id)
		var cap_tag: String = "★ Столица (%d х.)" % req_t if bool(sub_d.get("is_capital", false)) else "Область (%d х.)" % req_t
		var siege_line: String = ""
		if not cap_st.is_empty():
			siege_line = " • [color=#facc15]Осада %d/%d[/color]" % [int(cap_st.get("turns", 0)), req_t]
		province_info_label.text += "\nМини-провинция: [b]%s[/b] [%s]%s" % [str(sub_d.get("name", _selected_subprovince_id)), cap_tag, siege_line]

	_refresh_side_army_box()
	_populate_city_dropdown(pid)


func _populate_city_dropdown(province_id: String) -> void:
	if city_select == null:
		return
	city_select.clear()
	var prov_cities: Array = GameData.get_province_cities(province_id)
	var cap_idx: int = 0
	for i in range(prov_cities.size()):
		var c: Dictionary = prov_cities[i]
		var cid: String = str(c["id"])
		var label_txt: String = _format_city_dropdown_label(c)
		city_select.add_item(label_txt, i)
		city_select.set_item_metadata(i, cid)
		if bool(c.get("is_capital", false)):
			cap_idx = i

	if prov_cities.size() > 0:
		city_select.select(cap_idx)
		_selected_city_id = str(city_select.get_item_metadata(cap_idx))
	else:
		_selected_city_id = ""
	_refresh_selected_city_ui()


func _format_city_dropdown_label(city: Dictionary) -> String:
	var cid: String = str(city["id"])
	var used: int = GameState.get_city_used_slots(cid)
	var max_s: int = GameState.get_city_max_slots(cid)
	var tag: String = "★ Столица" if bool(city.get("is_capital", false)) else "Город"
	return "%s (%s, %d/%d)" % [str(city.get("name", cid)), tag, used, max_s]


func _refresh_city_dropdown_labels() -> void:
	if city_select == null:
		return
	for i in range(city_select.item_count):
		var cid: String = str(city_select.get_item_metadata(i))
		var city: Dictionary = GameData.get_city(cid)
		if not city.is_empty():
			city_select.set_item_text(i, _format_city_dropdown_label(city))


func _on_city_dropdown_selected(index: int) -> void:
	if city_select == null or index < 0:
		return
	_selected_city_id = str(city_select.get_item_metadata(index))
	_refresh_selected_city_ui()


func _refresh_selected_city_ui() -> void:
	if buildings_list == null or city_summary_label == null:
		return

	for child in buildings_list.get_children():
		child.queue_free()

	if _selected_city_id.is_empty():
		city_summary_label.text = "Выберите город в провинции."
		return

	var city: Dictionary = GameData.get_city(_selected_city_id)
	var used_slots: int = GameState.get_city_used_slots(_selected_city_id)
	var max_slots: int = GameState.get_city_max_slots(_selected_city_id)
	var coast_txt: String = "Прибрежный порт" if bool(city.get("is_coastal", false)) else "Внутренний город"
	var role_txt: String = "[b]★ Столица[/b]" if bool(city.get("is_capital", false)) else "[b]Полис / Город[/b]"

	var queue: Dictionary = GameState.city_construction_queue.get(_selected_city_id, {})
	var queue_txt: String = ""
	if not queue.is_empty():
		var qb: Dictionary = GameData.get_building(str(queue.get("building_id", "")))
		queue_txt = "\n[color=#facc15]Строится: %s (ур. %d, осталось ход.: %d)[/color]" % [
			str(qb.get("name", "")),
			int(queue.get("target_level", 1)),
			int(queue.get("turns_left", 1))
		]

	city_summary_label.text = "%s: [b]%s[/b] (%s)\nСлоты застройки: [b]%d / %d[/b]%s" % [
		role_txt,
		str(city.get("name", _selected_city_id)),
		coast_txt,
		used_slots,
		max_slots,
		queue_txt
	]

	for b_var in GameData.buildings:
		var bld: Dictionary = b_var
		var bid: String = str(bld["id"])
		var lvl: int = GameState.get_city_building_level(_selected_city_id, bid)
		var max_lvl: int = int(bld.get("max_level", 3))
		var check: Dictionary = GameState.can_build_in_city(GameState.player_country_id, _selected_city_id, bid)
		var can_build: bool = bool(check.get("ok", false))

		var card := PanelContainer.new()
		card.theme_type_variation = &"SubtlePanel" if lvl > 0 else &"CardPanel"
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.tooltip_text = str(bld.get("description", ""))

		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var icon_tier: int = clampi(lvl if lvl > 0 else 1, 1, 3)
		var b_icon := TextureRect.new()
		b_icon.custom_minimum_size = Vector2(54, 46)
		b_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		b_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		b_icon.texture = GameAssets.get_building_icon(bid, icon_tier)
		row.add_child(b_icon)

		var info_v := VBoxContainer.new()
		info_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info_v.add_theme_constant_override("separation", 2)
		row.add_child(info_v)

		var name_lbl := Label.new()
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_lbl.text = "%s  [Ур. %d/%d]" % [str(bld["name"]), lvl, max_lvl]
		info_v.add_child(name_lbl)

		if lvl >= max_lvl:
			var max_lbl := Label.new()
			max_lbl.theme_type_variation = &"MutedLabel"
			max_lbl.text = "Максимальный уровень"
			info_v.add_child(max_lbl)
		else:
			var levels: Array = bld.get("levels", [])
			var next_lvl: Dictionary = levels[lvl] if lvl < levels.size() else {}
			var cost_t: int = int(next_lvl.get("cost_treasury", 0))
			var cost_p: int = int(next_lvl.get("cost_production", 0))
			var turns: int = int(next_lvl.get("build_turns", 1))
			var cost_h := HBoxContainer.new()
			cost_h.add_theme_constant_override("separation", 8)
			info_v.add_child(cost_h)

			var t_ico := TextureRect.new()
			t_ico.custom_minimum_size = Vector2(16, 16)
			t_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			t_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			t_ico.texture = GameAssets.get_resource_icon("treasury")
			cost_h.add_child(t_ico)

			var t_lbl := Label.new()
			t_lbl.theme_type_variation = &"MutedLabel"
			t_lbl.text = "%d" % cost_t
			cost_h.add_child(t_lbl)

			var p_ico := TextureRect.new()
			p_ico.custom_minimum_size = Vector2(16, 16)
			p_ico.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			p_ico.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			p_ico.texture = GameAssets.get_resource_icon("production")
			cost_h.add_child(p_ico)

			var p_lbl := Label.new()
			p_lbl.theme_type_variation = &"MutedLabel"
			p_lbl.text = "%d  •  %d х." % [cost_p, turns]
			cost_h.add_child(p_lbl)

			if not can_build:
				var reason_lbl := Label.new()
				reason_lbl.theme_type_variation = &"MutedLabel"
				reason_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				reason_lbl.modulate = Color(0.95, 0.58, 0.52, 1.0)
				reason_lbl.text = str(check.get("reason", ""))
				info_v.add_child(reason_lbl)

		var btn := Button.new()
		btn.custom_minimum_size = Vector2(88, 34)
		btn.text = "Улучш." if lvl > 0 else "Постр."
		if lvl >= max_lvl:
			btn.text = "Макс"
		btn.disabled = not can_build
		btn.pressed.connect(_on_build_button_pressed.bind(bid))
		row.add_child(btn)

		buildings_list.add_child(card)


func _on_build_button_pressed(building_id: String) -> void:
	if _selected_city_id.is_empty():
		return
	var res: Dictionary = GameState.start_construction_in_city(GameState.player_country_id, _selected_city_id, building_id)
	if bool(res.get("ok", false)):
		var bld: Dictionary = GameData.get_building(building_id)
		_show_toast("Начато строительство: %s (ур. %d)" % [str(bld.get("name", building_id)), int(res.get("target_level", 1))])
		_update_header(GameState.current_turn, GameState.current_year)
		_refresh_city_dropdown_labels()
		_refresh_selected_city_ui()
	else:
		_show_toast(str(res.get("reason", "Нельзя построить")), true)


func _on_apply_owner_pressed() -> void:
	if _selected_province_id.is_empty() or owner_select == null or owner_select.selected < 0:
		return
	var new_owner: String = str(owner_select.get_item_metadata(owner_select.selected))
	GameState.province_owners[_selected_province_id] = new_owner
	territory_manager.refresh_ownership_colors()
	var prov: Dictionary = territory_manager.provinces_by_id.get(_selected_province_id, {})
	if not prov.is_empty():
		_on_province_selected(prov)


func _setup_army_hud() -> void:
	var ui_layer: CanvasLayer = $UI
	if ui_layer == null:
		return
	_army_hud_panel = PanelContainer.new()
	_army_hud_panel.name = "SelectedArmyHUD"
	_army_hud_panel.visible = false
	_army_hud_panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_army_hud_panel.offset_left = -260
	_army_hud_panel.offset_right = 260
	_army_hud_panel.offset_top = -104
	_army_hud_panel.offset_bottom = -42
	ui_layer.add_child(_army_hud_panel)

	var mg := MarginContainer.new()
	mg.add_theme_constant_override("margin_left", 12)
	mg.add_theme_constant_override("margin_right", 12)
	mg.add_theme_constant_override("margin_top", 8)
	mg.add_theme_constant_override("margin_bottom", 8)
	_army_hud_panel.add_child(mg)

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	mg.add_child(hb)

	_army_hud_label = RichTextLabel.new()
	_army_hud_label.bbcode_enabled = true
	_army_hud_label.fit_content = true
	_army_hud_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_army_hud_label.scroll_active = false
	hb.add_child(_army_hud_label)

	_army_split_btn = Button.new()
	_army_split_btn.text = "Разделить"
	_army_split_btn.tooltip_text = "Разделить войско пополам (две модели как в Total War)"
	_army_split_btn.pressed.connect(func() -> void:
		if army_manager == null or army_manager.selected_army_id.is_empty():
			return
		var res: Dictionary = GameState.split_army(army_manager.selected_army_id, 0.5)
		if bool(res.get("ok", false)):
			_show_toast("Войско разделено на два отряда")
			_refresh_army_hud()
			_refresh_side_army_box()
		else:
			_show_toast(str(res.get("reason", "Нельзя разделить")), true)
	)
	hb.add_child(_army_split_btn)

	_army_merge_btn = Button.new()
	_army_merge_btn.text = "Объединить"
	_army_merge_btn.tooltip_text = "Объединить все дружественные отряды в этой мини-провинции"
	_army_merge_btn.pressed.connect(func() -> void:
		if army_manager == null or army_manager.selected_army_id.is_empty():
			return
		var sel_id: String = army_manager.selected_army_id
		var a: Dictionary = GameState.armies.get(sel_id, {})
		var sid: String = str(a.get("subprovince_id", ""))
		var local: Array[Dictionary] = GameState.get_armies_in_subprovince(sid)
		var merged_any: bool = false
		for other in local:
			var oid: String = str(other["id"])
			if oid != sel_id and str(other.get("country_id", "")) == GameState.player_country_id:
				var mres: Dictionary = GameState.merge_armies(sel_id, oid)
				if bool(mres.get("ok", false)):
					merged_any = true
		if merged_any:
			_show_toast("Войска объединены")
			_refresh_army_hud()
			_refresh_side_army_box()
		else:
			_show_toast("Нет других ваших отрядов в этой области", true)
	)
	hb.add_child(_army_merge_btn)

	_army_cancel_btn = Button.new()
	_army_cancel_btn.text = "✕"
	_army_cancel_btn.pressed.connect(func() -> void:
		if army_manager != null:
			army_manager.set_selected_army("")
	)
	hb.add_child(_army_cancel_btn)


func _setup_side_army_controls() -> void:
	if side_panel == null or province_info_label == null:
		return
	var parent_v: Control = province_info_label.get_parent() as Control
	if parent_v == null:
		return
	_side_army_box = VBoxContainer.new()
	_side_army_box.name = "SideArmyBox"
	_side_army_box.add_theme_constant_override("separation", 4)
	parent_v.add_child(_side_army_box)
	var idx: int = province_info_label.get_index()
	parent_v.move_child(_side_army_box, idx + 1)


func _refresh_side_army_box() -> void:
	if _side_army_box == null:
		return
	for ch in _side_army_box.get_children():
		ch.queue_free()

	var target_sub_id: String = _selected_subprovince_id
	if target_sub_id.is_empty() and not _selected_province_id.is_empty():
		var subs: Array = GameData.get_province_subprovinces(_selected_province_id)
		if not subs.is_empty():
			target_sub_id = str((subs[0] as Dictionary).get("id", ""))
	if target_sub_id.is_empty():
		return

	var sub_owner: String = GameState.get_subprovince_owner(target_sub_id)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 6)
	_side_army_box.add_child(hb)

	var local_armies: Array[Dictionary] = GameState.get_armies_in_subprovince(target_sub_id)
	var player_local: Array[Dictionary] = []
	for a in local_armies:
		if str(a.get("country_id", "")) == GameState.player_country_id:
			player_local.append(a)

	for a in player_local:
		var aid: String = str(a["id"])
		var btn := Button.new()
		btn.text = "⚔ %d" % int(a.get("strength", 0))
		btn.tooltip_text = "%s (нажмите, затем ПКМ по цели марша)" % str(a.get("name", ""))
		btn.pressed.connect(func() -> void:
			if army_manager != null:
				army_manager.set_selected_army(aid)
		)
		hb.add_child(btn)

	if sub_owner == GameState.player_country_id:
		var rec_btn := Button.new()
		rec_btn.text = "+ Нанять (500 | 120🪙 40🌾)"
		rec_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rec_btn.pressed.connect(func() -> void:
			var res: Dictionary = GameState.recruit_army(GameState.player_country_id, target_sub_id)
			if bool(res.get("ok", false)):
				_show_toast("Набран отряд (+500 воинов)")
				_refresh_side_army_box()
				_refresh_army_hud()
			else:
				_show_toast(str(res.get("reason", "Нельзя нанять")), true)
		)
		hb.add_child(rec_btn)


func _on_army_selected(_army_id: String) -> void:
	_refresh_army_hud()
	_refresh_foreign_panel()


func _refresh_army_hud() -> void:
	if _army_hud_panel == null or army_manager == null:
		return
	var aid: String = army_manager.selected_army_id
	if aid.is_empty() or not GameState.armies.has(aid):
		_army_hud_panel.visible = false
		if _foreign_march_btn != null:
			_foreign_march_btn.visible = false
		return

	var a: Dictionary = GameState.armies[aid]
	var sid: String = str(a.get("subprovince_id", ""))
	var sub_name: String = str(GameData.get_subprovince(sid).get("name", sid))
	var moves_l: int = int(a.get("moves_left", 0))
	var max_m: int = int(a.get("max_moves", 2))
	var strength: int = int(a.get("strength", 0))

	_army_hud_panel.visible = true
	if _army_hud_label != null:
		_army_hud_label.text = "[b]%s[/b] — %d воинов\nСтоит: %s | Ходы: %d/%d | [color=#e8c97e]ПКМ по карте — марш[/color]" % [
			str(a.get("name", "Армия")), strength, sub_name, moves_l, max_m
		]
	if _army_split_btn != null:
		_army_split_btn.disabled = strength < 200
	if _army_merge_btn != null:
		var local_cnt: int = 0
		for other in GameState.get_armies_in_subprovince(sid):
			if str(other.get("country_id", "")) == GameState.player_country_id:
				local_cnt += 1
		_army_merge_btn.disabled = local_cnt < 2
