class_name FishStockItem
extends Resource

@export var fish_data: FishData
@export var grade: GameEnums.CatchGrade = GameEnums.CatchGrade.B
@export var storage_mode: GameEnums.StorageMode = GameEnums.StorageMode.SELL_NOW
@export var days_stored: int = 0
@export var is_aged_perfect: bool = false
@export var is_spoiled: bool = false


static func from_catch_record(record: CatchRecord) -> FishStockItem:
	var item := FishStockItem.new()
	if record != null:
		item.fish_data = record.fish_data
		item.grade = record.grade
	item.storage_mode = GameEnums.StorageMode.SELL_NOW
	item.days_stored = 0
	item.is_aged_perfect = false
	item.is_spoiled = false
	return item


func get_display_name() -> String:
	if fish_data != null:
		return fish_data.display_name
	return "Cá chưa rõ"


func can_be_aged() -> bool:
	if fish_data == null or is_spoiled or is_aged_perfect:
		return false
	if not fish_data.supports_dry_aging or fish_data.optimal_age_days <= 0:
		return false
	return days_stored == 0 or storage_mode == GameEnums.StorageMode.AGING


func get_freshness_state() -> GameEnums.FreshnessState:
	if is_spoiled:
		return GameEnums.FreshnessState.SPOILED
	if is_aged_perfect:
		return GameEnums.FreshnessState.AGED_PERFECT
	match storage_mode:
		GameEnums.StorageMode.SELL_NOW:
			return GameEnums.FreshnessState.FRESH
		GameEnums.StorageMode.ICED:
			return GameEnums.FreshnessState.ICED_OK
		GameEnums.StorageMode.AGING:
			return GameEnums.FreshnessState.AGING_IN_PROGRESS
	return GameEnums.FreshnessState.FRESH


func is_ready_to_sell() -> bool:
	if is_spoiled or fish_data == null:
		return false
	return storage_mode == GameEnums.StorageMode.SELL_NOW or is_aged_perfect


func get_quality_priority() -> int:
	var aged_bonus: int = 100 if is_aged_perfect else 0
	var grade_score: int = 0
	match grade:
		GameEnums.CatchGrade.A:
			grade_score = 30
		GameEnums.CatchGrade.B:
			grade_score = 20
		GameEnums.CatchGrade.C:
			grade_score = 10
	return aged_bonus + grade_score


func get_status_label(max_ice_days: int = 2) -> String:
	if is_spoiled:
		return "Đã hỏng"
	if is_aged_perfect:
		return "Ủ chín hoàn hảo!"
	match storage_mode:
		GameEnums.StorageMode.SELL_NOW:
			return "Bán tối nay"
		GameEnums.StorageMode.ICED:
			var remaining: int = maxi(0, max_ice_days - days_stored)
			if remaining <= 0:
				return "Ướp đá (hạn cuối hôm nay!)"
			return "Ướp đá (còn %d ngày)" % remaining
		GameEnums.StorageMode.AGING:
			var target_days: int = fish_data.optimal_age_days if fish_data != null else 2
			return "Đang ủ (%d/%d ngày)" % [days_stored, target_days]
	return ""
