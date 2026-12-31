class_name DishData
extends Resource

@export var id: StringName = &""
@export var display_name: String = "Sushi mới"
@export var required_fish: FishData
@export var fish_amount: int = 1
@export var prep_time: float = 2.0
@export var price_bonus: int = 10
@export var icon: Texture2D


func get_base_dish_price() -> int:
	var fish_price: int = required_fish.base_price if required_fish != null else 20
	return fish_price + price_bonus
