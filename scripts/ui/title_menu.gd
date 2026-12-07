extends Control

@onready var backdrop_map: TextureRect = $BackdropMap
@onready var menu_panel: PanelContainer = $Center/MenuPanel
@onready var continue_btn: Button = $Center/MenuPanel/Margin/VBox/ContinueBtn
@onready var play_btn: Button = $Center/MenuPanel/Margin/VBox/PlayBtn
@onready var load_btn: Button = $Center/MenuPanel/Margin/VBox/LoadBtn
@onready var constructor_btn: Button = $Center/MenuPanel/Margin/VBox/ConstructorBtn
@onready var settings_btn: Button = $Center/MenuPanel/Margin/VBox/SettingsBtn
@onready var exit_btn: Button = $Center/MenuPanel/Margin/VBox/ExitBtn
@onready var settings_modal: SettingsModal = $SettingsModal

var _save_load_modal: SaveLoadModal


func _ready() -> void:
	if backdrop_map != null and FileAccess.file_exists("res://assets/map/albedo_relief.png"):
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/map/albedo_relief.png"))
		if img != null:
			img.generate_mipmaps()
			backdrop_map.texture = ImageTexture.create_from_image(img)

	_save_load_modal = SaveLoadModal.new()
	_save_load_modal.save_loaded.connect(func() -> void:
		get_tree().change_scene_to_file("res://scenes/ui/loading_screen.tscn")
	)
	add_child(_save_load_modal)

	var latest_slot: String = SaveLoadSystem.get_latest_save_slot()
	if continue_btn != null:
		continue_btn.visible = not latest_slot.is_empty()
		if not latest_slot.is_empty():
			var saves: Array[Dictionary] = SaveLoadSystem.list_saves()
			var s0: Dictionary = saves[0]
			continue_btn.text = "Продолжить (%s, ход %d)" % [str(s0.get("country_name", "")), int(s0.get("turn", 1))]
		continue_btn.pressed.connect(func() -> void:
			var slot: String = SaveLoadSystem.get_latest_save_slot()
			if not slot.is_empty():
				var lres: Dictionary = SaveLoadSystem.load_game(slot, GameState)
				if bool(lres.get("ok", false)):
					get_tree().change_scene_to_file("res://scenes/ui/loading_screen.tscn")
		)

	if load_btn != null:
		load_btn.disabled = latest_slot.is_empty()
		load_btn.pressed.connect(func() -> void:
			_save_load_modal.open(false)
		)

	if menu_panel != null:
		var vp := get_viewport_rect().size
		if vp.x > 0.0:
			menu_panel.custom_minimum_size.x = clampf(480.0, 340.0, vp.x - 48.0)
		UIAnimator.animate_panel_in.call_deferred(menu_panel, Vector2.ZERO, 0.28)

	if play_btn != null:
		play_btn.pressed.connect(func() -> void:
			GameState.launch_constructor_mode = false
			get_tree().change_scene_to_file("res://scenes/main.tscn")
		)
	if constructor_btn != null:
		constructor_btn.pressed.connect(func() -> void:
			GameState.launch_constructor_mode = true
			if not GameState.is_game_active:
				GameState.start_new_game("attica")
			get_tree().change_scene_to_file("res://scenes/map/world_map.tscn")
		)
	if settings_btn != null and settings_modal != null:
		settings_btn.pressed.connect(func() -> void:
			settings_modal.open()
		)
	if exit_btn != null:
		exit_btn.pressed.connect(func() -> void:
			get_tree().quit()
		)
