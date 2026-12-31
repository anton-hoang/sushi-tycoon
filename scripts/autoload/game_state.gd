extends Node

signal state_changed()
signal gold_changed(new_gold: int)
signal storage_changed()
signal time_changed(day: int, period: GameEnums.TimeOfDay)

const FISH_PATHS: Array = [
	"res://data/fish/ca_moi.tres",
	"res://data/fish/ca_nuc_xanh.tres",
	"res://data/fish/ca_hong.tres",
	"res://data/fish/ca_noc.tres",
	"res://data/fish/ca_mu.tres",
	"res://data/fish/ca_ngu_vay_xanh.tres",
]

const DISH_PATHS: Array = [
	"res://data/dishes/sushi_ca_moi.tres",
	"res://data/dishes/sushi_ca_nuc.tres",
	"res://data/dishes/sushi_ca_hong.tres",
	"res://data/dishes/sushi_ca_noc.tres",
	"res://data/dishes/sushi_ca_mu.tres",
	"res://data/dishes/sushi_ca_ngu.tres",
]

const CUSTOMER_PATHS: Array = [
	"res://data/customers/khach_ngu_dan.tres",
	"res://data/customers/khach_du_lich.tres",
	"res://data/customers/khach_sanh_an.tres",
]

@export_group("Kinh tế & Độ tươi")
@export var starting_gold: int = 0
@export var max_ice_days: int = 2
@export var aging_grace_days: int = 1
@export var aged_price_multiplier: float = 1.75
@export var grade_a_multiplier: float = 1.5
@export var grade_b_multiplier: float = 1.0
@export var grade_c_multiplier: float = 0.7

@export_group("Kiểm thử")
@export var log_self_test_on_start: bool = true

var current_day: int = 1
var current_period: GameEnums.TimeOfDay = GameEnums.TimeOfDay.MORNING
var gold: int = 0

var all_fishes: Array[FishData] = []
var all_dishes: Array[DishData] = []
var all_customers: Array[CustomerData] = []
var storage_items: Array[FishStockItem] = []

var last_overnight_report: Dictionary = {}
var pending_hub_notice: String = ""


func _ready() -> void:
	gold = starting_gold
	_load_catalogs()
	if log_self_test_on_start:
		_run_non_destructive_self_test()


func _load_catalogs() -> void:
	all_fishes.clear()
	for path_variant in FISH_PATHS:
		var res: Resource = load(String(path_variant))
		if res is FishData:
			all_fishes.append(res as FishData)

	all_dishes.clear()
	for path_variant in DISH_PATHS:
		var res: Resource = load(String(path_variant))
		if res is DishData:
			all_dishes.append(res as DishData)

	all_customers.clear()
	for path_variant in CUSTOMER_PATHS:
		var res: Resource = load(String(path_variant))
		if res is CustomerData:
			all_customers.append(res as CustomerData)

	print(
		"[GameState] Đã nạp dữ liệu .tres: %d cá, %d món sushi, %d khách hàng."
		% [all_fishes.size(), all_dishes.size(), all_customers.size()]
	)


func reset_new_game() -> void:
	current_day = 1
	current_period = GameEnums.TimeOfDay.MORNING
	gold = starting_gold
	storage_items.clear()
	last_overnight_report.clear()
	gold_changed.emit(gold)
	storage_changed.emit()
	time_changed.emit(current_day, current_period)
	state_changed.emit()


func bank_dive_catches(catches: Array[CatchRecord]) -> int:
	var added: int = 0
	for record: CatchRecord in catches:
		if record == null or record.fish_data == null:
			continue
		var stock_item: FishStockItem = FishStockItem.from_catch_record(record)
		storage_items.append(stock_item)
		added += 1
	if added > 0:
		storage_changed.emit()
		state_changed.emit()
	return added


func set_item_storage_mode(item: FishStockItem, new_mode: GameEnums.StorageMode) -> bool:
	if item == null or item.is_spoiled:
		return false
	if new_mode == GameEnums.StorageMode.AGING and not item.can_be_aged():
		return false
	if item.is_aged_perfect and new_mode != GameEnums.StorageMode.SELL_NOW:
		return false
	item.storage_mode = new_mode
	storage_changed.emit()
	state_changed.emit()
	return true


func add_gold(amount: int) -> void:
	gold = maxi(0, gold + amount)
	gold_changed.emit(gold)
	state_changed.emit()


