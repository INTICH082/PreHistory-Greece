extends Node

## Manages persistent display, graphics, and UI scale settings (user://settings.cfg).

const SETTINGS_PATH := "user://settings.cfg"

const RESOLUTIONS := [
	Vector2i(1280, 720),
	Vector2i(1366, 768),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]

var resolution: Vector2i = Vector2i(1920, 1080)
var window_mode: int = 1 # 0: Windowed, 1: Borderless Fullscreen, 2: Exclusive Fullscreen
var ui_scale: float = 1.0
var msaa_3d: int = 2 # 0: Off, 1: 2x, 2: 4x
var vsync: bool = true


func _ready() -> void:
	load_settings()
	apply_settings()


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		resolution = Vector2i(1920, 1080)
		window_mode = 1
		return
	var w: int = int(cfg.get_value("display", "width", 1920))
	var h: int = int(cfg.get_value("display", "height", 1080))
	resolution = Vector2i(w, h)
	window_mode = int(cfg.get_value("display", "window_mode", 1))
	ui_scale = float(cfg.get_value("display", "ui_scale", 1.0))
	msaa_3d = int(cfg.get_value("graphics", "msaa_3d", 2))
	vsync = bool(cfg.get_value("graphics", "vsync", true))


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("display", "width", resolution.x)
	cfg.set_value("display", "height", resolution.y)
	cfg.set_value("display", "window_mode", window_mode)
	cfg.set_value("display", "ui_scale", ui_scale)
	cfg.set_value("graphics", "msaa_3d", msaa_3d)
	cfg.set_value("graphics", "vsync", vsync)
	cfg.save(SETTINGS_PATH)


func apply_settings() -> void:
	var win := get_window()
	match window_mode:
		0:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_size(resolution)
			if win != null:
				win.mode = Window.MODE_WINDOWED
				win.size = resolution
			var screen_pos: Vector2i = DisplayServer.screen_get_position()
			var screen_sz: Vector2i = DisplayServer.screen_get_size()
			DisplayServer.window_set_position(screen_pos + (screen_sz - resolution) / 2)
		1:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			if win != null:
				win.mode = Window.MODE_FULLSCREEN
		2:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
			if win != null:
				win.mode = Window.MODE_EXCLUSIVE_FULLSCREEN

	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
	)

	if win != null:
		win.content_scale_factor = clampf(ui_scale, 0.75, 1.5)
		match msaa_3d:
			0: win.msaa_3d = Viewport.MSAA_DISABLED
			1: win.msaa_3d = Viewport.MSAA_2X
			_: win.msaa_3d = Viewport.MSAA_4X
