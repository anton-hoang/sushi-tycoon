class_name HarpoonGun
extends Node2D

signal state_changed(new_state: GameEnums.HarpoonState)
signal hook_hit_areas(areas: Array[Area2D], hook: HarpoonHook)
signal fish_hit(fish: Fish, hit_weak_spot: bool)
signal reeling_started(fish: Fish, hit_weak_spot: bool)
signal tension_changed(current: float, max_value: float, is_fish_thrashing: bool)
signal reeling_ended()
signal line_snapped(fish: Fish)
signal fish_caught(fish_data: FishData, hit_weak_spot: bool, struggle_time: float, danger_zone_time: float)

const ROPE_COLOR_NORMAL: Color = Color(0.92, 0.95, 0.98, 0.95)
const ROPE_COLOR_WARN: Color = Color(1.0, 0.85, 0.25, 1.0)
const ROPE_COLOR_DANGER: Color = Color(1.0, 0.28, 0.24, 1.0)

@export var hook_scene: PackedScene

@export_group("Bắn & Thu dây")
@export var fire_speed: float = 240.0
@export var max_range: float = 115.0
@export var return_speed: float = 300.0
@export var aim_guide_length: float = 40.0
@export var return_catch_distance: float = 8.0

@export_group("Kéo dây & Độ căng")
@export var max_tension: float = 100.0
@export var reel_speed: float = 72.0
@export var reel_while_thrashing_multiplier: float = 0.25
@export var reel_tension_rate: float = 18.0
@export var tension_decay_rate: float = 46.0
@export var tension_decay_while_thrashing: float = 22.0
@export var overstretch_tension_rate: float = 32.0
@export var danger_zone_ratio: float = 0.8
@export var catch_distance: float = 24.0
@export var max_line_slack: float = 25.0

var state: GameEnums.HarpoonState = GameEnums.HarpoonState.IDLE
var is_active: bool = true

var _active_hook: HarpoonHook = null
var _hooked_fish: Fish = null
var _hit_weak_spot: bool = false
var _tension: float = 0.0
var _struggle_time: float = 0.0
var _danger_zone_time: float = 0.0

@onready var gun_visual: Node2D = $GunVisual
@onready var muzzle: Marker2D = $Muzzle
@onready var aim_line: Line2D = $AimLine
@onready var rope_line: Line2D = $RopeLine


func _ready() -> void:
	rope_line.visible = false
	_update_aim_line()


func _unhandled_input(event: InputEvent) -> void:
	if not is_active:
		return
	if state == GameEnums.HarpoonState.IDLE and event.is_action_pressed("harpoon_fire"):
		_fire_harpoon()


func _physics_process(delta: float) -> void:
	if not is_active:
		aim_line.visible = false
		return

	match state:
		GameEnums.HarpoonState.IDLE:
			_aim_at_point(get_global_mouse_position())
			aim_line.visible = true
			_update_aim_line()
		GameEnums.HarpoonState.FLYING:
			if not is_instance_valid(_active_hook):
				_finish_return()
				return
			_aim_at_point(_active_hook.global_position)
			_update_rope_line()
			if muzzle.global_position.distance_to(_active_hook.global_position) >= max_range:
				_active_hook.stop_flying()
				_start_return()
		GameEnums.HarpoonState.REELING:
			_process_reeling(delta)
		GameEnums.HarpoonState.RETURNING:
			if not is_instance_valid(_active_hook):
				_finish_return()
				return
			_process_returning(delta)


func is_reeling() -> bool:
	return state == GameEnums.HarpoonState.REELING


func set_active(active: bool) -> void:
	is_active = active
	if not is_active:
		aim_line.visible = false


func reset_gun() -> void:
	var was_reeling: bool = state == GameEnums.HarpoonState.REELING
	if is_instance_valid(_hooked_fish):
		_hooked_fish.release_from_hook()
	_hooked_fish = null
	_hit_weak_spot = false
	_tension = 0.0
	_struggle_time = 0.0
	_danger_zone_time = 0.0

	if is_instance_valid(_active_hook):
		_active_hook.queue_free()
	_active_hook = null

	rope_line.visible = false
	rope_line.default_color = ROPE_COLOR_NORMAL
	rope_line.width = 1.0
	rope_line.clear_points()
	_set_state(GameEnums.HarpoonState.IDLE)
	if was_reeling:
		reeling_ended.emit()
	aim_line.visible = is_active
	_update_aim_line()