func advance_time_period() -> Dictionary:
	var report: Dictionary = {}
	match current_period:
		GameEnums.TimeOfDay.MORNING:
			current_period = GameEnums.TimeOfDay.AFTERNOON
		GameEnums.TimeOfDay.AFTERNOON:
			current_period = GameEnums.TimeOfDay.EVENING
		GameEnums.TimeOfDay.EVENING:
			current_day += 1
			current_period = GameEnums.TimeOfDay.MORNING
			report = process_overnight_storage()
			last_overnight_report = report

	time_changed.emit(current_day, current_period)
	state_changed.emit()
	return report


func skip_to_evening() -> void:
	current_period = GameEnums.TimeOfDay.EVENING
	time_changed.emit(current_day, current_period)
	state_changed.emit()


func get_grade_multiplier(grade: GameEnums.CatchGrade) -> float:
	match grade:
		GameEnums.CatchGrade.A:
			return grade_a_multiplier
		GameEnums.CatchGrade.B:
			return grade_b_multiplier
		GameEnums.CatchGrade.C:
			return grade_c_multiplier
	return 1.0


func calculate_dish_price(
	dish: DishData,
	stock_item: FishStockItem,
	customer: CustomerData = null
) -> int:
	if dish == null or stock_item == null:
		return 0
	var base: float = float(dish.get_base_dish_price())
	var grade_mult: float = get_grade_multiplier(stock_item.grade)
	var freshness_mult: float = aged_price_multiplier if stock_item.is_aged_perfect else 1.0
	var tip_mult: float = 1.0
	if customer != null and customer.likes_fish(stock_item.fish_data):
		tip_mult = customer.tip_multiplier
	return int(roundf(base * grade_mult * freshness_mult * tip_mult))


func get_dish_for_fish(fish_data: FishData) -> DishData:
	if fish_data == null:
		return null
	for dish: DishData in all_dishes:
		if dish.required_fish != null and dish.required_fish.id == fish_data.id:
			return dish
	return null


func get_sellable_count_for_dish(dish: DishData) -> int:
	if dish == null or dish.required_fish == null:
		return 0
	var count: int = 0
	for item: FishStockItem in storage_items:
		if item.is_ready_to_sell() and item.fish_data.id == dish.required_fish.id:
			count += 1
	return count


func get_total_sellable_count() -> int:
	var count: int = 0
	for item: FishStockItem in storage_items:
		if item.is_ready_to_sell():
			count += 1
	return count


func get_storage_mode_counts() -> Dictionary:
	var sell_count: int = 0
	var iced_count: int = 0
	var aging_count: int = 0
	var aged_ready_count: int = 0
	for item: FishStockItem in storage_items:
		if item == null or item.is_spoiled:
			continue
		if item.is_aged_perfect:
			sell_count += 1
			aged_ready_count += 1
		else:
			match item.storage_mode:
				GameEnums.StorageMode.SELL_NOW:
					sell_count += 1
				GameEnums.StorageMode.ICED:
					iced_count += 1
				GameEnums.StorageMode.AGING:
					aging_count += 1
	return {
		"sell": sell_count,
		"iced": iced_count,
		"aging": aging_count,
		"aged_ready": aged_ready_count,
	}


func get_available_dishes() -> Array[DishData]:
	var available: Array[DishData] = []
	for dish: DishData in all_dishes:
		if get_sellable_count_for_dish(dish) >= maxi(1, dish.fish_amount):
			available.append(dish)
	return available


func consume_best_stock_for_dish(dish: DishData) -> FishStockItem:
	if dish == null or dish.required_fish == null:
		return null
	var best_index: int = -1
	var best_priority: int = -1
	for i: int in range(storage_items.size()):
		var item: FishStockItem = storage_items[i]
		if not item.is_ready_to_sell():
			continue
		if item.fish_data.id != dish.required_fish.id:
			continue
		var priority: int = item.get_quality_priority()
		if priority > best_priority:
			best_priority = priority
			best_index = i

	if best_index == -1:
		return null

	var consumed: FishStockItem = storage_items[best_index]
	storage_items.remove_at(best_index)
	storage_changed.emit()
	state_changed.emit()
	return consumed


func process_overnight_storage() -> Dictionary:
	return _advance_storage_list_one_night(storage_items)


