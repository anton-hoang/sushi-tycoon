class_name Fish
extends CharacterBody2D

const BOUNDS_MARGIN: float = 36.0
const WALL_AVOID_MARGIN: float = 44.0
const WORLD_LAYER_MASK: int = 1

@export var fish_data: FishData

@export_group("Bơi & Tuần tra")
@export var acceleration: float = 220.0
@export var patrol_pause_min: float = 0.2
@export var patrol_pause_max: float = 0.8
@export var waypoint_reach_distance: float = 14.0
@export var obstacle_lookahead: float = 42.0
@export var hit_flash_duration: float = 0.18

@export_group("Hiển thị khi bị móc")
@export var thrash_tint: Color = Color(1.45, 0.45, 0.38, 1.0)
@export var rest_tint: Color = Color(0.86, 0.96, 1.0, 1.0)
@export var thrash_shake_px: float = 1.4

var state: GameEnums.FishState = GameEnums.FishState.PATROL
var facing_dir: int = 1
var is_thrashing: bool = false

var _swim_bounds: Rect2 = Rect2(0.0, 24.0, 640.0, 696.0)
var _diver: Diver = null
var _terrain_layer: TileMapLayer = null
var _pixels_per_meter: float = 12.0
var _patrol_target: Vector2 = Vector2.ZERO
var _pause_timer: float = 0.0
var _force_flee_timer: float = 0.0
var _flash_timer: float = 0.0
var _hook_phase_timer: float = 0.0
var _base_scale: Vector2 = Vector2.ONE
var _body_offset: Vector2 = Vector2(-7.0, 0.0)
var _weak_spot_offset: Vector2 = Vector2(21.0, 1.0)
var _physics_half_size: Vector2 = Vector2(27.0, 8.0)
var _whisker_angles: PackedFloat32Array = PackedFloat32Array([0.0, 0.55, -0.55, 1.15, -1.15, 1.75, -1.75])

@onready var visual_root: Node2D = $VisualRoot
@onready var fish_sprite: Sprite2D = $VisualRoot/FishSprite
@onready var physics_collision: CollisionShape2D = $PhysicsCollision
@onready var body_area: Area2D = $BodyArea
@onready var body_shape_node: CollisionShape2D = $BodyArea/CollisionShape2D
@onready var weak_spot_area: Area2D = $WeakSpotArea
@onready var weak_spot_shape_node: CollisionShape2D = $WeakSpotArea/CollisionShape2D
@onready var alert_label: Label = $AlertLabel


func _ready() -> void:
	_apply_fish_data()
	_pick_new_patrol_target()
	alert_label.visible = false


func setup(
	p_fish_data: FishData,
	p_swim_bounds: Rect2,
	p_diver: Diver,
	p_terrain_layer: TileMapLayer = null,
	p_pixels_per_meter: float = 12.0
) -> void:
	fish_data = p_fish_data
	_swim_bounds = p_swim_bounds
	_diver = p_diver
	_terrain_layer = p_terrain_layer
	_pixels_per_meter = maxf(1.0, p_pixels_per_meter)
	if is_node_ready():
		_apply_fish_data()
		_pick_new_patrol_target()


func _physics_process(delta: float) -> void:
	if fish_data == null:
		return

	_update_flash(delta)
	if _force_flee_timer > 0.0:
		_force_flee_timer = maxf(0.0, _force_flee_timer - delta)

	match state:
		GameEnums.FishState.PATROL:
			_process_patrol(delta)
			move_and_slide()
			if get_slide_collision_count() > 0:
				var col: KinematicCollision2D = get_slide_collision(0)
				_pick_new_patrol_target(col.get_normal())
			if absf(velocity.x) > 4.0:
				set_facing(1 if velocity.x > 0.0 else -1)
		GameEnums.FishState.FLEE:
			_process_flee(delta)
			move_and_slide()
			if absf(velocity.x) > 4.0:
				set_facing(1 if velocity.x > 0.0 else -1)
		GameEnums.FishState.HOOKED:
			_process_hooked_phase(delta)


func start_hooked(hit_weak_spot: bool) -> void:
	if fish_data == null:
		return
	state = GameEnums.FishState.HOOKED
	velocity = Vector2.ZERO
	body_area.set_deferred("monitorable", false)
	weak_spot_area.set_deferred("monitorable", false)

	_flash_timer = hit_flash_duration
	visual_root.modulate = Color(1.6, 1.35, 0.5, 1.0) if hit_weak_spot else Color(1.4, 1.4, 1.4, 1.0)

	if hit_weak_spot:
		is_thrashing = false
		_hook_phase_timer = maxf(0.7, fish_data.rest_duration_min)
	else:
		is_thrashing = true
		_hook_phase_timer = randf_range(fish_data.thrash_duration_min, fish_data.thrash_duration_max)

	_update_hooked_visuals()


