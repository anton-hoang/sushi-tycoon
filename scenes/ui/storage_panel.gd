class_name StoragePanel
extends Control

signal closed()

var _btn_style_normal: StyleBoxFlat
var _btn_style_active: StyleBoxFlat
var _btn_style_disabled: StyleBoxFlat
var _row_style: StyleBoxFlat

@onready var summary_label: Label = $Backdrop/CenterContainer/MainPanel/MarginContainer/VBoxContainer/HeaderRow/SummaryLabel
@onready var close_button: Button = $Backdrop/CenterContainer/MainPanel/MarginContainer/VBoxContainer/HeaderRow/CloseButton
@onready var all_sell_button: Button = $Backdrop/CenterContainer/MainPanel/MarginContainer/VBoxContainer/BulkRow/AllSellButton
@onready var all_ice_button: Button = $Backdrop/CenterContainer/MainPanel/MarginContainer/VBoxContainer/BulkRow/AllIceButton
@onready var auto_age_button: Button = $Backdrop/CenterContainer/MainPanel/MarginContainer/VBoxContainer/BulkRow/AutoAgeButton
@onready var items_list: VBoxContainer = $Backdrop/CenterContainer/MainPanel/MarginContainer/VBoxContainer/ScrollContainer/ItemsList


func _ready() -> void:
	_create_row_styles()
	close_button.pressed.connect(close_panel)
	all_sell_button.pressed.connect(_on_all_sell_pressed)
	all_ice_button.pressed.connect(_on_all_ice_pressed)
	auto_age_button.pressed.connect(_on_auto_age_pressed)

	GameState.storage_changed.connect(_on_storage_changed)
	visible = false


func _exit_tree() -> void:
	if GameState.storage_changed.is_connected(_on_storage_changed):
		GameState.storage_changed.disconnect(_on_storage_changed)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		close_panel()
		get_viewport().set_input_as_handled()


func open_panel() -> void:
	visible = true
	refresh()


func close_panel() -> void:
	visible = false
	closed.emit()


func refresh() -> void:
	var counts: Dictionary = GameState.get_storage_mode_counts()
	summary_label.text = "Bán:%d • Đá:%d • Ủ:%d" % [
		int(counts["sell"]),
		int(counts["iced"]),
		int(counts["aging"]),
	]

	for child: Node in items_list.get_children():
		child.queue_free()

	if GameState.storage_items.is_empty():
		var empty_label := Label.new()
		empty_label.add_theme_font_size_override("font_size", 7)
		empty_label.add_theme_color_override("font_color", Color(0.72, 0.82, 0.9, 1.0))
		empty_label.text = "Kho cá đang trống. Hãy lặn xuống biển để bắt cá!"
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		items_list.add_child(empty_label)
		return

	for item: FishStockItem in GameState.storage_items:
		if item == null or item.fish_data == null:
			continue
		items_list.add_child(_build_item_row(item))


func _build_item_row(item: FishStockItem) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _row_style)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 4)
	margin.add_theme_constant_override("margin_right", 4)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_bottom", 2)
	panel.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 4)
	margin.add_child(hbox)

	# 1. Fish icon thumbnail
	var icon := TextureRect.new()
	icon.texture = item.fish_data.texture
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(24, 14)
	hbox.add_child(icon)

	# 2. Info block (Name + Grade + Price / Status)
	var info_box := VBoxContainer.new()
	info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.add_theme_constant_override("separation", 0)
	hbox.add_child(info_box)

	var dish: DishData = GameState.get_dish_for_fish(item.fish_data)
	var est_price: int = GameState.calculate_dish_price(dish, item)
	var title := Label.new()
	title.add_theme_font_size_override("font_size", 7)
	title.add_theme_color_override("font_color", GameEnums.grade_to_color(item.grade))
	title.text = "[%s] %s (~%dG)" % [
		GameEnums.grade_to_string(item.grade),
		item.get_display_name(),
		est_price,
	]
	info_box.add_child(title)

	var status := Label.new()
	status.add_theme_font_size_override("font_size", 6)
	status.add_theme_color_override("font_color", GameEnums.freshness_to_color(item.get_freshness_state()))
	if item.is_aged_perfect:
		status.text = "Ủ chín hoàn hảo! (×%.2f giá)" % GameState.aged_price_multiplier
	else:
		status.text = item.get_status_label(GameState.max_ice_days)
	info_box.add_child(status)

	# 3. Mode toggle buttons: Bán | Đá | Ủ
	var btn_box := HBoxContainer.new()
	btn_box.add_theme_constant_override("separation", 2)
	btn_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hbox.add_child(btn_box)

	var sell_btn: Button = _create_mode_button(
		"Bán",
		item.storage_mode == GameEnums.StorageMode.SELL_NOW or item.is_aged_perfect,
		false
	)
	sell_btn.pressed.connect(func() -> void:
		GameState.set_item_storage_mode(item, GameEnums.StorageMode.SELL_NOW)
	)
	btn_box.add_child(sell_btn)

	var ice_disabled: bool = item.is_aged_perfect
	var ice_btn: Button = _create_mode_button(
		"Đá",
		not item.is_aged_perfect and item.storage_mode == GameEnums.StorageMode.ICED,
		ice_disabled
	)
	ice_btn.pressed.connect(func() -> void:
		GameState.set_item_storage_mode(item, GameEnums.StorageMode.ICED)
	)
	btn_box.add_child(ice_btn)

	var age_disabled: bool = not item.can_be_aged()
	var age_btn: Button = _create_mode_button(
		"Ủ",
		not item.is_aged_perfect and item.storage_mode == GameEnums.StorageMode.AGING,
		age_disabled
	)
	age_btn.pressed.connect(func() -> void:
		GameState.set_item_storage_mode(item, GameEnums.StorageMode.AGING)
	)
	btn_box.add_child(age_btn)

	return panel


