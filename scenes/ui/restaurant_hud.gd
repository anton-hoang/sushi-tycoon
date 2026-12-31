class_name RestaurantHUD
extends Control

signal open_stall_pressed()
signal close_stall_pressed()
signal back_to_boat_pressed()
signal skip_night_pressed()
signal next_day_pressed()

@export var banner_duration: float = 2.6

var _is_service_open: bool = false
var _banner_timer: float = 0.0
var _chip_style: StyleBoxFlat

@onready var gold_label: Label = $TopLeftPanel/MarginContainer/VBoxContainer/GoldLabel
@onready var ready_stock_label: Label = $TopLeftPanel/MarginContainer/VBoxContainer/ReadyStockLabel
@onready var phase_label: Label = $PhasePanel/MarginContainer/PhaseLabel
@onready var day_label: Label = $ClockPanel/MarginContainer/VBoxContainer/DayLabel
@onready var timer_label: Label = $ClockPanel/MarginContainer/VBoxContainer/TimerLabel
@onready var banner_panel: PanelContainer = $BannerPanel
@onready var banner_label: Label = $BannerPanel/MarginContainer/BannerLabel
@onready var menu_strip_panel: PanelContainer = $MenuStripPanel
@onready var menu_items_row: HBoxContainer = $MenuStripPanel/MarginContainer/VBoxContainer/MenuItemsRow
@onready var back_boat_button: Button = $ActionBar/BackBoatButton
@onready var storage_button: Button = $ActionBar/StorageButton
@onready var open_button: Button = $ActionBar/OpenButton
@onready var skip_night_button: Button = $ActionBar/SkipNightButton
@onready var service_hint_label: Label = $ActionBar/ServiceHintLabel
@onready var close_button: Button = $ActionBar/CloseButton
@onready var night_summary_panel: NightSummaryPanel = $NightSummaryPanel
@onready var storage_panel: StoragePanel = $StoragePanel


func _ready() -> void:
	_create_chip_style()
	back_boat_button.pressed.connect(func() -> void: back_to_boat_pressed.emit())
	storage_button.pressed.connect(_on_storage_pressed)
	open_button.pressed.connect(func() -> void: open_stall_pressed.emit())
	skip_night_button.pressed.connect(func() -> void: skip_night_pressed.emit())
	close_button.pressed.connect(func() -> void: close_stall_pressed.emit())

	night_summary_panel.manage_storage_pressed.connect(_on_storage_pressed)
	night_summary_panel.next_day_pressed.connect(func() -> void: next_day_pressed.emit())

	GameState.state_changed.connect(refresh_from_state)
	GameState.storage_changed.connect(refresh_from_state)

	banner_panel.visible = false
	set_service_open(false)
	refresh_from_state()


func _exit_tree() -> void:
	if GameState.state_changed.is_connected(refresh_from_state):
		GameState.state_changed.disconnect(refresh_from_state)
	if GameState.storage_changed.is_connected(refresh_from_state):
		GameState.storage_changed.disconnect(refresh_from_state)


func _process(delta: float) -> void:
	if _banner_timer > 0.0:
		_banner_timer -= delta
		if _banner_timer <= 0.0:
			banner_panel.visible = false


func is_modal_open() -> bool:
	return storage_panel.visible or night_summary_panel.visible


func is_storage_open() -> bool:
	return storage_panel.visible


func set_service_open(is_open: bool, hint_text: String = "") -> void:
	_is_service_open = is_open
	menu_strip_panel.visible = not is_open
	back_boat_button.visible = not is_open
	storage_button.visible = not is_open
	open_button.visible = not is_open
	skip_night_button.visible = not is_open
	service_hint_label.visible = is_open
	close_button.visible = is_open
	if not hint_text.is_empty():
		service_hint_label.text = hint_text

	if is_open:
		phase_label.text = "ĐANG MỞ QUÁN"
		phase_label.add_theme_color_override("font_color", Color(0.54, 0.96, 0.64, 1.0))
	else:
		phase_label.text = "CHUẨN BỊ MỞ QUÁN"
		phase_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.42, 1.0))


