class_name Diver
extends CharacterBody2D

signal oxygen_changed(current: float, max_value: float)
signal oxygen_depleted()
signal depth_changed(depth_meters: float)

const HAND_OFFSET_BASE: Vector2 = Vector2(11.0, 5.0)
const FLIPPER_OFFSET_BASE: Vector2 = Vector2(-20.0, 1.0)
const MASK_OFFSET_BASE: Vector2 = Vector2(14.0, 0.0)

@export_group("Di chuyển")
@export var swim_speed: float = 88.0
@export var reeling_speed_multiplier: float = 0.55
@export var acceleration: float = 420.0
@export var water_drag: float = 280.0

@export_group("Hoạt ảnh & Bong bóng")
@export var max_swim_tilt_degrees: float = 28.0
@export var tilt_smooth_speed: float = 8.0
@export var swim_bubble_min_speed: float = 12.0

@export_group("Oxy")
@export var max_oxygen: float = 60.0
@export var oxygen_drain_rate: float = 1.0

@export_group("Độ sâu")
@export var surface_y: float = 24.0
@export var pixels_per_meter: float = 12.0

var current_oxygen: float = 60.0
var is_active: bool = true
var facing_dir: int = 1

var _last_depth_tenths: int = -1

@onready var visual_root: Node2D = $VisualRoot
@onready var diver_sprite: Sprite2D = $VisualRoot/DiverSprite
@onready var swim_bubbles: CPUParticles2D = $SwimBubbles
@onready var breath_bubbles: CPUParticles2D = $BreathBubbles
@onready var harpoon_gun: HarpoonGun = $HarpoonGun
@onready var camera_2d: Camera2D = $Camera2D


func _ready() -> void:
	current_oxygen = max_oxygen
	_apply_facing_attachments()
	oxygen_changed.emit(current_oxygen, max_oxygen)
	_emit_depth_if_changed(true)


func _physics_process(delta: float) -> void:
	if not is_active:
		velocity = Vector2.ZERO
		swim_bubbles.emitting = false
		breath_bubbles.emitting = false
		return

	_handle_movement(delta)
	_update_facing_toward_mouse()
	_update_visual_tilt_and_bubbles(delta)
	_emit_depth_if_changed(false)
	_handle_oxygen(delta)


func get_depth_meters() -> float:
	return maxf(0.0, (global_position.y - surface_y) / maxf(1.0, pixels_per_meter))


func _emit_depth_if_changed(force: bool) -> void:
	var depth: float = get_depth_meters()
	var tenths: int = int(roundf(depth * 10.0))
	if force or tenths != _last_depth_tenths:
		_last_depth_tenths = tenths
		depth_changed.emit(float(tenths) / 10.0)


func _handle_movement(delta: float) -> void:
	var input_dir: Vector2 = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	var current_max_speed: float = (
		swim_speed * reeling_speed_multiplier
		if harpoon_gun != null and harpoon_gun.is_reeling()
		else swim_speed
	)
	if input_dir != Vector2.ZERO:
		velocity = velocity.move_toward(input_dir * current_max_speed, acceleration * delta)
	else:
		velocity = velocity.move_toward(Vector2.ZERO, water_drag * delta)

	move_and_slide()


func _update_facing_toward_mouse() -> void:
	if harpoon_gun != null and harpoon_gun.state != GameEnums.HarpoonState.IDLE:
		set_facing(1 if cos(harpoon_gun.rotation) >= 0.0 else -1)
		return
	var dx: float = get_global_mouse_position().x - global_position.x
	if absf(dx) > 2.0:
		set_facing(1 if dx >= 0.0 else -1)


func _update_visual_tilt_and_bubbles(delta: float) -> void:
	var speed: float = velocity.length()
	var target_tilt: float = 0.0
	if speed > 8.0:
		var vertical_ratio: float = clampf(velocity.y / maxf(1.0, swim_speed), -1.0, 1.0)
		target_tilt = vertical_ratio * deg_to_rad(max_swim_tilt_degrees) * float(facing_dir)

	visual_root.rotation = lerpf(visual_root.rotation, target_tilt, minf(1.0, tilt_smooth_speed * delta))
	_apply_facing_attachments()

	swim_bubbles.emitting = speed > swim_bubble_min_speed
	breath_bubbles.emitting = true


func _apply_facing_attachments() -> void:
	var dir_f: float = float(facing_dir)
	var rot: float = visual_root.rotation if visual_root != null else 0.0

	if diver_sprite != null:
		diver_sprite.flip_h = facing_dir < 0
	if harpoon_gun != null:
		var hand_local := Vector2(HAND_OFFSET_BASE.x * dir_f, HAND_OFFSET_BASE.y)
		harpoon_gun.position = hand_local.rotated(rot)
	if swim_bubbles != null:
		var flipper_local := Vector2(FLIPPER_OFFSET_BASE.x * dir_f, FLIPPER_OFFSET_BASE.y)
		swim_bubbles.position = flipper_local.rotated(rot)
		swim_bubbles.direction = Vector2(-dir_f, -0.35).normalized()
	if breath_bubbles != null:
		var mask_local := Vector2(MASK_OFFSET_BASE.x * dir_f, MASK_OFFSET_BASE.y)
		breath_bubbles.position = mask_local.rotated(rot)


func _handle_oxygen(delta: float) -> void:
	if max_oxygen <= 0.0 or oxygen_drain_rate <= 0.0:
		return

	var previous_oxygen: float = current_oxygen
	current_oxygen = maxf(0.0, current_oxygen - oxygen_drain_rate * delta)
	if not is_equal_approx(previous_oxygen, current_oxygen):
		oxygen_changed.emit(current_oxygen, max_oxygen)

	if current_oxygen <= 0.0:
		stop_diving()
		oxygen_depleted.emit()


func stop_diving() -> void:
	is_active = false
	velocity = Vector2.ZERO
	if swim_bubbles != null:
		swim_bubbles.emitting = false
	if breath_bubbles != null:
		breath_bubbles.emitting = false
	if harpoon_gun != null:
		harpoon_gun.set_active(false)
		harpoon_gun.reset_gun()


func set_facing(dir: int) -> void:
	var clamped_dir: int = -1 if dir < 0 else 1
	if facing_dir == clamped_dir:
		return
	facing_dir = clamped_dir
	_apply_facing_attachments()


func set_camera_limits(left: int, top: int, right: int, bottom: int) -> void:
	if camera_2d == null:
		return
	camera_2d.limit_left = left
	camera_2d.limit_top = top
	camera_2d.limit_right = right
	camera_2d.limit_bottom = bottom


func reset_diver(spawn_position: Vector2) -> void:
	global_position = spawn_position
	velocity = Vector2.ZERO
	current_oxygen = max_oxygen
	is_active = true
	if visual_root != null:
		visual_root.rotation = 0.0
	set_facing(1)
	_apply_facing_attachments()
	if swim_bubbles != null:
		swim_bubbles.emitting = false
		swim_bubbles.restart()
	if breath_bubbles != null:
		breath_bubbles.emitting = true
	harpoon_gun.set_active(true)
	harpoon_gun.reset_gun()
	if camera_2d != null:
		camera_2d.reset_smoothing()
	oxygen_changed.emit(current_oxygen, max_oxygen)
	_emit_depth_if_changed(true)
