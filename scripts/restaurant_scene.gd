class_name RestaurantScene
extends Node2D

enum StallPhase {
	PREP,
	OPEN,
	CLOSING,
	SUMMARY,
}

@export_file("*.tscn") var boat_hub_scene_path: String = "res://scenes/main/boat_hub_scene.tscn"

@export_group("Cấu hình Quán Sushi")
@export var service_duration_seconds: float = 60.0
@export var first_customer_delay: float = 0.8
@export var spawn_interval_min: float = 2.4
@export var spawn_interval_max: float = 4.6
@export var stop_spawning_before_end: float = 5.0
@export_range(0.0, 1.0, 0.05) var favorite_order_chance: float = 0.7
@export var seat_serve_x: PackedFloat32Array = PackedFloat32Array([100.0, 136.0, 198.0])

var phase: StallPhase = StallPhase.PREP
var remaining_service_time: float = 60.0
var night_revenue: int = 0
var dishes_served: int = 0
var customers_lost: int = 0
var aged_dishes_served: int = 0

var _spawn_timer: float = 0.0
var _seats: Array[CustomerSeat] = []
var _order_queue: Array[int] = []
var _active_stock_by_seat: Dictionary = {}

@onready var chef: SushiChef = $Chef
@onready var seat_1: CustomerSeat = $SeatsContainer/CustomerSeat1
@onready var seat_2: CustomerSeat = $SeatsContainer/CustomerSeat2
@onready var seat_3: CustomerSeat = $SeatsContainer/CustomerSeat3
@onready var hud: RestaurantHUD = $UILayer/RestaurantHUD


func _ready() -> void:
	_seats = [seat_1, seat_2, seat_3]
	for i: int in range(_seats.size()):
		_seats[i].seat_index = i
		_seats[i].reset_seat()
		_seats[i].seat_clicked.connect(_on_seat_selected)
		_seats[i].customer_timed_out.connect(_on_customer_timed_out)
		_seats[i].seat_freed.connect(_on_seat_freed)

	remaining_service_time = service_duration_seconds
	hud.update_timer(remaining_service_time)

	hud.open_stall_pressed.connect(_on_open_stall_pressed)
	hud.close_stall_pressed.connect(_on_close_stall_pressed)
	hud.back_to_boat_pressed.connect(_on_back_to_boat_pressed)
	hud.skip_night_pressed.connect(_on_skip_night_pressed)
	hud.next_day_pressed.connect(_on_next_day_pressed)
	chef.prep_started.connect(_on_chef_prep_started)
	chef.order_delivered.connect(_on_chef_order_delivered)


func _process(delta: float) -> void:
	if phase == StallPhase.OPEN:
		remaining_service_time = maxf(0.0, remaining_service_time - delta)
		hud.update_timer(remaining_service_time)

		if remaining_service_time <= 0.0:
			_begin_closing_stall("Hết giờ mở quán! Đang hoàn tất đơn cuối...")
			return

		if remaining_service_time > stop_spawning_before_end:
			_spawn_timer -= delta
			if _spawn_timer <= 0.0:
				_try_spawn_customer()
				_spawn_timer = randf_range(spawn_interval_min, spawn_interval_max)

		# Tự động đóng quán nếu đã bán sạch kho và mọi khách đều xong
		if GameState.get_total_sellable_count() == 0 and not chef.is_busy() and _are_all_seats_empty():
			_finish_night_service("Bán sạch kho tối nay!")
	elif phase == StallPhase.CLOSING:
		if not chef.is_busy() and _are_all_seats_empty():
			_finish_night_service("Hết giờ phục vụ!")


func _unhandled_input(event: InputEvent) -> void:
	if phase != StallPhase.OPEN or hud.is_storage_open():
		return

	if event.is_action_pressed("seat_1"):
		_on_seat_selected(0)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("seat_2"):
		_on_seat_selected(1)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("seat_3"):
		_on_seat_selected(2)
		get_viewport().set_input_as_handled()


