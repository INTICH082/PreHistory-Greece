extends Control

const TARGET_SCENE := "res://scenes/map/world_map.tscn"

const TIPS := [
	"Совет: удерживайте ЛКМ на карте и тяните рамку, чтобы выбрать сразу несколько армий.",
	"Совет: назначайте полководцев в нижней панели войска — их черты усиливают атаку, оборону и марш.",
	"Совет: следите за настроением Буле (Сената) и завоёвывайте монополию >= 90% по 12 товарам.",
	"Совет: правый клик по провинции прокладывает марш выбранным отрядам по дорогам и морским путям.",
	"Совет: удерживайте СКМ, ПКМ или Alt + ЛКМ для панорамирования, Shift + ПКМ для наклона камеры.",
]

@onready var backdrop_map: TextureRect = $BackdropMap
@onready var card: PanelContainer = $Center/Card
@onready var flag_rect: TextureRect = $Center/Card/Margin/VBox/TopRow/Flag
@onready var country_label: Label = $Center/Card/Margin/VBox/TopRow/TitleVBox/CountryLabel
@onready var status_label: Label = $Center/Card/Margin/VBox/StatusLabel
@onready var progress_bar: ProgressBar = $Center/Card/Margin/VBox/Progress
@onready var tip_label: Label = $Center/Card/Margin/VBox/TipLabel

var _progress_arr: Array = []
var _visual_pct: float = 0.0
var _done: bool = false


func _ready() -> void:
	if backdrop_map != null and FileAccess.file_exists("res://assets/map/albedo_relief.png"):
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://assets/map/albedo_relief.png"))
		if img != null:
			img.generate_mipmaps()
			backdrop_map.texture = ImageTexture.create_from_image(img)
	if card != null:
		var vp_w: float = get_viewport_rect().size.x
		if vp_w > 0.0:
			card.custom_minimum_size.x = clampf(560.0, 360.0, vp_w - 48.0)

	var pid: String = GameState.player_country_id
	if pid.is_empty():
		pid = "attica"
	var prov: Dictionary = GameData.get_province(pid)
	if flag_rect != null:
		flag_rect.texture = GameAssets.get_country_flag(pid)
	if country_label != null:
		country_label.text = str(prov.get("country_name", pid))
	if tip_label != null and not TIPS.is_empty():
		tip_label.text = TIPS[randi() % TIPS.size()]

	ResourceLoader.load_threaded_request(TARGET_SCENE)


func _process(delta: float) -> void:
	if _done:
		return
	var status: ResourceLoader.ThreadLoadStatus = ResourceLoader.load_threaded_get_status(TARGET_SCENE, _progress_arr)
	var real_pct: float = float(_progress_arr[0]) * 100.0 if not _progress_arr.is_empty() else 10.0

	if status == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		_visual_pct = move_toward(_visual_pct, maxf(real_pct, 15.0), delta * 60.0)
		progress_bar.value = _visual_pct
		if _visual_pct < 40.0:
			status_label.text = "Загрузка 2.5D-рельефа и морей Эллады..."
		elif _visual_pct < 75.0:
			status_label.text = "Инициализация полисов, городов и тумана войны..."
		else:
			status_label.text = "Подготовка экономики, законов и дипломатии..."
	elif status == ResourceLoader.THREAD_LOAD_LOADED:
		_visual_pct = move_toward(_visual_pct, 100.0, delta * 180.0)
		progress_bar.value = _visual_pct
		status_label.text = "Готово!"
		if _visual_pct >= 99.5:
			_done = true
			var packed := ResourceLoader.load_threaded_get(TARGET_SCENE) as PackedScene
			if packed != null:
				get_tree().change_scene_to_packed(packed)
	elif status == ResourceLoader.THREAD_LOAD_FAILED or status == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
		_done = true
		get_tree().change_scene_to_file(TARGET_SCENE)
