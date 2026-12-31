class_name CustomerSeat
extends Node2D

enum SeatState {
	EMPTY,
	ENTERING,
	WAITING_ORDER,
	QUEUED,
	BEING_SERVED,
	EATING,
	LEAVING,
}

signal seat_clicked(seat_index: int)
signal customer_timed_out(seat_index: int, customer: CustomerData)
signal seat_freed(seat_index: int)

@export_group("Cấu hình Ghế khách")
@export var seat_index: int = 0
@export var doorway_x: float = 278.0
@export var walk_speed: float = 155.0
@export var eat_duration: float = 3.2
@export var plate_offset: Vector2 = Vector2(18.0, -19.0)

var state: SeatState = SeatState.EMPTY
var customer_data: CustomerData = null
var ordered_dish: DishData = null
var patience_max: float = 20.0
var patience_remaining: float = 20.0

var _eat_timer: float = 0.0
var _float_timer: float = 0.0
var _float_start_y: float = -48.0

var _bubble_normal_style: StyleBoxFlat
var _bubble_hover_style: StyleBoxFlat
var _bubble_queued_style: StyleBoxFlat
var _bubble_cooking_style: StyleBoxFlat
var _patience_fill_style: StyleBoxFlat

@onready var plate_sprite: Sprite2D = $PlateSprite
@onready var customer_sprite: Sprite2D = $CustomerSprite
@onready var order_bubble: PanelContainer = $OrderBubble
@onready var hotkey_label: Label = $OrderBubble/MarginContainer/VBoxContainer/TopRow/HotkeyLabel
@onready var dish_icon_rect: TextureRect = $OrderBubble/MarginContainer/VBoxContainer/TopRow/DishIcon
@onready var fav_label: Label = $OrderBubble/MarginContainer/VBoxContainer/TopRow/FavLabel
@onready var status_label: Label = $OrderBubble/MarginContainer/VBoxContainer/StatusLabel
@onready var patience_bar: ProgressBar = $OrderBubble/MarginContainer/VBoxContainer/PatienceBar
@onready var click_button: Button = $OrderBubble/ClickButton
@onready var feedback_label: Label = $FeedbackLabel


func _ready() -> void:
	_setup_styles()
	plate_sprite.position = plate_offset
	plate_sprite.visible = false
	customer_sprite.visible = false
	order_bubble.visible = false
	feedback_label.visible = false

	click_button.pressed.connect(_on_bubble_pressed)
	click_button.mouse_entered.connect(_on_bubble_hover_changed.bind(true))
	click_button.mouse_exited.connect(_on_bubble_hover_changed.bind(false))
	hotkey_label.text = "[%d]" % (seat_index + 1)


func is_empty() -> bool:
	return state == SeatState.EMPTY


func is_waiting_for_click() -> bool:
	return state == SeatState.WAITING_ORDER


func is_active_order() -> bool:
	return state == SeatState.WAITING_ORDER or state == SeatState.QUEUED or state == SeatState.BEING_SERVED


func seat_customer(customer: CustomerData, dish: DishData) -> void:
	if customer == null or dish == null:
		return
	customer_data = customer
	ordered_dish = dish
	patience_max = maxf(6.0, customer.patience_seconds)
	patience_remaining = patience_max
	_eat_timer = 0.0

	customer_sprite.texture = customer.texture
	customer_sprite.modulate = Color.WHITE
	customer_sprite.position = Vector2(doorway_x - global_position.x, 0.0)
	customer_sprite.visible = true
	plate_sprite.visible = false
	order_bubble.visible = false

	state = SeatState.ENTERING
	_refresh_bubble_visuals()


func switch_ordered_dish(new_dish: DishData) -> void:
	if new_dish == null:
		return
	if state != SeatState.ENTERING and state != SeatState.WAITING_ORDER and state != SeatState.QUEUED:
		return
	ordered_dish = new_dish
	_refresh_bubble_visuals()
	if state != SeatState.ENTERING:
		show_floating_text("Đổi món!", Color(0.82, 0.94, 1.0, 1.0))


func mark_queued() -> void:
	if state != SeatState.WAITING_ORDER:
		return
	state = SeatState.QUEUED
	_refresh_bubble_visuals()