func _on_open_stall_pressed() -> void:
	var available: Array[DishData] = GameState.get_available_dishes()
	if available.is_empty():
		hud.show_banner(
			"Chưa có cá ở chế độ 'Bán'! Mở [Kho cá] chọn 'Bán' trước.",
			Color(1.0, 0.64, 0.42, 1.0)
		)
		return

	phase = StallPhase.OPEN
	remaining_service_time = service_duration_seconds
	night_revenue = 0
	dishes_served = 0
	customers_lost = 0
	aged_dishes_served = 0
	_order_queue.clear()
	_active_stock_by_seat.clear()
	_spawn_timer = first_customer_delay

	chef.reset_to_home()
	for seat: CustomerSeat in _seats:
		seat.reset_seat()

	hud.update_timer(remaining_service_time)
	hud.set_service_open(true)
	hud.update_service_stats(0, 0, 0)
	hud.show_banner(
		"Quán mở cửa! Click bong bóng món hoặc bấm [1][2][3] để phục vụ.",
		Color(0.58, 0.96, 0.68, 1.0)
	)


func _on_close_stall_pressed() -> void:
	if phase != StallPhase.OPEN and phase != StallPhase.CLOSING:
		return
	_finish_night_service("Đóng quán sớm!")


func _on_skip_night_pressed() -> void:
	if phase != StallPhase.PREP:
		return
	night_revenue = 0
	dishes_served = 0
	customers_lost = 0
	aged_dishes_served = 0
	_finish_night_service("Nghỉ bán tối nay — bảo quản cá qua đêm.")


func _on_next_day_pressed() -> void:
	if phase != StallPhase.SUMMARY:
		return
	var report: Dictionary = GameState.advance_time_period()
	GameState.pending_hub_notice = _build_morning_notice(report)
	get_tree().change_scene_to_file(boat_hub_scene_path)


func _on_back_to_boat_pressed() -> void:
	get_tree().change_scene_to_file(boat_hub_scene_path)


func _try_spawn_customer() -> void:
	var available_dishes: Array[DishData] = GameState.get_available_dishes()
	if available_dishes.is_empty():
		return
	if GameState.all_customers.is_empty():
		return

	# Chỉ đón thêm khách nếu số cá còn bán nhiều hơn số khách đang chờ đơn
	if GameState.get_total_sellable_count() <= _count_unstarted_customers():
		return

	var empty_indices: Array[int] = []
	for i: int in range(_seats.size()):
		if _seats[i].is_empty():
			empty_indices.append(i)
	if empty_indices.is_empty():
		return

	var chosen_seat_index: int = empty_indices[randi() % empty_indices.size()]
	var customer: CustomerData = _pick_customer()
	var dish: DishData = _pick_dish_for_customer(customer, available_dishes)
	if customer == null or dish == null:
		return

	_seats[chosen_seat_index].seat_customer(customer, dish)


func _pick_customer() -> CustomerData:
	var active_ids: Array[StringName] = []
	for seat: CustomerSeat in _seats:
		if not seat.is_empty() and seat.customer_data != null:
			active_ids.append(seat.customer_data.id)

	var distinct_pool: Array[CustomerData] = []
	for cust: CustomerData in GameState.all_customers:
		if cust != null and not active_ids.has(cust.id):
			distinct_pool.append(cust)

	if not distinct_pool.is_empty():
		return distinct_pool[randi() % distinct_pool.size()]
	return GameState.all_customers[randi() % GameState.all_customers.size()]


func _pick_dish_for_customer(customer: CustomerData, available_dishes: Array[DishData]) -> DishData:
	if available_dishes.is_empty():
		return null
	if customer != null and randf() <= favorite_order_chance:
		var fav_dishes: Array[DishData] = []
		for dish: DishData in available_dishes:
			if customer.likes_fish(dish.required_fish):
				fav_dishes.append(dish)
		if not fav_dishes.is_empty():
			return fav_dishes[randi() % fav_dishes.size()]
	return available_dishes[randi() % available_dishes.size()]


func _on_seat_selected(seat_index: int) -> void:
	if phase != StallPhase.OPEN or hud.is_storage_open():
		return
	if seat_index < 0 or seat_index >= _seats.size():
		return

	var seat: CustomerSeat = _seats[seat_index]
	if not seat.is_waiting_for_click():
		return

	if chef.is_busy():
		if not _order_queue.has(seat_index):
			_order_queue.append(seat_index)
			seat.mark_queued()
		return

	_dispatch_chef_to_seat(seat_index)