func get_overnight_forecast() -> Dictionary:
	var will_spoil_unsold: int = 0
	var will_spoil_expired: int = 0
	var will_keep_iced: int = 0
	var will_still_age: int = 0
	var will_finish_aging: int = 0
	var will_keep_aged: int = 0

	for item: FishStockItem in storage_items:
		if item == null or item.fish_data == null or item.is_spoiled:
			continue
		if item.is_aged_perfect:
			var max_aged_day: int = item.fish_data.optimal_age_days + aging_grace_days
			if item.days_stored + 1 > max_aged_day:
				will_spoil_expired += 1
			else:
				will_keep_aged += 1
			continue
		match item.storage_mode:
			GameEnums.StorageMode.SELL_NOW:
				will_spoil_unsold += 1
			GameEnums.StorageMode.ICED:
				if item.days_stored + 1 > max_ice_days:
					will_spoil_expired += 1
				else:
					will_keep_iced += 1
			GameEnums.StorageMode.AGING:
				var target_days: int = maxi(1, item.fish_data.optimal_age_days)
				if item.days_stored + 1 >= target_days:
					will_finish_aging += 1
				else:
					will_still_age += 1

	return {
		"will_spoil_unsold": will_spoil_unsold,
		"will_spoil_expired": will_spoil_expired,
		"will_keep_iced": will_keep_iced,
		"will_still_age": will_still_age,
		"will_finish_aging": will_finish_aging,
		"will_keep_aged": will_keep_aged,
	}


func _advance_storage_list_one_night(items: Array[FishStockItem]) -> Dictionary:
	var newly_aged: Array[String] = []
	var spoiled_names: Array[String] = []
	var kept_iced: int = 0
	var still_aging: int = 0
	var surviving: Array[FishStockItem] = []

	for item: FishStockItem in items:
		if item == null or item.fish_data == null or item.is_spoiled:
			continue

		if item.is_aged_perfect:
			item.days_stored += 1
			var max_aged_day: int = item.fish_data.optimal_age_days + aging_grace_days
			if item.days_stored > max_aged_day:
				item.is_spoiled = true
				spoiled_names.append(item.get_display_name())
			else:
				surviving.append(item)
			continue

		match item.storage_mode:
			GameEnums.StorageMode.SELL_NOW:
				# Không bán và không bảo quản -> qua đêm bị hỏng
				item.is_spoiled = true
				spoiled_names.append(item.get_display_name())
			GameEnums.StorageMode.ICED:
				item.days_stored += 1
				if item.days_stored > max_ice_days:
					item.is_spoiled = true
					spoiled_names.append(item.get_display_name())
				else:
					kept_iced += 1
					surviving.append(item)
			GameEnums.StorageMode.AGING:
				item.days_stored += 1
				var target_days: int = maxi(1, item.fish_data.optimal_age_days)
				if item.days_stored >= target_days:
					item.is_aged_perfect = true
					item.storage_mode = GameEnums.StorageMode.SELL_NOW
					newly_aged.append(item.get_display_name())
					surviving.append(item)
				else:
					still_aging += 1
					surviving.append(item)

	items.assign(surviving)
	if is_same(items, storage_items):
		storage_changed.emit()
		state_changed.emit()

	return {
		"newly_aged": newly_aged,
		"spoiled": spoiled_names,
		"kept_iced": kept_iced,
		"still_aging": still_aging,
	}


func _run_non_destructive_self_test() -> void:
	var tuna: FishData = null
	var mackerel: FishData = null
	for fish: FishData in all_fishes:
		if fish.id == &"ca_ngu_vay_xanh":
			tuna = fish
		elif fish.id == &"ca_nuc_xanh":
			mackerel = fish
	if tuna == null or mackerel == null:
		return

	var mock_iced := FishStockItem.new()
	mock_iced.fish_data = mackerel
	mock_iced.grade = GameEnums.CatchGrade.B
	mock_iced.storage_mode = GameEnums.StorageMode.ICED

	var mock_aged := FishStockItem.new()
	mock_aged.fish_data = tuna
	mock_aged.grade = GameEnums.CatchGrade.A
	mock_aged.storage_mode = GameEnums.StorageMode.AGING

	var temp_list: Array[FishStockItem] = [mock_iced, mock_aged]
	var tuna_dish: DishData = get_dish_for_fish(tuna)
	var fresh_price: int = calculate_dish_price(tuna_dish, mock_aged)

	var r1: Dictionary = _advance_storage_list_one_night(temp_list)
	var r2: Dictionary = _advance_storage_list_one_night(temp_list)
	var r3: Dictionary = _advance_storage_list_one_night(temp_list)
	var aged_price: int = calculate_dish_price(tuna_dish, mock_aged)

	print(
		"[GameState SelfTest] Đêm1(đá=%d,ủ=%d) Đêm2(đá=%d,ủ=%d) Đêm3(hỏng=%s,chín=%s) | Giá Otoro Hạng A: Tươi=%dG -> Ủ chín=%dG"
		% [
			int(r1["kept_iced"]),
			int(r1["still_aging"]),
			int(r2["kept_iced"]),
			int(r2["still_aging"]),
			str(r3["spoiled"]),
			str(r3["newly_aged"]),
			fresh_price,
			aged_price,
		]
	)