func unqueue_to_waiting() -> void:
	if state != SeatState.QUEUED:
		return
	state = SeatState.WAITING_ORDER
	_refresh_bubble_visuals()


func mark_being_served() -> void:
	if state != SeatState.WAITING_ORDER and state != SeatState.QUEUED:
		return
	state = SeatState.BEING_SERVED
	_refresh_bubble_visuals()


func serve_dish(dish: DishData, earned_gold: int, bonus_tag: String = "") -> void:
	if dish != null and dish.icon != null:
		plate_sprite.texture = dish.icon
		plate_sprite.visible = true

	order_bubble.visible = false
	_eat_timer = eat_duration
	state = SeatState.EATING

	var msg: String = "+%dG!" % earned_gold
	if not bonus_tag.is_empty():
		msg = "+%dG %s" % [earned_gold, bonus_tag]
	show_floating_text(msg, Color(1.0, 0.9, 0.36, 1.0))


func dismiss_politely(message: String = "Hết món rồi...") -> void:
	if state == SeatState.EMPTY or state == SeatState.LEAVING:
		return
	order_bubble.visible = false
	plate_sprite.visible = false
	state = SeatState.LEAVING
	if not message.is_empty():
		show_floating_text(message, Color(0.85, 0.88, 0.94, 1.0))


func reset_seat() -> void:
	state = SeatState.EMPTY
	customer_data = null
	ordered_dish = null
	patience_remaining = 0.0
	_eat_timer = 0.0
	_float_timer = 0.0
	customer_sprite.visible = false
	customer_sprite.position = Vector2.ZERO
	customer_sprite.modulate = Color.WHITE
	plate_sprite.visible = false
	plate_sprite.texture = null
	order_bubble.visible = false
	feedback_label.visible = false


func show_floating_text(text: String, color: Color) -> void:
	feedback_label.text = text
	feedback_label.add_theme_color_override("font_color", color)
	feedback_label.position = Vector2(-34.0, _float_start_y)
	feedback_label.modulate = Color.WHITE
	feedback_label.visible = true
	_float_timer = 1.4


func _process(delta: float) -> void:
	_update_floating_text(delta)

	match state:
		SeatState.ENTERING:
			customer_sprite.position.x = move_toward(customer_sprite.position.x, 0.0, walk_speed * delta)
			if absf(customer_sprite.position.x) <= 1.0:
				customer_sprite.position = Vector2.ZERO
				state = SeatState.WAITING_ORDER
				order_bubble.visible = true
				_refresh_bubble_visuals()
		SeatState.WAITING_ORDER, SeatState.QUEUED:
			patience_remaining = maxf(0.0, patience_remaining - delta)
			_update_patience_bar()
			if patience_remaining <= 0.0:
				_handle_timeout()
		SeatState.BEING_SERVED:
			# Tạm giữ kiên nhẫn trong lúc Đầu bếp đang chế biến & bưng đĩa ra
			_update_patience_bar()
		SeatState.EATING:
			_eat_timer -= delta
			# Nhấp nhô nhẹ khi đang ăn
			customer_sprite.position.y = -1.0 if int(_eat_timer * 5.0) % 2 == 0 else 0.0
			if _eat_timer <= 0.0:
				customer_sprite.position.y = 0.0
				plate_sprite.visible = false
				state = SeatState.LEAVING
		SeatState.LEAVING:
			var exit_local_x: float = doorway_x - global_position.x
			customer_sprite.position.x = move_toward(customer_sprite.position.x, exit_local_x, walk_speed * delta)
			if absf(customer_sprite.position.x - exit_local_x) <= 2.0:
				customer_sprite.visible = false
				customer_sprite.modulate = Color.WHITE
				customer_data = null
				ordered_dish = null
				state = SeatState.EMPTY
				seat_freed.emit(seat_index)


func _handle_timeout() -> void:
	var leaving_customer: CustomerData = customer_data
	order_bubble.visible = false
	plate_sprite.visible = false
	customer_sprite.modulate = Color(1.0, 0.65, 0.62, 1.0)
	state = SeatState.LEAVING
	show_floating_text("Chờ lâu quá!", Color(1.0, 0.44, 0.4, 1.0))
	customer_timed_out.emit(seat_index, leaving_customer)


