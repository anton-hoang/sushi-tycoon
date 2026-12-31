class_name DiveScene
extends Node2D

@export var dive_bounds: Rect2 = Rect2(0.0, 24.0, 640.0, 696.0)
@export var fish_species: Array[FishData] = []
@export var fish_scene: PackedScene
@export_file("*.tscn") var boat_hub_scene_path: String = "res://scenes/main/boat_hub_scene.tscn"

@export_group("Spawn cá")
@export var fish_spawn_count: int = 10
@export var min_spawn_distance_from_diver: float = 95.0
@export var min_fish_spacing: float = 54.0
@export var spawn_clearance_padding: Vector2 = Vector2(12.0, 10.0)
@export var respawn_school_when_cleared: bool = true

var _is_near_boat: bool = false
var _max_depth_reached: float = 0.0

@onready var terrain_layer: TileMapLayer = $TerrainLayer
@onready var spawn_point: Marker2D = $SpawnPoint
@onready var boat_return_zone: Area2D = $Boat/BoatReturnZone
@onready var fish_container: Node2D = $FishContainer
@onready var diver: Diver = $Diver
@onready var dive_bag: DiveBag = $DiveBag
@onready var dive_hud: DiveHUD = $UILayer/DiveHUD


func _ready() -> void:
	var valid_count: int = 0
	for data: FishData in fish_species:
		if data != null:
			valid_count += 1
	print("[DiveScene] Đã nạp %d loài cá (FishData .tres)." % valid_count)

	diver.surface_y = dive_bounds.position.y
	diver.set_camera_limits(
		int(dive_bounds.position.x),
		0,
		int(dive_bounds.end.x),
		int(dive_bounds.end.y)
	)

	diver.oxygen_changed.connect(dive_hud.update_oxygen)
	diver.oxygen_depleted.connect(_on_diver_oxygen_depleted)
	diver.depth_changed.connect(_on_diver_depth_changed)

	var gun: HarpoonGun = diver.harpoon_gun
	gun.reeling_started.connect(_on_reeling_started)
	gun.tension_changed.connect(dive_hud.update_tension)
	gun.reeling_ended.connect(_on_reeling_ended)
	gun.line_snapped.connect(_on_line_snapped)
	gun.fish_caught.connect(_on_fish_caught)

	boat_return_zone.body_entered.connect(_on_boat_zone_body_entered)
	boat_return_zone.body_exited.connect(_on_boat_zone_body_exited)

	dive_bag.bag_changed.connect(_on_bag_changed)
	dive_hud.retry_requested.connect(_return_to_boat_hub)

	restart_dive()


func _unhandled_input(event: InputEvent) -> void:
	if not diver.is_active or not _is_near_boat:
		return
	if event.is_action_pressed("interact"):
		if diver.harpoon_gun.is_reeling():
			dive_hud.show_notice("Hãy kéo xong cá trước khi lên thuyền!", Color(1.0, 0.85, 0.35, 1.0), 1.4)
			return
		_complete_dive_safely()
		get_viewport().set_input_as_handled()


func restart_dive() -> void:
	_is_near_boat = false
	_max_depth_reached = 0.0
	dive_bag.clear_bag()
	dive_hud.hide_out_of_oxygen()
	dive_hud.hide_dive_success()
	dive_hud.hide_boat_prompt()
	dive_hud.hide_tension()
	dive_hud.hide_catch_popup()
	dive_hud.set_bag_panel_visible(false)
	diver.reset_diver(spawn_point.global_position)
	dive_hud.update_bag(dive_bag.get_catches())
	_spawn_fish_school()


func _complete_dive_safely() -> void:
	diver.stop_diving()
	_is_near_boat = false
	var kept_catches: Array[CatchRecord] = dive_bag.get_catches()
	var banked: int = GameState.bank_dive_catches(kept_catches)
	if banked > 0:
		GameState.pending_hub_notice = "Lên thuyền an toàn! Đã cất %d con cá vào kho." % banked
	else:
		GameState.pending_hub_notice = "Đã lên thuyền an toàn (chưa bắt cá nào)."
	GameState.advance_time_period()
	dive_hud.show_dive_success(kept_catches, _max_depth_reached)
	print(
		"[DiveScene] Lên thuyền an toàn! Giữ %d con cá (độ sâu tối đa %.1fm)."
		% [kept_catches.size(), _max_depth_reached]
	)


func _return_to_boat_hub() -> void:
	if not boat_hub_scene_path.is_empty():
		get_tree().change_scene_to_file(boat_hub_scene_path)
	else:
		restart_dive()


func _refresh_boat_prompt() -> void:
	if _is_near_boat and diver.is_active:
		dive_hud.show_boat_prompt(dive_bag.get_count(), diver.harpoon_gun.is_reeling())
	else:
		dive_hud.hide_boat_prompt()


