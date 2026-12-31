class_name SushiChef
extends Node2D

enum ChefState {
	IDLE,
	MOVING_TO_PREP,
	PREPPING,
	MOVING_TO_SERVE,
	RETURNING_HOME,
}

signal prep_started(seat_index: int, dish: DishData)
signal order_delivered(seat_index: int, dish: DishData)

@export_group("Di chuyển & Chế biến")
@export var move_speed: float = 120.0
@export var home_x: float = 150.0
@export var prep_x: float = 150.0
@export var min_walk_x: float = 96.0
@export var max_walk_x: float = 204.0
@export var prep_chop_interval: float = 0.14
@export var walk_anim_interval: float = 0.16

var state: ChefState = ChefState.IDLE
var _base_y: float = 102.0
var _target_seat: int = -1
var _current_dish: DishData = null
var _target_serve_x: float = 150.0
var _prep_elapsed: float = 0.0
var _prep_duration: float = 1.5
var _anim_timer: float = 0.0
var _anim_toggle: bool = false

@onready var sprite: Sprite2D = $Sprite2D
@onready var carried_plate: Sprite2D = $CarriedPlate
@onready var prep_bar: ProgressBar = $PrepProgressBar


func _ready() -> void:
	_base_y = position.y
	position.x = home_x
	sprite.frame = 0
	carried_plate.visible = false
	prep_bar.visible = false


func is_busy() -> bool:
	return state != ChefState.IDLE and state != ChefState.RETURNING_HOME


func start_order(seat_index: int, dish: DishData, serve_x: float) -> bool:
	if is_busy() or dish == null:
		return false

	_target_seat = seat_index
	_current_dish = dish
	_target_serve_x = clampf(serve_x, min_walk_x, max_walk_x)
	_prep_duration = maxf(0.4, dish.prep_time)
	_prep_elapsed = 0.0
	_anim_timer = 0.0
	_anim_toggle = false
	carried_plate.visible = false
	prep_bar.visible = false
	state = ChefState.MOVING_TO_PREP
	return true


func reset_to_home() -> void:
	state = ChefState.IDLE
	_target_seat = -1
	_current_dish = null
	_prep_elapsed = 0.0
	position = Vector2(home_x, _base_y)
	sprite.frame = 0
	sprite.flip_h = false
	carried_plate.visible = false
	prep_bar.visible = false


func _process(delta: float) -> void:
	match state:
		ChefState.IDLE:
			position.y = _base_y
			sprite.frame = 0
			sprite.flip_h = false
		ChefState.MOVING_TO_PREP:
			if _move_toward_x(prep_x, delta):
				state = ChefState.PREPPING
				_prep_elapsed = 0.0
				_anim_timer = 0.0
				_anim_toggle = true
				sprite.flip_h = false
				sprite.frame = 2
				prep_bar.max_value = _prep_duration
				prep_bar.value = 0.0
				prep_bar.visible = true
				prep_started.emit(_target_seat, _current_dish)
		ChefState.PREPPING:
			_prep_elapsed += delta
			prep_bar.value = minf(_prep_elapsed, _prep_duration)
			_anim_timer += delta
			if _anim_timer >= prep_chop_interval:
				_anim_timer = 0.0
				_anim_toggle = not _anim_toggle
				sprite.frame = 2 if _anim_toggle else 0
				position.y = _base_y + (1.0 if _anim_toggle else 0.0)
			if _prep_elapsed >= _prep_duration:
				position.y = _base_y
				prep_bar.visible = false
				if _current_dish != null and _current_dish.icon != null:
					carried_plate.texture = _current_dish.icon
					carried_plate.visible = true
				state = ChefState.MOVING_TO_SERVE
				_anim_timer = 0.0
		ChefState.MOVING_TO_SERVE:
			if _move_toward_x(_target_serve_x, delta):
				position.y = _base_y
				carried_plate.visible = false
				var finished_seat: int = _target_seat
				var finished_dish: DishData = _current_dish
				_target_seat = -1
				_current_dish = null
				state = ChefState.RETURNING_HOME
				sprite.frame = 0
				order_delivered.emit(finished_seat, finished_dish)
		ChefState.RETURNING_HOME:
			if _move_toward_x(home_x, delta):
				position.y = _base_y
				sprite.frame = 0
				sprite.flip_h = false
				state = ChefState.IDLE


func _move_toward_x(target_x: float, delta: float) -> bool:
	var dx: float = target_x - position.x
	if absf(dx) <= 1.0:
		position.x = target_x
		position.y = _base_y
		return true

	sprite.flip_h = dx < 0.0
	position.x = move_toward(position.x, target_x, move_speed * delta)
	_anim_timer += delta
	if _anim_timer >= walk_anim_interval:
		_anim_timer = 0.0
		_anim_toggle = not _anim_toggle
		sprite.frame = 1 if _anim_toggle else 0
		position.y = _base_y - (1.0 if _anim_toggle else 0.0)
	return false