func _dispatch_chef_to_seat(seat_index: int) -> void:
	if seat_index < 0 or seat_index >= _seats.size():
		return
	var seat: CustomerSeat = _seats[seat_index]
	if seat.state != CustomerSeat.SeatState.WAITING_ORDER and seat.state != CustomerSeat.SeatState.QUEUED:
		_process_next_queued_order()
		return

	var dish: DishData = seat.ordered_dish
	var stock_item: FishStockItem = GameState.consume_best_stock_for_dish(dish)
	if stock_item == null:
		seat.unqueue_to_waiting()
		_reconcile_waiting_seats_with_stock()
		hud.show_banner(
			"Hết nguyên liệu món %s!" % (dish.display_name if dish != null else ""),
			Color(1.0, 0.56, 0.44, 1.0)
		)
		_process_next_queued_order()
		return

	_active_stock_by_seat[seat_index] = stock_item
	seat.mark_being_served()

	var serve_x: float = seat_serve_x[seat_index] if seat_index < seat_serve_x.size() else 150.0
	chef.start_order(seat_index, dish, serve_x)
	_reconcile_waiting_seats_with_stock()


func _process_next_queued_order() -> void:
	if chef.is_busy():
		return
	while not _order_queue.is_empty():
		var next_seat_index: int = _order_queue.pop_front()
		if next_seat_index < 0 or next_seat_index >= _seats.size():
			continue
		var seat: CustomerSeat = _seats[next_seat_index]
		if seat.state == CustomerSeat.SeatState.QUEUED:
			_dispatch_chef_to_seat(next_seat_index)
			return


func _reconcile_waiting_seats_with_stock() -> void:
	var available: Array[DishData] = GameState.get_available_dishes()
	for i: int in range(_seats.size()):
		var seat: CustomerSeat = _seats[i]
		if (
			seat.state != CustomerSeat.SeatState.ENTERING
			and seat.state != CustomerSeat.SeatState.WAITING_ORDER
			and seat.state != CustomerSeat.SeatState.QUEUED
		):
			continue
		if seat.ordered_dish != null and GameState.get_sellable_count_for_dish(seat.ordered_dish) > 0:
			continue

		if available.is_empty():
			_order_queue.erase(i)
			seat.dismiss_politely("Hết cá bán!")
		else:
			var alt_dish: DishData = _pick_dish_for_customer(seat.customer_data, available)
			if alt_dish != null:
				seat.switch_ordered_dish(alt_dish)


func _on_chef_prep_started(seat_index: int, dish: DishData) -> void:
	var stock_item: FishStockItem = _active_stock_by_seat.get(seat_index, null) as FishStockItem
	var quality_str: String = ""
	if stock_item != null:
		if stock_item.is_aged_perfect:
			quality_str = " (Ủ chín!)"
		else:
			quality_str = " (Hạng %s)" % GameEnums.grade_to_string(stock_item.grade)
	var dish_name: String = dish.display_name if dish != null else "Sushi"
	hud.show_banner(
		"Đang làm %s%s cho Ghế %d..." % [dish_name, quality_str, seat_index + 1],
		Color(1.0, 0.9, 0.52, 1.0)
	)


func _on_chef_order_delivered(seat_index: int, dish: DishData) -> void:
	var stock_item: FishStockItem = _active_stock_by_seat.get(seat_index, null) as FishStockItem
	_active_stock_by_seat.erase(seat_index)

	if seat_index >= 0 and seat_index < _seats.size() and dish != null and stock_item != null:
		var seat: CustomerSeat = _seats[seat_index]
		var earned: int = GameState.calculate_dish_price(dish, stock_item, seat.customer_data)
		GameState.add_gold(earned)

		night_revenue += earned
		dishes_served += 1
		if stock_item.is_aged_perfect:
			aged_dishes_served += 1

		var tags: PackedStringArray = PackedStringArray()
		if stock_item.is_aged_perfect:
			tags.append("Ủ chín!")
		elif stock_item.grade == GameEnums.CatchGrade.A:
			tags.append("Hạng A!")
		if seat.customer_data != null and seat.customer_data.likes_fish(stock_item.fish_data):
			tags.append("★")
		var bonus_tag: String = " ".join(tags)

		seat.serve_dish(dish, earned, bonus_tag)
		hud.update_service_stats(dishes_served, customers_lost, night_revenue)

	if phase == StallPhase.OPEN:
		_process_next_queued_order()