func show_night_summary(
	reason: String,
	dishes_served: int,
	aged_served: int,
	customers_lost: int,
	night_revenue: int
) -> void:
	_is_service_open = false
	menu_strip_panel.visible = false
	back_boat_button.visible = false
	storage_button.visible = false
	open_button.visible = false
	skip_night_button.visible = false
	service_hint_label.visible = false
	close_button.visible = false
	banner_panel.visible = false
	phase_label.text = "TỔNG KẾT ĐÊM"
	phase_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.46, 1.0))
	night_summary_panel.show_summary(
		reason,
		dishes_served,
		aged_served,
		customers_lost,
		night_revenue
	)


func update_timer(remaining_seconds: float) -> void:
	var secs: int = maxi(0, int(ceilf(remaining_seconds)))
	timer_label.text = "Còn lại: %ds" % secs
	if secs <= 10 and _is_service_open:
		timer_label.add_theme_color_override("font_color", Color(1.0, 0.46, 0.42, 1.0))
	else:
		timer_label.add_theme_color_override("font_color", Color(0.92, 0.88, 0.76, 1.0))


func update_service_stats(served: int, lost: int, revenue: int) -> void:
	service_hint_label.text = "Phục vụ:%d • Bỏ về:%d • +%dG | Click món / [1][2][3]" % [
		served,
		lost,
		revenue,
	]


func show_banner(text: String, color: Color = Color(1.0, 0.92, 0.56, 1.0)) -> void:
	banner_label.text = text
	banner_label.add_theme_color_override("font_color", color)
	banner_panel.visible = true
	_banner_timer = banner_duration


func refresh_from_state() -> void:
	var sellable_total: int = GameState.get_total_sellable_count()
	gold_label.text = "%d G" % GameState.gold
	ready_stock_label.text = "Sẵn bán: %d phần" % sellable_total
	day_label.text = "NGÀY %d • TỐI" % GameState.current_day
	storage_button.text = "Kho cá (%d)" % GameState.storage_items.size()

	_rebuild_menu_strip()


func _rebuild_menu_strip() -> void:
	for child: Node in menu_items_row.get_children():
		child.queue_free()

	var available: Array[DishData] = GameState.get_available_dishes()
	if available.is_empty():
		var empty_lbl := Label.new()
		empty_lbl.add_theme_font_size_override("font_size", 6)
		empty_lbl.add_theme_color_override("font_color", Color(1.0, 0.74, 0.46, 1.0))
		empty_lbl.text = "Chưa có cá 'Bán' — mở [Kho cá] chọn món hoặc bấm [Nghỉ đêm] để qua ngày!"
		menu_items_row.add_child(empty_lbl)
		return

	for dish: DishData in available:
		var count: int = GameState.get_sellable_count_for_dish(dish)
		var chip := PanelContainer.new()
		chip.add_theme_stylebox_override("panel", _chip_style)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 2)
		chip.add_child(hbox)

		if dish.icon != null:
			var tex := TextureRect.new()
			tex.texture = dish.icon
			tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tex.custom_minimum_size = Vector2(18, 12)
			hbox.add_child(tex)

		var lbl := Label.new()
		lbl.add_theme_font_size_override("font_size", 6)
		lbl.add_theme_color_override("font_color", Color(0.98, 0.94, 0.84, 1.0))
		lbl.text = "×%d" % count
		hbox.add_child(lbl)

		menu_items_row.add_child(chip)


func _create_chip_style() -> void:
	_chip_style = StyleBoxFlat.new()
	_chip_style.bg_color = Color(0.14, 0.1, 0.08, 0.92)
	_chip_style.border_width_left = 1
	_chip_style.border_width_top = 1
	_chip_style.border_width_right = 1
	_chip_style.border_width_bottom = 1
	_chip_style.border_color = Color(0.76, 0.56, 0.34, 1.0)
	_chip_style.content_margin_left = 3.0
	_chip_style.content_margin_right = 4.0
	_chip_style.content_margin_top = 1.0
	_chip_style.content_margin_bottom = 1.0


func _on_storage_pressed() -> void:
	storage_panel.open_panel()