func _fire_harpoon() -> void:
	if hook_scene == null:
		push_warning("[HarpoonGun] Chưa gán hook_scene trong Inspector.")
		return

	var target_pos: Vector2 = get_global_mouse_position()
	_aim_at_point(target_pos)

	var aim_vec: Vector2 = target_pos - global_position
	var direction: Vector2 = (
		aim_vec.normalized()
		if aim_vec.length_squared() > 0.01
		else Vector2.RIGHT.rotated(global_rotation)
	)

	var start_pos: Vector2 = muzzle.global_position
	var muzzle_query := PhysicsRayQueryParameters2D.create(global_position, start_pos, 1)
	muzzle_query.collide_with_areas = false
	muzzle_query.collide_with_bodies = true
	var muzzle_hit: Dictionary = get_world_2d().direct_space_state.intersect_ray(muzzle_query)
	if not muzzle_hit.is_empty():
		start_pos = muzzle_hit["position"] as Vector2

	var hook_instance: Node = hook_scene.instantiate()
	if not (hook_instance is HarpoonHook):
		hook_instance.queue_free()
		push_error("[HarpoonGun] hook_scene phải có root là HarpoonHook.")
		return

	_active_hook = hook_instance as HarpoonHook
	_active_hook.top_level = true
	add_child(_active_hook)

	_active_hook.hit_world.connect(_on_hook_hit_world)
	_active_hook.max_range_reached.connect(_on_hook_max_range_reached)
	_active_hook.hit_areas.connect(_on_hook_hit_areas)

	_active_hook.launch(start_pos, direction, fire_speed, max_range)
	aim_line.visible = false
	rope_line.default_color = ROPE_COLOR_NORMAL
	rope_line.width = 1.0
	rope_line.visible = true
	_update_rope_line()
	_set_state(GameEnums.HarpoonState.FLYING)


func _start_reeling(fish: Fish, hit_weak_spot: bool) -> void:
	_hooked_fish = fish
	_hit_weak_spot = hit_weak_spot
	_tension = 0.0
	_struggle_time = 0.0
	_danger_zone_time = 0.0
	_hooked_fish.start_hooked(hit_weak_spot)

	_set_state(GameEnums.HarpoonState.REELING)
	reeling_started.emit(_hooked_fish, _hit_weak_spot)
	tension_changed.emit(_tension, max_tension, _hooked_fish.is_thrashing)


func _process_reeling(delta: float) -> void:
	if not is_instance_valid(_hooked_fish) or not is_instance_valid(_active_hook):
		_end_reeling_and_return()
		return

	var fish_data: FishData = _hooked_fish.fish_data
	if fish_data == null:
		_end_reeling_and_return()
		return

	_struggle_time += delta

	var anchor_pos: Vector2 = global_position
	var to_anchor: Vector2 = anchor_pos - _hooked_fish.global_position
	var distance: float = to_anchor.length()
	var dir_to_anchor: Vector2 = to_anchor.normalized() if distance > 0.001 else Vector2.LEFT
	var away_dir: Vector2 = -dir_to_anchor

	var is_holding_reel: bool = Input.is_action_pressed("harpoon_fire")
	var thrashing: bool = _hooked_fish.is_thrashing
	var max_tether_length: float = max_range + max_line_slack

	var desired_velocity: Vector2 = Vector2.ZERO
	if is_holding_reel:
		if thrashing:
			var net_pull: float = (reel_speed * reel_while_thrashing_multiplier) - (fish_data.pull_strength * 0.45)
			desired_velocity = dir_to_anchor * net_pull
			_tension += (reel_tension_rate + fish_data.thrash_tension_rate) * delta
		else:
			desired_velocity = dir_to_anchor * reel_speed
			_tension += reel_tension_rate * delta
	else:
		if thrashing:
			if distance < max_tether_length:
				desired_velocity = away_dir * fish_data.pull_strength
			_tension -= tension_decay_while_thrashing * delta
		else:
			if distance < max_tether_length:
				desired_velocity = away_dir * (fish_data.pull_strength * 0.25)
			_tension -= tension_decay_rate * delta

	if distance > max_range:
		_tension += overstretch_tension_rate * delta
		if distance > max_tether_length:
			desired_velocity = dir_to_anchor * (distance - max_tether_length) * 6.0

	_tension = clampf(_tension, 0.0, max_tension)
	if _tension / maxf(1.0, max_tension) >= danger_zone_ratio:
		_danger_zone_time += delta
	_hooked_fish.move_hooked(desired_velocity, away_dir)

	var hook_anchor: Vector2 = _hooked_fish.get_hit_zone_global_position(_hit_weak_spot)
	_active_hook.global_position = hook_anchor
	_active_hook.rotation = away_dir.angle()
	_aim_at_point(hook_anchor)
	_update_rope_visual_by_tension()
	_update_rope_line()
	tension_changed.emit(_tension, max_tension, thrashing)

	if _tension >= max_tension:
		_handle_line_snap()
		return

	if _hooked_fish.global_position.distance_to(anchor_pos) <= catch_distance:
		_handle_fish_caught()


func _handle_line_snap() -> void:
	var escaped_fish: Fish = _hooked_fish
	_hooked_fish = null
	if is_instance_valid(escaped_fish):
		escaped_fish.release_from_hook()

	_tension = 0.0
	_danger_zone_time = 0.0
	rope_line.default_color = ROPE_COLOR_NORMAL
	rope_line.width = 1.0
	reeling_ended.emit()
	line_snapped.emit(escaped_fish)
	_start_return()