func _update_floating_text(delta: float) -> void:
	if _float_timer <= 0.0:
		return
	_float_timer -= delta
	feedback_label.position.y -= 13.0 * delta
	feedback_label.modulate.a = clampf(_float_timer / 0.45, 0.0, 1.0)
	if _float_timer <= 0.0:
		feedback_label.visible = false


func _refresh_bubble_visuals() -> void:
	hotkey_label.text = "[%d]" % (seat_index + 1)
	if ordered_dish != null:
		dish_icon_rect.texture = ordered_dish.icon
		var is_fav: bool = customer_data != null and customer_data.likes_fish(ordered_dish.required_fish)
		fav_label.visible = is_fav
	else:
		dish_icon_rect.texture = null
		fav_label.visible = false

	match state:
		SeatState.WAITING_ORDER:
			order_bubble.add_theme_stylebox_override("panel", _bubble_normal_style)
			status_label.text = ordered_dish.display_name if ordered_dish != null else ""
			status_label.add_theme_color_override("font_color", Color(0.96, 0.92, 0.84, 1.0))
			click_button.disabled = false
		SeatState.QUEUED:
			order_bubble.add_theme_stylebox_override("panel", _bubble_queued_style)
			status_label.text = "Đã nhận..."
			status_label.add_theme_color_override("font_color", Color(1.0, 0.92, 0.48, 1.0))
			click_button.disabled = true
		SeatState.BEING_SERVED:
			order_bubble.add_theme_stylebox_override("panel", _bubble_cooking_style)
			status_label.text = "Đang làm!"
			status_label.add_theme_color_override("font_color", Color(0.58, 0.98, 0.68, 1.0))
			click_button.disabled = true

	_update_patience_bar()


func _update_patience_bar() -> void:
	patience_bar.max_value = patience_max
	patience_bar.value = patience_remaining
	var ratio: float = patience_remaining / maxf(0.1, patience_max)
	if state == SeatState.BEING_SERVED:
		_patience_fill_style.bg_color = Color(0.45, 0.92, 0.56, 1.0)
	elif ratio > 0.5:
		_patience_fill_style.bg_color = Color(0.42, 0.86, 0.46, 1.0)
	elif ratio > 0.25:
		_patience_fill_style.bg_color = Color(1.0, 0.78, 0.26, 1.0)
	else:
		_patience_fill_style.bg_color = Color(0.96, 0.32, 0.3, 1.0)


func _on_bubble_pressed() -> void:
	if state == SeatState.WAITING_ORDER:
		seat_clicked.emit(seat_index)


func _on_bubble_hover_changed(is_hovered: bool) -> void:
	if state != SeatState.WAITING_ORDER:
		return
	order_bubble.add_theme_stylebox_override(
		"panel",
		_bubble_hover_style if is_hovered else _bubble_normal_style
	)


func _setup_styles() -> void:
	_bubble_normal_style = StyleBoxFlat.new()
	_bubble_normal_style.bg_color = Color(0.1, 0.08, 0.1, 0.93)
	_bubble_normal_style.border_width_left = 1
	_bubble_normal_style.border_width_top = 1
	_bubble_normal_style.border_width_right = 1
	_bubble_normal_style.border_width_bottom = 1
	_bubble_normal_style.border_color = Color(0.88, 0.7, 0.44, 1.0)

	_bubble_hover_style = _bubble_normal_style.duplicate() as StyleBoxFlat
	_bubble_hover_style.bg_color = Color(0.18, 0.13, 0.12, 0.96)
	_bubble_hover_style.border_color = Color(1.0, 0.92, 0.46, 1.0)

	_bubble_queued_style = _bubble_normal_style.duplicate() as StyleBoxFlat
	_bubble_queued_style.bg_color = Color(0.2, 0.16, 0.08, 0.95)
	_bubble_queued_style.border_color = Color(1.0, 0.84, 0.3, 1.0)

	_bubble_cooking_style = _bubble_normal_style.duplicate() as StyleBoxFlat
	_bubble_cooking_style.bg_color = Color(0.08, 0.2, 0.14, 0.95)
	_bubble_cooking_style.border_color = Color(0.48, 0.94, 0.6, 1.0)

	_patience_fill_style = StyleBoxFlat.new()
	_patience_fill_style.bg_color = Color(0.42, 0.86, 0.46, 1.0)
	patience_bar.add_theme_stylebox_override("fill", _patience_fill_style)
