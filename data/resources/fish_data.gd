class_name FishData
extends Resource

@export var id: StringName = &""
@export var display_name: String = "Cá mới"

@export_group("Hiển thị")
@export var texture: Texture2D
@export var body_scale: Vector2 = Vector2.ONE

@export_group("Hitbox")
@export var physics_size: Vector2 = Vector2(54.0, 16.0)
@export var body_offset: Vector2 = Vector2(-7.0, 0.0)
@export var body_size: Vector2 = Vector2(40.0, 16.0)
@export var weak_spot_offset: Vector2 = Vector2(21.0, 1.0)
@export var weak_spot_size: Vector2 = Vector2(18.0, 14.0)

@export_group("Sinh thái & Tầng sâu")
@export var min_depth_meters: float = 0.0
@export var max_depth_meters: float = 55.0
@export var spawn_weight: float = 1.0

@export_group("Di chuyển")
@export var swim_speed: float = 34.0
@export var flee_speed: float = 78.0
@export var detect_radius: float = 68.0
@export var safe_radius: float = 115.0

@export_group("Giằng co & Súng móc")
@export var pull_strength: float = 36.0
@export var thrash_tension_rate: float = 42.0
@export var thrash_duration_min: float = 1.0
@export var thrash_duration_max: float = 1.8
@export var rest_duration_min: float = 0.9
@export var rest_duration_max: float = 1.6

@export_group("Chấm hạng")
@export var grade_a_max_time: float = 4.5
@export var grade_a_max_danger_time: float = 1.2
@export var grade_b_max_time: float = 8.5

@export_group("Nhà hàng & Ủ chín")
@export var base_price: int = 35
@export var supports_dry_aging: bool = false
@export var optimal_age_days: int = 2