func _handle_fish_caught() -> void:
	var caught_data: FishData = _hooked_fish.fish_data
	var weak_spot_hit: bool = _hit_weak_spot
	var total_struggle_time: float = _struggle_time
	var total_danger_time: float = _danger_zone_time

	_hooked_fish.queue_free()
	_hooked_fish = null
	_tension = 0.0
	_struggle_time = 0.0
	_danger_zone_time = 0.0

	reeling_ended.emit()
	_finish_return()
	if caught_data != null:
		fish_caught.emit(caught_data, weak_spot_hit, total_struggle_time, total_danger_time)


func _end_reeling_and_return() -> void:
	if is_instance_valid(_hooked_fish):
		_hooked_fish.release_from_hook()
	_hooked_fish = null
	_tension = 0.0
	_danger_zone_time = 0.0
	rope_line.default_color = ROPE_COLOR_NORMAL
	rope_line.width = 1.0
	reeling_ended.emit()
	if is_instance_valid(_active_hook):
		_start_return()
	else:
		_finish_return()


func _process_returning(delta: float) -> void:
	var target_pos: Vector2 = muzzle.global_position
	var to_muzzle: Vector2 = target_pos - _active_hook.global_position
	var distance: float = to_muzzle.length()

	if distance <= return_catch_distance or distance <= return_speed * delta:
		_finish_return()
		return

	_active_hook.global_position = _active_hook.global_position.move_toward(target_pos, return_speed * delta)
	var outward_dir: Vector2 = (_active_hook.global_position - target_pos).normalized()
	if outward_dir != Vector2.ZERO:
		_active_hook.rotation = outward_dir.angle()
	_aim_at_point(_active_hook.global_position)
	_update_rope_line()


func _start_return() -> void:
	if state == GameEnums.HarpoonState.RETURNING:
		return
	rope_line.default_color = ROPE_COLOR_NORMAL
	rope_line.width = 1.0
	_set_state(GameEnums.HarpoonState.RETURNING)


func _finish_return() -> void:
	if is_instance_valid(_active_hook):
		_active_hook.queue_free()
	_active_hook = null
	rope_line.visible = false
	rope_line.default_color = ROPE_COLOR_NORMAL
	rope_line.width = 1.0
	rope_line.clear_points()
	_set_state(GameEnums.HarpoonState.IDLE)
	aim_line.visible = is_active
	_update_aim_line()


func _aim_at_point(world_point: Vector2) -> void:
	var aim_vec: Vector2 = world_point - global_position
	if aim_vec.length_squared() < 0.01:
		return
	rotation = aim_vec.angle()
	gun_visual.scale.y = -1.0 if cos(rotation) < 0.0 else 1.0


func _update_aim_line() -> void:
	var start_local: Vector2 = muzzle.position
	var end_local: Vector2 = muzzle.position + Vector2(aim_guide_length, 0.0)
	aim_line.points = PackedVector2Array([start_local, end_local])


func _update_rope_line() -> void:
	if not is_instance_valid(_active_hook):
		return
	rope_line.points = PackedVector2Array([muzzle.global_position, _active_hook.global_position])


func _update_rope_visual_by_tension() -> void:
	var ratio: float = _tension / maxf(1.0, max_tension)
	if ratio >= 0.8:
		rope_line.default_color = ROPE_COLOR_DANGER
		rope_line.width = 1.5
	elif ratio >= 0.5:
		rope_line.default_color = ROPE_COLOR_WARN
		rope_line.width = 1.0
	else:
		rope_line.default_color = ROPE_COLOR_NORMAL
		rope_line.width = 1.0


func _set_state(new_state: GameEnums.HarpoonState) -> void:
	if state == new_state:
		return
	state = new_state
	state_changed.emit(state)


func _on_hook_hit_world() -> void:
	_start_return()


func _on_hook_max_range_reached() -> void:
	_start_return()


func _on_hook_hit_areas(areas: Array[Area2D]) -> void:
	hook_hit_areas.emit(areas, _active_hook)

	var target_fish: Fish = null
	var hit_weak_spot: bool = false
	for area: Area2D in areas:
		if not is_instance_valid(area):
			continue
		var parent_node: Node = area.get_parent()
		if not (parent_node is Fish):
			continue
		var candidate: Fish = parent_node as Fish
		if candidate.state == GameEnums.FishState.HOOKED:
			continue
		if (area.collision_layer & 8) != 0:
			target_fish = candidate
			hit_weak_spot = true
			break
		if target_fish == null and (area.collision_layer & 4) != 0:
			target_fish = candidate

	if target_fish != null:
		fish_hit.emit(target_fish, hit_weak_spot)
		_start_reeling(target_fish, hit_weak_spot)
		return

	if state == GameEnums.HarpoonState.FLYING:
		_start_return()