func _spawn_fish_school() -> void:
	for child: Node in fish_container.get_children():
		child.queue_free()

	if fish_scene == null or fish_species.is_empty():
		push_warning("[DiveScene] Thiếu fish_scene hoặc danh sách fish_species để spawn cá.")
		return

	var total_min_y: float = dive_bounds.position.y + 64.0
	var total_max_y: float = dive_bounds.end.y - 68.0
	var band_count: int = maxi(1, fish_spawn_count)
	var band_height: float = (total_max_y - total_min_y) / float(band_count)
	var ppm: float = maxf(1.0, diver.pixels_per_meter)

	var placed_positions: Array[Vector2] = []

	for i: int in range(fish_spawn_count):
		var band_min_y: float = total_min_y + band_height * float(i)
		var band_max_y: float = minf(total_max_y, band_min_y + band_height + 24.0)
		var band_mid_y: float = (band_min_y + band_max_y) * 0.5
		var band_depth_m: float = maxf(0.0, (band_mid_y - dive_bounds.position.y) / ppm)

		var chosen_data: FishData = _pick_species_for_depth(band_depth_m)
		if chosen_data == null:
			continue

		var fish_half_size: Vector2 = (chosen_data.physics_size * chosen_data.body_scale.abs()) * 0.5
		var clearance_half: Vector2 = fish_half_size + spawn_clearance_padding
		var min_x: float = dive_bounds.position.x + clearance_half.x + 8.0
		var max_x: float = dive_bounds.end.x - clearance_half.x - 8.0

		var habitat_min_y: float = clampf(
			dive_bounds.position.y + chosen_data.min_depth_meters * ppm,
			total_min_y,
			total_max_y - 24.0
		)
		var habitat_max_y: float = clampf(
			dive_bounds.position.y + chosen_data.max_depth_meters * ppm,
			habitat_min_y + 24.0,
			total_max_y
		)

		var spawn_pos: Vector2 = _pick_open_water_spawn(
			min_x,
			max_x,
			clampf(band_min_y, habitat_min_y, habitat_max_y - 12.0),
			clampf(band_max_y, habitat_min_y + 12.0, habitat_max_y),
			habitat_min_y,
			habitat_max_y,
			clearance_half,
			placed_positions
		)
		if spawn_pos == Vector2.INF:
			push_warning("[DiveScene] Không tìm thấy vị trí trống cho %s." % chosen_data.display_name)
			continue

		var fish_instance: Node = fish_scene.instantiate()
		if not (fish_instance is Fish):
			fish_instance.queue_free()
			push_error("[DiveScene] fish_scene phải có root là Fish.")
			return

		var fish: Fish = fish_instance as Fish
		fish.position = spawn_pos
		fish_container.add_child(fish)
		fish.setup(chosen_data, dive_bounds, diver, terrain_layer, ppm)
		placed_positions.append(spawn_pos)


func _pick_species_for_depth(depth_meters: float) -> FishData:
	var candidates: Array[FishData] = []
	var total_weight: float = 0.0

	for data: FishData in fish_species:
		if data == null or data.spawn_weight <= 0.0:
			continue
		if depth_meters >= data.min_depth_meters and depth_meters <= data.max_depth_meters:
			candidates.append(data)
			total_weight += data.spawn_weight

	if not candidates.is_empty():
		var roll: float = randf() * total_weight
		var acc: float = 0.0
		for data: FishData in candidates:
			acc += data.spawn_weight
			if roll <= acc:
				return data
		return candidates[candidates.size() - 1]

	# Fallback: chọn loài có dải độ sâu gần nhất
	var closest: FishData = null
	var closest_dist: float = INF
	for data: FishData in fish_species:
		if data == null or data.spawn_weight <= 0.0:
			continue
		var d: float = 0.0
		if depth_meters < data.min_depth_meters:
			d = data.min_depth_meters - depth_meters
		elif depth_meters > data.max_depth_meters:
			d = depth_meters - data.max_depth_meters
		if d < closest_dist:
			closest_dist = d
			closest = data
	return closest


func _pick_open_water_spawn(
	min_x: float,
	max_x: float,
	band_min_y: float,
	band_max_y: float,
	fallback_min_y: float,
	fallback_max_y: float,
	clearance_half: Vector2,
	placed_positions: Array[Vector2]
) -> Vector2:
	for attempt: int in range(48):
		var y_lo: float = band_min_y if attempt < 24 else fallback_min_y
		var y_hi: float = band_max_y if attempt < 24 else fallback_max_y
		var candidate := Vector2(randf_range(min_x, max_x), randf_range(y_lo, y_hi))

		if candidate.distance_to(diver.global_position) < min_spawn_distance_from_diver:
			continue
		if not _is_open_water_for_fish(candidate, clearance_half):
			continue
		if attempt < 36 and not _is_far_from_other_fish(candidate, placed_positions):
			continue
		return candidate

	return Vector2.INF


