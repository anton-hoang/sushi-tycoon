class_name CatchRecord
extends Resource

@export var fish_data: FishData
@export var grade: GameEnums.CatchGrade = GameEnums.CatchGrade.C
@export var hit_weak_spot: bool = false
@export var struggle_time: float = 0.0


static func calculate_grade(
	p_fish_data: FishData,
	p_hit_weak_spot: bool,
	p_struggle_time: float,
	p_danger_zone_time: float
) -> GameEnums.CatchGrade:
	var max_a_time: float = p_fish_data.grade_a_max_time if p_fish_data != null else 4.5
	var max_a_danger: float = p_fish_data.grade_a_max_danger_time if p_fish_data != null else 1.2
	var max_b_time: float = p_fish_data.grade_b_max_time if p_fish_data != null else 8.5

	if p_hit_weak_spot and p_struggle_time <= max_a_time and p_danger_zone_time <= max_a_danger:
		return GameEnums.CatchGrade.A
	if p_struggle_time <= max_b_time:
		return GameEnums.CatchGrade.B
	return GameEnums.CatchGrade.C


static func create(
	p_fish_data: FishData,
	p_grade: GameEnums.CatchGrade,
	p_hit_weak_spot: bool,
	p_struggle_time: float
) -> CatchRecord:
	var record := CatchRecord.new()
	record.fish_data = p_fish_data
	record.grade = p_grade
	record.hit_weak_spot = p_hit_weak_spot
	record.struggle_time = p_struggle_time
	return record


func get_display_name() -> String:
	if fish_data != null:
		return fish_data.display_name
	return "Cá chưa rõ"


func get_summary_text() -> String:
	var grade_text: String = GameEnums.grade_to_string(grade)
	var spot_text: String = "Điểm yếu" if hit_weak_spot else "Thân"
	return "%s - Hạng %s (%s, %.1fs)" % [get_display_name(), grade_text, spot_text, struggle_time]


func get_bag_row_text(index: int) -> String:
	var grade_text: String = GameEnums.grade_to_string(grade)
	return "%d. [%s] %s (%.1fs)" % [index, grade_text, get_display_name(), struggle_time]
