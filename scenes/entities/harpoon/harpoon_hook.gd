class_name HarpoonHook
extends Area2D

signal hit_world()
signal hit_areas(areas: Array[Area2D])
signal max_range_reached()

var _direction: Vector2 = Vector2.RIGHT
var _speed: float = 240.0
var _max_range: float = 115.0
var _traveled_distance: float = 0.0
var _is_flying: bool = false


func launch(start_position: Vector2, direction: Vector2, speed: float, max_range: float) -> void:
	global_position = start_position
	_direction = direction.normalized()
	if _direction == Vector2.ZERO:
		_direction = Vector2.RIGHT
	rotation = _direction.angle()
	_speed = speed
	_max_range = max_range
	_traveled_distance = 0.0
	_is_flying = true
	monitoring = true


func stop_flying() -> void:
	_is_flying = false
	monitoring = false


func is_flying() -> bool:
	return _is_flying


func _physics_process(delta: float) -> void:
	if not _is_flying:
		return

	var overlapping_areas: Array[Area2D] = get_overlapping_areas()
	if not overlapping_areas.is_empty():
		_is_flying = false
		monitoring = false
		hit_areas.emit(overlapping_areas)
		return

	var step: Vector2 = _direction * _speed * delta
	var next_position: Vector2 = global_position + step

	var query := PhysicsRayQueryParameters2D.create(global_position, next_position, 1)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var wall_hit: Dictionary = get_world_2d().direct_space_state.intersect_ray(query)
	if not wall_hit.is_empty():
		global_position = wall_hit["position"] as Vector2
		_is_flying = false
		monitoring = false
		hit_world.emit()
		return

	global_position = next_position
	_traveled_distance += step.length()
	if _traveled_distance >= _max_range:
		_is_flying = false
		monitoring = false
		max_range_reached.emit()
