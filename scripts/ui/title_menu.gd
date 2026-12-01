extends Control

@onready var backdrop_map: TextureRect = $BackdropMap
@onready var menu_panel: PanelContainer = $Center/MenuPanel
@onready var play_btn: Button = $Center/MenuPanel/Margin/VBox/PlayBtn
@onready var settings_btn: Button = $Center/MenuPanel/Margin/VBox/SettingsBtn
@onready var exit_btn: Button = $Center/MenuPanel/Margin/VBox/ExitBtn
@onready var settings_modal: SettingsModal = $SettingsModal


func _ready() -> void:
	if backdrop_map != null and FileAccess.file_exists("res://assets/map/albedo_relief.png"):
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/map/albedo_relief.png"))
		if img != null:
			img.generate_mipmaps()
			backdrop_map.texture = ImageTexture.create_from_image(img)

	if menu_panel != null:
		UIAnimator.animate_panel_in.call_deferred(menu_panel, Vector2(0.0, 20.0), 0.35)

	if play_btn != null:
		play_btn.pressed.connect(func() -> void:
			get_tree().change_scene_to_file("res://scenes/main.tscn")
		)
	if settings_btn != null and settings_modal != null:
		settings_btn.pressed.connect(func() -> void:
			settings_modal.open()
		)
	if exit_btn != null:
		exit_btn.pressed.connect(func() -> void:
			get_tree().quit()
		)