func move_hooked(desired_velocity: Vector2, away_from_diver: Vector2) -> void:
	if state != GameEnums.FishState.HOOKED:
		return
	velocity = desired_velocity
	move_and_slide()
	if absf(away_from_diver.x) > 0.08:
		set_facing(1 if away_from_diver.x > 0.0 else -1)


func release_from_hook() -> void:
	body_area.set_deferred("monitorable", true)
	weak_spot_area.set_deferred("monitorable", true)
	is_thrashing = false
	visual_root.position = Vector2.ZERO
	visual_root.modulate = Color.WHITE
	_force_flee_timer = 2.0
	_enter_flee_state()


func _process_hooked_phase(delta: float) -> void:
	_hook_phase_timer -= delta
	if _hook_phase_timer <= 0.0:
		is_thrashing = not is_thrashing
		if is_thrashing:
			_hook_phase_timer = randf_range(fish_data.thrash_duration_min, fish_data.thrash_duration_max)
		else:
			_hook_phase_timer = randf_range(fish_data.rest_duration_min, fish_data.rest_duration_max)

	_update_hooked_visuals()


func _update_hooked_visuals() -> void:
	alert_label.visible = true
	if is_thrashing:
		alert_label.text = "!!!"
		alert_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.24, 1.0))
		visual_root.position = Vector2(
			randf_range(-thrash_shake_px, thrash_shake_px),
			randf_range(-thrash_shake_px, thrash_shake_px)
		)
		if _flash_timer <= 0.0:
			visual_root.modulate = thrash_tint
	else:
		alert_label.text = "..."
		alert_label.add_theme_color_override("font_color", Color(0.58, 0.92, 1.0, 1.0))
		visual_root.position = Vector2.ZERO
		if _flash_timer <= 0.0:
			visual_root.modulate = rest_tint


func _process_patrol(delta: float) -> void:
	alert_label.visible = false
	visual_root.position = Vector2.ZERO
	if _should_flee_from_diver():
		_enter_flee_state()
		return

	if _pause_timer > 0.0:
		_pause_timer -= delta
		velocity = velocity.move_toward(Vector2.ZERO, acceleration * delta)
		if _pause_timer <= 0.0:
			_pick_new_patrol_target()
		return

	var to_target: Vector2 = _patrol_target - global_position
	if to_target.length() <= waypoint_reach_distance:
		_pause_timer = randf_range(patrol_pause_min, patrol_pause_max)
		return

	var desired_dir: Vector2 = _steer_around_obstacles(to_target.normalized())
	var desired_velocity: Vector2 = desired_dir * fish_data.swim_speed
	velocity = velocity.move_toward(desired_velocity, acceleration * delta)


func _process_flee(delta: float) -> void:
	alert_label.visible = true
	alert_label.text = "!"
	alert_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.28, 1.0))
	visual_root.position = Vector2.ZERO

	if _diver == null or not is_instance_valid(_diver):
		state = GameEnums.FishState.PATROL
		_pick_new_patrol_target()
		return

	var dist_to_diver: float = global_position.distance_to(_diver.global_position)
	if dist_to_diver >= fish_data.safe_radius and _force_flee_timer <= 0.0:
		state = GameEnums.FishState.PATROL
		alert_label.visible = false
		_pick_new_patrol_target()
		return

	var flee_dir: Vector2 = (global_position - _diver.global_position).normalized()
	if flee_dir == Vector2.ZERO:
		flee_dir = Vector2(float(facing_dir), 0.0)

	flee_dir = _apply_wall_avoidance(flee_dir)
	flee_dir = _steer_around_obstacles(flee_dir)
	var desired_velocity: Vector2 = flee_dir * fish_data.flee_speed
	velocity = velocity.move_toward(desired_velocity, acceleration * 1.8 * delta)


func _should_flee_from_diver() -> bool:
	if _diver == null or not is_instance_valid(_diver) or not _diver.is_active:
		return false
	return global_position.distance_to(_diver.global_position) <= fish_data.detect_radius


func _enter_flee_state() -> void:
	state = GameEnums.FishState.FLEE
	_pause_timer = 0.0
	alert_label.visible = true
	alert_label.text = "!"
	alert_label.add_theme_color_override("font_color", Color(1.0, 0.88, 0.28, 1.0))


