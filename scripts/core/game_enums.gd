class_name GameEnums
extends RefCounted

enum CatchGrade {
	A,
	B,
	C,
}

enum HarpoonState {
	IDLE,
	FLYING,
	REELING,
	RETURNING,
}

enum FishState {
	PATROL,
	FLEE,
	HOOKED,
}

enum TimeOfDay {
	MORNING,
	AFTERNOON,
	EVENING,
}

enum StorageMode {
	SELL_NOW,
	ICED,
	AGING,
}

enum FreshnessState {
	FRESH,
	ICED_OK,
	AGING_IN_PROGRESS,
	AGED_PERFECT,
	SPOILED,
}


static func grade_to_string(grade: CatchGrade) -> String:
	match grade:
		CatchGrade.A:
			return "A"
		CatchGrade.B:
			return "B"
		CatchGrade.C:
			return "C"
	return "?"


static func grade_to_color(grade: CatchGrade) -> Color:
	match grade:
		CatchGrade.A:
			return Color(1.0, 0.84, 0.25, 1.0)
		CatchGrade.B:
			return Color(0.42, 0.85, 0.98, 1.0)
		CatchGrade.C:
			return Color(0.82, 0.62, 0.48, 1.0)
	return Color.WHITE


static func time_of_day_to_string(period: TimeOfDay) -> String:
	match period:
		TimeOfDay.MORNING:
			return "Sáng"
		TimeOfDay.AFTERNOON:
			return "Chiều"
		TimeOfDay.EVENING:
			return "Tối"
	return ""


static func storage_mode_to_string(mode: StorageMode) -> String:
	match mode:
		StorageMode.SELL_NOW:
			return "Bán ngay"
		StorageMode.ICED:
			return "Ướp đá"
		StorageMode.AGING:
			return "Ủ chín"
	return ""


static func freshness_to_string(state: FreshnessState) -> String:
	match state:
		FreshnessState.FRESH:
			return "Tươi"
		FreshnessState.ICED_OK:
			return "Ướp đá"
		FreshnessState.AGING_IN_PROGRESS:
			return "Đang ủ"
		FreshnessState.AGED_PERFECT:
			return "Ủ chín hoàn hảo"
		FreshnessState.SPOILED:
			return "Đã hỏng"
	return ""


static func freshness_to_color(state: FreshnessState) -> Color:
	match state:
		FreshnessState.FRESH:
			return Color(0.56, 0.94, 0.72, 1.0)
		FreshnessState.ICED_OK:
			return Color(0.56, 0.88, 1.0, 1.0)
		FreshnessState.AGING_IN_PROGRESS:
			return Color(0.95, 0.76, 0.45, 1.0)
		FreshnessState.AGED_PERFECT:
			return Color(1.0, 0.86, 0.28, 1.0)
		FreshnessState.SPOILED:
			return Color(0.92, 0.34, 0.32, 1.0)
	return Color.WHITE