func _on_customer_timed_out(seat_index: int, customer: CustomerData) -> void:
	_order_queue.erase(seat_index)
	customers_lost += 1
	hud.update_service_stats(dishes_served, customers_lost, night_revenue)
	var cname: String = customer.display_name if customer != null else "Khách"
	hud.show_banner("%s bỏ về vì chờ lâu!" % cname, Color(1.0, 0.46, 0.42, 1.0))


func _on_seat_freed(_seat_index: int) -> void:
	if phase == StallPhase.OPEN:
		if GameState.get_total_sellable_count() == 0 and not chef.is_busy() and _are_all_seats_empty():
			_finish_night_service("Bán sạch kho tối nay!")
	elif phase == StallPhase.CLOSING:
		if not chef.is_busy() and _are_all_seats_empty():
			_finish_night_service("Hết giờ phục vụ!")


func _begin_closing_stall(reason: String) -> void:
	phase = StallPhase.CLOSING
	_order_queue.clear()
	for seat: CustomerSeat in _seats:
		if seat.state == CustomerSeat.SeatState.WAITING_ORDER or seat.state == CustomerSeat.SeatState.QUEUED or seat.state == CustomerSeat.SeatState.ENTERING:
			seat.dismiss_politely("Quán đóng cửa!")
	hud.show_banner(reason, Color(1.0, 0.82, 0.45, 1.0))
	if not chef.is_busy() and _are_all_seats_empty():
		_finish_night_service("Hết giờ phục vụ!")


func _finish_night_service(reason: String) -> void:
	# Hoàn trả cá đang nấu dở về kho nếu người chơi bấm đóng quán sớm giữa chừng
	var refunded: bool = false
	for key in _active_stock_by_seat.keys():
		var item: FishStockItem = _active_stock_by_seat[key] as FishStockItem
		if item != null:
			GameState.storage_items.append(item)
			refunded = true
	_active_stock_by_seat.clear()
	if refunded:
		GameState.storage_changed.emit()
		GameState.state_changed.emit()

	phase = StallPhase.SUMMARY
	_order_queue.clear()
	chef.reset_to_home()
	for seat: CustomerSeat in _seats:
		seat.reset_seat()

	hud.refresh_from_state()
	hud.show_night_summary(
		reason,
		dishes_served,
		aged_dishes_served,
		customers_lost,
		night_revenue
	)


func _build_morning_notice(report: Dictionary) -> String:
	var aged_list: Array = report.get("newly_aged", [])
	var spoiled_list: Array = report.get("spoiled", [])
	var kept_iced: int = int(report.get("kept_iced", 0))
	var still_aging: int = int(report.get("still_aging", 0))

	var parts: PackedStringArray = PackedStringArray()
	if not aged_list.is_empty():
		parts.append("Ủ chín xong: %s!" % ", ".join(PackedStringArray(aged_list)))
	if kept_iced > 0:
		parts.append("Giữ đá: %d" % kept_iced)
	if still_aging > 0:
		parts.append("Đang ủ: %d" % still_aging)
	if not spoiled_list.is_empty():
		parts.append("Hỏng qua đêm: %d" % spoiled_list.size())

	if parts.is_empty():
		return "Chào buổi sáng Ngày %d! Biển êm, sẵn sàng ra khơi." % GameState.current_day
	return "Sáng Ngày %d: %s" % [GameState.current_day, " • ".join(parts)]


func _count_unstarted_customers() -> int:
	var count: int = 0
	for seat: CustomerSeat in _seats:
		if (
			seat.state == CustomerSeat.SeatState.ENTERING
			or seat.state == CustomerSeat.SeatState.WAITING_ORDER
			or seat.state == CustomerSeat.SeatState.QUEUED
		):
			count += 1
	return count


func _are_all_seats_empty() -> bool:
	for seat: CustomerSeat in _seats:
		if not seat.is_empty():
			return false
	return true