func _steer_around_obstacles(desired_dir: Vector2) -> Vector2:
	if desired_dir == Vector2.ZERO or obstacle_lookahead <= 4.0:
		return desired_dir

	var world_2d: World2D = get_world_2d()
	if world_2d == null:
		return desired_dir
	var space_state: PhysicsDirectSpaceState2D = world_2d.direct_space_state

	var center_hit: Dictionary = _cast_world_ray(space_state, desired_dir, obstacle_lookahead)
	if center_hit.is_empty():
		return desired_dir

	var best_dir: Vector2 = Vector2.ZERO
	var best_score: float = -INF
	for angle_offset: float in _whisker_angles:
		if is_zero_approx(angle_offset):
			continue
		var candidate_dir: Vector2 = desired_dir.rotated(angle_offset)
		var hit: Dictionary = _cast_world_ray(space_state, candidate_dir, obstacle_lookahead)
		var clear_ratio: float = 1.0
		if not hit.is_empty():
			clear_ratio = global_position.distance_to(hit["position"] as Vector2) / obstacle_lookahead
		var alignment: float = candidate_dir.dot(desired_dir)
		var score: float = clear_ratio * 2.0 + alignment * 0.75
		if score > best_score:
			best_score = score
			best_dir = candidate_dir

	var wall_normal: Vector2 = center_hit["normal"] as Vector2
	var blended: Vector2 = (best_dir + wall_normal * 0.45).normalized()
	return blended if blended != Vector2.ZERO else wall_normal


func _cast_world_ray(
	space_state: PhysicsDirectSpaceState2D,
	dir: Vector2,
	distance: float
) -> Dictionary:
	var query := PhysicsRayQueryParameters2D.create(
		global_position,
		global_position + dir * distance,
		WORLD_LAYER_MASK
	)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	return space_state.intersect_ray(query)


func _apply_wall_avoidance(dir: Vector2) -> Vector2:
	var steer: Vector2 = dir
	var left_edge: float = _swim_bounds.position.x + WALL_AVOID_MARGIN
	var right_edge: float = _swim_bounds.end.x - WALL_AVOID_MARGIN
	var top_edge: float = _swim_bounds.position.y + WALL_AVOID_MARGIN
	var bottom_edge: float = _swim_bounds.end.y - WALL_AVOID_MARGIN

	if global_position.x < left_edge:
		steer.x += 1.2
	elif global_position.x > right_edge:
		steer.x -= 1.2

	if global_position.y < top_edge:
		steer.y += 1.2
	elif global_position.y > bottom_edge:
		steer.y -= 1.2

	return steer.normalized() if steer != Vector2.ZERO else dir


func _pick_new_patrol_target(preferred_normal: Vector2 = Vector2.ZERO) -> void:
	var min_x: float = _swim_bounds.position.x + BOUNDS_MARGIN
	var max_x: float = _swim_bounds.end.x - BOUNDS_MARGIN
	var min_y: float = _swim_bounds.position.y + BOUNDS_MARGIN + 20.0
	var max_y: float = _swim_bounds.end.y - BOUNDS_MARGIN

	if fish_data != null:
		var hab_min_y: float = _swim_bounds.position.y + fish_data.min_depth_meters * _pixels_per_meter
		var hab_max_y: float = _swim_bounds.position.y + fish_data.max_depth_meters * _pixels_per_meter
		min_y = clampf(hab_min_y, min_y, max_y - 24.0)
		max_y = clampf(hab_max_y, min_y + 24.0, max_y)

	var world_2d: World2D = get_world_2d()
	var space_state: PhysicsDirectSpaceState2D = world_2d.direct_space_state if world_2d != null else null

	for _attempt: int in range(12):
		var offset_x: float = randf_range(-130.0, 130.0)
		if absf(offset_x) < 35.0:
			offset_x = 60.0 if randf() >= 0.5 else -60.0
		var offset_y: float = randf_range(-56.0, 56.0)

		if preferred_normal != Vector2.ZERO:
			var raw_dir := Vector2(offset_x, offset_y).normalized()
			if raw_dir.dot(preferred_normal) < 0.0:
				offset_x = -offset_x if absf(preferred_normal.x) >= absf(preferred_normal.y) else offset_x
				offset_y = -offset_y if absf(preferred_normal.y) > absf(preferred_normal.x) else offset_y

		var candidate := Vector2(
			clampf(global_position.x + offset_x, min_x, max_x),
			clampf(global_position.y + offset_y, min_y, max_y)
		)

		if not _is_point_clear_in_terrain(candidate):
			continue

		if space_state != null:
			var to_cand: Vector2 = candidate - global_position
			var dist: float = to_cand.length()
			if dist > 8.0:
				var hit: Dictionary = _cast_world_ray(space_state, to_cand / dist, dist)
				if not hit.is_empty():
					continue

		_patrol_target = candidate
		return

	if preferred_normal != Vector2.ZERO:
		_patrol_target = Vector2(
			clampf(global_position.x + preferred_normal.x * 48.0, min_x, max_x),
			clampf(global_position.y + preferred_normal.y * 48.0, min_y, max_y)
		)
	else:
		_patrol_target = Vector2(
			clampf(global_position.x + float(-facing_dir) * 48.0, min_x, max_x),
			clampf(global_position.y, min_y, max_y)
		)