func _create_mode_button(text_label: String, is_active: bool, is_disabled: bool) -> Button:
	var btn := Button.new()
	btn.text = text_label
	btn.disabled = is_disabled
	btn.custom_minimum_size = Vector2(24, 14)
	btn.add_theme_font_size_override("font_size", 6)
	btn.add_theme_stylebox_override("normal", _btn_style_active if is_active else _btn_style_normal)
	btn.add_theme_stylebox_override("hover", _btn_style_active)
	btn.add_theme_stylebox_override("pressed", _btn_style_active)
	btn.add_theme_stylebox_override("focus", _btn_style_active if is_active else _btn_style_normal)
	btn.add_theme_stylebox_override("disabled", _btn_style_disabled)
	if is_active:
		btn.add_theme_color_override("font_color", Color(1.0, 0.94, 0.56, 1.0))
	else:
		btn.add_theme_color_override("font_color", Color(0.86, 0.94, 1.0, 1.0))
	btn.add_theme_color_override("font_disabled_color", Color(0.42, 0.48, 0.54, 1.0))
	return btn


func _create_row_styles() -> void:
	_row_style = StyleBoxFlat.new()
	_row_style.bg_color = Color(0.08, 0.16, 0.26, 0.92)
	_row_style.border_width_left = 1
	_row_style.border_width_top = 1
	_row_style.border_width_right = 1
	_row_style.border_width_bottom = 1
	_row_style.border_color = Color(0.28, 0.46, 0.62, 1.0)

	_btn_style_normal = StyleBoxFlat.new()
	_btn_style_normal.bg_color = Color(0.11, 0.24, 0.36, 1.0)
	_btn_style_normal.border_width_left = 1
	_btn_style_normal.border_width_top = 1
	_btn_style_normal.border_width_right = 1
	_btn_style_normal.border_width_bottom = 1
	_btn_style_normal.border_color = Color(0.45, 0.64, 0.78, 1.0)

	_btn_style_active = StyleBoxFlat.new()
	_btn_style_active.bg_color = Color(0.18, 0.46, 0.62, 1.0)
	_btn_style_active.border_width_left = 1
	_btn_style_active.border_width_top = 1
	_btn_style_active.border_width_right = 1
	_btn_style_active.border_width_bottom = 1
	_btn_style_active.border_color = Color(1.0, 0.88, 0.36, 1.0)

	_btn_style_disabled = StyleBoxFlat.new()
	_btn_style_disabled.bg_color = Color(0.09, 0.13, 0.18, 0.85)
	_btn_style_disabled.border_width_left = 1
	_btn_style_disabled.border_width_top = 1
	_btn_style_disabled.border_width_right = 1
	_btn_style_disabled.border_width_bottom = 1
	_btn_style_disabled.border_color = Color(0.24, 0.3, 0.36, 1.0)


func _on_storage_changed() -> void:
	if visible:
		refresh()


func _on_all_sell_pressed() -> void:
	for item: FishStockItem in GameState.storage_items:
		if item != null and not item.is_spoiled:
			item.storage_mode = GameEnums.StorageMode.SELL_NOW
	GameState.storage_changed.emit()
	GameState.state_changed.emit()


func _on_all_ice_pressed() -> void:
	for item: FishStockItem in GameState.storage_items:
		if item != null and not item.is_spoiled and not item.is_aged_perfect:
			item.storage_mode = GameEnums.StorageMode.ICED
	GameState.storage_changed.emit()
	GameState.state_changed.emit()


func _on_auto_age_pressed() -> void:
	for item: FishStockItem in GameState.storage_items:
		if item != null and item.can_be_aged():
			item.storage_mode = GameEnums.StorageMode.AGING
	GameState.storage_changed.emit()
	GameState.state_changed.emit()
