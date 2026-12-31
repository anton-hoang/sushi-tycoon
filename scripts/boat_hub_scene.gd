class_name BoatHubScene
extends Node2D

@export_file("*.tscn") var dive_scene_path: String = "res://scenes/main/dive_scene.tscn"
@export_file("*.tscn") var restaurant_scene_path: String = "res://scenes/main/restaurant_scene.tscn"

@export_group("Hiệu ứng thuyền & Ánh sáng")
@export var boat_bob_amplitude: float = 1.8
@export var boat_bob_speed: float = 2.2
@export var morning_tint: Color = Color(1.0, 1.0, 1.0, 1.0)
@export var afternoon_tint: Color = Color(1.0, 0.84, 0.68, 1.0)
@export var evening_tint: Color = Color(0.45, 0.52, 0.78, 1.0)

var _bob_time: float = 0.0
var _boat_base_y: float = 126.0

@onready var background_sprite: Sprite2D = $BackgroundSprite
@onready var boat_sprite: Sprite2D = $BoatSprite
@onready var gold_label: Label = $UILayer/BoatHUD/TopLeftPanel/MarginContainer/VBoxContainer/GoldLabel
@onready var stock_label: Label = $UILayer/BoatHUD/TopLeftPanel/MarginContainer/VBoxContainer/StockLabel
@onready var clock_label: Label = $UILayer/BoatHUD/ClockPanel/MarginContainer/ClockLabel
@onready var notice_panel: PanelContainer = $UILayer/BoatHUD/NoticePanel
@onready var notice_label: Label = $UILayer/BoatHUD/NoticePanel/MarginContainer/NoticeLabel
@onready var storage_panel: StoragePanel = $UILayer/BoatHUD/StoragePanel
@onready var dive_button: Button = $UILayer/BoatHUD/ActionBar/DiveButton
@onready var storage_button: Button = $UILayer/BoatHUD/ActionBar/StorageButton
@onready var next_phase_button: Button = $UILayer/BoatHUD/ActionBar/NextPhaseButton


func _ready() -> void:
	_boat_base_y = boat_sprite.position.y

	dive_button.pressed.connect(_on_dive_pressed)
	storage_button.pressed.connect(_on_storage_pressed)
	next_phase_button.pressed.connect(_on_next_phase_pressed)

	GameState.state_changed.connect(_refresh_ui)
	_refresh_ui()
	_show_pending_notice()


func _exit_tree() -> void:
	if GameState.state_changed.is_connected(_refresh_ui):
		GameState.state_changed.disconnect(_refresh_ui)


func _process(delta: float) -> void:
	_bob_time += delta
	boat_sprite.position.y = _boat_base_y + sin(_bob_time * boat_bob_speed) * boat_bob_amplitude


func _refresh_ui() -> void:
	var counts: Dictionary = GameState.get_storage_mode_counts()
	gold_label.text = "%d G" % GameState.gold
	stock_label.text = "Kho:%d (Bán:%d Đá:%d Ủ:%d)" % [
		GameState.storage_items.size(),
		int(counts["sell"]),
		int(counts["iced"]),
		int(counts["aging"]),
	]
	storage_button.text = "Kho cá (%d)" % GameState.storage_items.size()

	var period_str: String = GameEnums.time_of_day_to_string(GameState.current_period)
	clock_label.text = "NGÀY %d • %s" % [GameState.current_day, period_str.to_upper()]

	match GameState.current_period:
		GameEnums.TimeOfDay.MORNING:
			background_sprite.modulate = morning_tint
			boat_sprite.modulate = morning_tint
			clock_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.56, 1.0))
			dive_button.disabled = false
			dive_button.text = "Lặn xuống biển"
			next_phase_button.text = "Sang buổi Tối"
		GameEnums.TimeOfDay.AFTERNOON:
			background_sprite.modulate = afternoon_tint
			boat_sprite.modulate = afternoon_tint
			clock_label.add_theme_color_override("font_color", Color(1.0, 0.72, 0.38, 1.0))
			dive_button.disabled = false
			dive_button.text = "Lặn xuống biển"
			next_phase_button.text = "Sang buổi Tối"
		GameEnums.TimeOfDay.EVENING:
			background_sprite.modulate = evening_tint
			boat_sprite.modulate = Color(0.75, 0.8, 0.95, 1.0)
			clock_label.add_theme_color_override("font_color", Color(0.68, 0.82, 1.0, 1.0))
			dive_button.disabled = true
			dive_button.text = "Đã tối"
			next_phase_button.text = "Mở Quán Sushi"


func _show_pending_notice() -> void:
	if GameState.pending_hub_notice.is_empty():
		notice_panel.visible = false
		return
	notice_label.text = GameState.pending_hub_notice
	notice_panel.visible = true
	GameState.pending_hub_notice = ""


func _on_dive_pressed() -> void:
	if GameState.current_period == GameEnums.TimeOfDay.EVENING:
		return
	get_tree().change_scene_to_file(dive_scene_path)


func _on_storage_pressed() -> void:
	storage_panel.open_panel()


func _on_next_phase_pressed() -> void:
	if GameState.current_period != GameEnums.TimeOfDay.EVENING:
		GameState.skip_to_evening()
		notice_label.text = "Trời đã tối! Bấm [Mở Quán Sushi] để vào quán chuẩn bị bán hàng."
		notice_panel.visible = true
	else:
		get_tree().change_scene_to_file(restaurant_scene_path)