func _is_point_clear_in_terrain(world_point: Vector2) -> bool:
	if _terrain_layer == null or not is_instance_valid(_terrain_layer):
		return true
	var pad := Vector2(_physics_half_size.x + 6.0, _physics_half_size.y + 6.0)
	var top_left: Vector2i = _terrain_layer.local_to_map(_terrain_layer.to_local(world_point - pad))
	var bottom_right: Vector2i = _terrain_layer.local_to_map(_terrain_layer.to_local(world_point + pad))
	for ty: int in range(top_left.y, bottom_right.y + 1):
		for tx: int in range(top_left.x, bottom_right.x + 1):
			if _terrain_layer.get_cell_source_id(Vector2i(tx, ty)) != -1:
				return false
	return true


func _apply_fish_data() -> void:
	if fish_data == null:
		return

	if fish_data.texture != null:
		fish_sprite.texture = fish_data.texture

	_base_scale = Vector2(
		maxf(0.4, absf(fish_data.body_scale.x)),
		maxf(0.4, absf(fish_data.body_scale.y))
	)
	_body_offset = fish_data.body_offset
	_weak_spot_offset = fish_data.weak_spot_offset
	_physics_half_size = (fish_data.physics_size * _base_scale) * 0.5

	_set_rect_shape_size(physics_collision, fish_data.physics_size * _base_scale)
	_set_rect_shape_size(body_shape_node, fish_data.body_size * _base_scale)
	_set_rect_shape_size(weak_spot_shape_node, fish_data.weak_spot_size * _base_scale)

	var sprite_half_h: float = 12.0
	if fish_sprite.texture != null:
		sprite_half_h = fish_sprite.texture.get_size().y * 0.5 * _base_scale.y
	alert_label.offset_top = -(sprite_half_h + 12.0)
	alert_label.offset_bottom = -sprite_half_h

	_update_facing_transform()


func _set_rect_shape_size(collision_node: CollisionShape2D, new_size: Vector2) -> void:
	if collision_node == null:
		return
	var rect_shape: RectangleShape2D
	if collision_node.shape is RectangleShape2D:
		rect_shape = collision_node.shape.duplicate() as RectangleShape2D
	else:
		rect_shape = RectangleShape2D.new()
	rect_shape.size = Vector2(maxf(4.0, new_size.x), maxf(4.0, new_size.y))
	collision_node.shape = rect_shape


func set_facing(dir: int) -> void:
	var clamped_dir: int = -1 if dir < 0 else 1
	if facing_dir == clamped_dir:
		return
	facing_dir = clamped_dir
	_update_facing_transform()


func _update_facing_transform() -> void:
	if visual_root != null:
		visual_root.scale = _base_scale
	if fish_sprite != null:
		fish_sprite.flip_h = facing_dir < 0
	if body_area != null:
		body_area.position = Vector2(
			_body_offset.x * _base_scale.x * float(facing_dir),
			_body_offset.y * _base_scale.y
		)
	if weak_spot_area != null:
		weak_spot_area.position = Vector2(
			_weak_spot_offset.x * _base_scale.x * float(facing_dir),
			_weak_spot_offset.y * _base_scale.y
		)


func get_hit_zone_global_position(hit_weak_spot: bool) -> Vector2:
	if hit_weak_spot and weak_spot_area != null:
		return weak_spot_area.global_position
	if body_area != null:
		return body_area.global_position
	return global_position


func _update_flash(delta: float) -> void:
	if _flash_timer > 0.0:
		_flash_timer -= delta
		if _flash_timer <= 0.0 and state != GameEnums.FishState.HOOKED:
			visual_root.modulate = Color.WHITE
