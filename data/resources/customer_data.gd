class_name CustomerData
extends Resource

@export var id: StringName = &""
@export var display_name: String = "Khách mới"
@export var is_regular: bool = false
@export var favorite_fish_ids: Array[StringName] = []
@export var patience_seconds: float = 22.0
@export var tip_multiplier: float = 1.25
@export var accent_color: Color = Color(0.92, 0.72, 0.42, 1.0)
@export var texture: Texture2D


func likes_fish(fish_data: FishData) -> bool:
	if fish_data == null:
		return false
	return favorite_fish_ids.has(fish_data.id)
