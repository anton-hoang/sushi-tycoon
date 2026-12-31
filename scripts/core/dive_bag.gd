class_name DiveBag
extends Node

signal bag_changed(catches: Array[CatchRecord])

var _catches: Array[CatchRecord] = []


func add_catch(record: CatchRecord) -> void:
	if record == null:
		return
	_catches.append(record)
	bag_changed.emit(_catches)


func clear_bag() -> int:
	var lost_count: int = _catches.size()
	_catches.clear()
	bag_changed.emit(_catches)
	return lost_count


func get_catches() -> Array[CatchRecord]:
	return _catches


func get_count() -> int:
	return _catches.size()


func get_grade_counts() -> Dictionary:
	var counts: Dictionary = {
		GameEnums.CatchGrade.A: 0,
		GameEnums.CatchGrade.B: 0,
		GameEnums.CatchGrade.C: 0,
	}
	for record: CatchRecord in _catches:
		if counts.has(record.grade):
			counts[record.grade] = int(counts[record.grade]) + 1
	return counts