func _is_open_water_for_fish(world_pos: Vector2, clearance_half: Vector2) -> bool:
	if terrain_layer == null or not is_instance_valid(terrain_layer):
		return true

	var top_left_cell: Vector2i = terrain_layer.local_to_map(
		terrain_layer.to_local(world_pos - clearance_half)
	)
	var bottom_right_cell: Vector2i = terrain_layer.local_to_map(
		terrain_layer.to_local(world_pos + clearance_half)
	)
	for ty: int in range(top_left_cell.y, bottom_right_cell.y + 1):
		for tx: int in range(top_left_cell.x, bottom_right_cell.x + 1):
			if terrain_layer.get_cell_source_id(Vector2i(tx, ty)) != -1:
				return false
	return true


func _is_far_from_other_fish(candidate: Vector2, placed_positions: Array[Vector2]) -> bool:
	for existing: Vector2 in placed_positions:
		if candidate.distance_to(existing) < min_fish_spacing:
			return false
	return true


func _on_diver_depth_changed(depth_meters: float) -> void:
	if depth_meters > _max_depth_reached:
		_max_depth_reached = depth_meters
	dive_hud.update_depth(depth_meters)


func _on_boat_zone_body_entered(body: Node2D) -> void:
	if body == diver:
		_is_near_boat = true
		_refresh_boat_prompt()


func _on_boat_zone_body_exited(body: Node2D) -> void:
	if body == diver:
		_is_near_boat = false
		_refresh_boat_prompt()


func _on_bag_changed(catches: Array[CatchRecord]) -> void:
	dive_hud.update_bag(catches)
	_refresh_boat_prompt()


func _on_reeling_started(fish: Fish, hit_weak_spot: bool) -> void:
	dive_hud.show_tension(diver.harpoon_gun.max_tension)
	_refresh_boat_prompt()
	var fish_name: String = fish.fish_data.display_name if fish != null and fish.fish_data != null else "Cá"
	if hit_weak_spot:
		dive_hud.show_notice("Trúng ĐIỂM YẾU! Kéo %s!" % fish_name, Color(1.0, 0.86, 0.28, 1.0), 1.4)
	else:
		dive_hud.show_notice("Đã móc thân %s - Cẩn thận căng dây!" % fish_name, Color(0.68, 0.9, 1.0, 1.0), 1.4)


func _on_reeling_ended() -> void:
	dive_hud.hide_tension()
	_refresh_boat_prompt()


func _on_line_snapped(fish: Fish) -> void:
	var fish_name: String = fish.fish_data.display_name if fish != null and fish.fish_data != null else "Cá"
	dive_hud.show_notice("ĐỨT DÂY! %s đã thoát!" % fish_name, Color(1.0, 0.34, 0.28, 1.0), 1.8)
	print("[Harpoon] Đứt dây - %s đã thoát" % fish_name)


func _on_fish_caught(
	fish_data: FishData,
	hit_weak_spot: bool,
	struggle_time: float,
	danger_zone_time: float
) -> void:
	var grade: GameEnums.CatchGrade = CatchRecord.calculate_grade(
		fish_data,
		hit_weak_spot,
		struggle_time,
		danger_zone_time
	)
	var record: CatchRecord = CatchRecord.create(fish_data, grade, hit_weak_spot, struggle_time)
	dive_bag.add_catch(record)
	dive_hud.show_catch_popup(record)
	print(
		"[Catch] %s (vùng đỏ: %.2fs)"
		% [record.get_summary_text(), danger_zone_time]
	)

	if respawn_school_when_cleared:
		_check_respawn_school.call_deferred()


func _check_respawn_school() -> void:
	if not diver.is_active:
		return
	var alive_fish: int = 0
	for child: Node in fish_container.get_children():
		if is_instance_valid(child) and not child.is_queued_for_deletion():
			alive_fish += 1
	if alive_fish == 0:
		_spawn_fish_school()


func _on_diver_oxygen_depleted() -> void:
	_is_near_boat = false
	var lost_count: int = dive_bag.clear_bag()
	if lost_count > 0:
		GameState.pending_hub_notice = "Hết oxy! Bạn đã đánh mất %d con cá của chuyến lặn vừa rồi." % lost_count
	else:
		GameState.pending_hub_notice = "Hết oxy! Bạn đã quay về thuyền an toàn."
	GameState.advance_time_period()
	diver.global_position = spawn_point.global_position
	dive_hud.show_out_of_oxygen(lost_count)
