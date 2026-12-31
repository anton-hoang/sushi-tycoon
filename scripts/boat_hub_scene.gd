class_name BoatHubScene
extends Node2D

@export_file("*.tscn") var dive_scene_path: String = "res://scenes/main/dive_scene.tscn"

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
@onready var quick_storage_panel: PanelContainer = $UILayer/BoatHUD/QuickStoragePanel
@onready var quick_storage_list: VBoxContainer = $UILayer/BoatHUD/QuickStoragePanel/MarginContainer/VBoxContainer/ScrollContainer/QuickStorageList
@onready var close_storage_button: Button = $UILayer/BoatHUD/QuickStoragePanel/MarginContainer/VBoxContainer/HeaderRow/CloseStorageButton
@onready var dive_button: Button = $UILayer/BoatHUD/ActionBar/DiveButton
@onready var storage_button: Button = $UILayer/BoatHUD/ActionBar/StorageButton
@onready var next_phase_button: Button = $UILayer/BoatHUD/ActionBar/NextPhaseButton


func _ready() -> void:
	_boat_base_y = boat_sprite.position.y
	quick_storage_panel.visible = false

	dive_button.pressed.connect(_on_dive_pressed)
	storage_button.pressed.connect(_on_storage_pressed)
	close_storage_button.pressed.connect(_on_close_storage_pressed)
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
	gold_label.text = "%d G" % GameState.gold
	stock_label.text = "Kho cá: %d con" % GameState.storage_items.size()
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
			next_phase_button.text = "Qua ngày (Test)"

	_rebuild_quick_storage_list()


func _show_pending_notice() -> void:
	if GameState.pending_hub_notice.is_empty():
		notice_panel.visible = false
		return
	notice_label.text = GameState.pending_hub_notice
	notice_panel.visible = true
	GameState.pending_hub_notice = ""


func _rebuild_quick_storage_list() -> void:
	for child: Node in quick_storage_list.get_children():
		child.queue_free()

	if GameState.storage_items.is_empty():
		var empty := Label.new()
		empty.add_theme_font_size_override("font_size", 7)
		empty.add_theme_color_override("font_color", Color(0.72, 0.82, 0.9, 1.0))
		empty.text = "Kho đang trống. Hãy lặn xuống biển để bắt cá!"
		quick_storage_list.add_child(empty)
		return

	for i: int in range(GameState.storage_items.size()):
		var item: FishStockItem = GameState.storage_items[i]
		var row := Label.new()
		row.add_theme_font_size_override("font_size", 7)
		row.add_theme_color_override("font_color", GameEnums.grade_to_color(item.grade))
		row.text = "%d. [%s] %s — %s" % [
			i + 1,
			GameEnums.grade_to_string(item.grade),
			item.get_display_name(),
			item.get_status_label(GameState.max_ice_days),
		]
		quick_storage_list.add_child(row)


func _on_dive_pressed() -> void:
	if GameState.current_period == GameEnums.TimeOfDay.EVENING:
		return
	get_tree().change_scene_to_file(dive_scene_path)


func _on_storage_pressed() -> void:
	quick_storage_panel.visible = not quick_storage_panel.visible
	if quick_storage_panel.visible:
		_rebuild_quick_storage_list()


func _on_close_storage_pressed() -> void:
	quick_storage_panel.visible = false


func _on_next_phase_pressed() -> void:
	if GameState.current_period != GameEnums.TimeOfDay.EVENING:
		GameState.skip_to_evening()
		notice_label.text = "Đã chuyển sang buổi Tối (sẵn sàng cho Quán Sushi ở Bước 2.4)."
		notice_panel.visible = true
	else:
		var report: Dictionary = GameState.advance_time_period()
		var spoiled_list: Array = report.get("spoiled", [])
		var aged_list: Array = report.get("newly_aged", [])
		var summary_parts: PackedStringArray = PackedStringArray()
		if not aged_list.is_empty():
			summary_parts.append("Ủ chín xong: %d" % aged_list.size())
		if not spoiled_list.is_empty():
			summary_parts.append("Hỏng qua đêm: %d" % spoiled_list.size())
		if summary_parts.is_empty():
			notice_label.text = "Chào buổi sáng Ngày %d! Sẵn sàng ra khơi." % GameState.current_day
		else:
			notice_label.text = "Ngày %d: %s" % [GameState.current_day, " • ".join(summary_parts)]
		notice_panel.visible = true
