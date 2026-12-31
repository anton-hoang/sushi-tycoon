class_name NightSummaryPanel
extends Control

signal manage_storage_pressed()
signal next_day_pressed()

@onready var title_label: Label = $Backdrop/CenterContainer/MainPanel/MarginContainer/VBoxContainer/TitleLabel
@onready var reason_label: Label = $Backdrop/CenterContainer/MainPanel/MarginContainer/VBoxContainer/ReasonLabel
@onready var served_label: Label = $Backdrop/CenterContainer/MainPanel/MarginContainer/VBoxContainer/StatsBox/MarginContainer/VBoxContainer/ServedLabel
@onready var lost_label: Label = $Backdrop/CenterContainer/MainPanel/MarginContainer/VBoxContainer/StatsBox/MarginContainer/VBoxContainer/LostLabel
@onready var revenue_label: Label = $Backdrop/CenterContainer/MainPanel/MarginContainer/VBoxContainer/StatsBox/MarginContainer/VBoxContainer/RevenueLabel
@onready var forecast_keep_label: Label = $Backdrop/CenterContainer/MainPanel/MarginContainer/VBoxContainer/ForecastBox/MarginContainer/VBoxContainer/ForecastKeepLabel
@onready var forecast_warn_label: Label = $Backdrop/CenterContainer/MainPanel/MarginContainer/VBoxContainer/ForecastBox/MarginContainer/VBoxContainer/ForecastWarnLabel
@onready var manage_storage_button: Button = $Backdrop/CenterContainer/MainPanel/MarginContainer/VBoxContainer/ButtonsRow/ManageStorageButton
@onready var next_day_button: Button = $Backdrop/CenterContainer/MainPanel/MarginContainer/VBoxContainer/ButtonsRow/NextDayButton


func _ready() -> void:
	manage_storage_button.pressed.connect(func() -> void: manage_storage_pressed.emit())
	next_day_button.pressed.connect(func() -> void: next_day_pressed.emit())
	GameState.storage_changed.connect(_on_storage_changed)
	visible = false


func _exit_tree() -> void:
	if GameState.storage_changed.is_connected(_on_storage_changed):
		GameState.storage_changed.disconnect(_on_storage_changed)


func show_summary(
	reason: String,
	dishes_served: int,
	aged_served: int,
	customers_lost: int,
	night_revenue: int
) -> void:
	title_label.text = "TỔNG KẾT ĐÊM — NGÀY %d" % GameState.current_day
	reason_label.text = reason

	if aged_served > 0:
		served_label.text = "Món đã phục vụ: %d món (gồm %d món Ủ chín!)" % [dishes_served, aged_served]
	else:
		served_label.text = "Món đã phục vụ: %d món" % dishes_served

	lost_label.text = "Khách bỏ về: %d khách" % customers_lost
	lost_label.add_theme_color_override(
		"font_color",
		Color(1.0, 0.5, 0.46, 1.0) if customers_lost > 0 else Color(0.68, 0.94, 0.74, 1.0)
	)

	revenue_label.text = "Doanh thu đêm: +%d G   •   Tổng tiền: %d G" % [night_revenue, GameState.gold]
	refresh_forecast()
	visible = true


func hide_summary() -> void:
	visible = false


func refresh_forecast() -> void:
	var forecast: Dictionary = GameState.get_overnight_forecast()
	var spoil_unsold: int = int(forecast["will_spoil_unsold"])
	var spoil_expired: int = int(forecast["will_spoil_expired"])
	var keep_iced: int = int(forecast["will_keep_iced"])
	var still_age: int = int(forecast["will_still_age"])
	var finish_aging: int = int(forecast["will_finish_aging"])
	var keep_aged: int = int(forecast["will_keep_aged"])

	var keep_parts: PackedStringArray = PackedStringArray()
	if keep_iced > 0:
		keep_parts.append("Giữ đá: %d" % keep_iced)
	if still_age > 0:
		keep_parts.append("Tiếp tục ủ: %d" % still_age)
	if finish_aging > 0:
		keep_parts.append("Sáng mai ủ chín: %d!" % finish_aging)
	if keep_aged > 0:
		keep_parts.append("Ủ chín giữ tiếp: %d" % keep_aged)

	if keep_parts.is_empty():
		forecast_keep_label.text = "Không có cá nào đang bảo quản qua đêm."
		forecast_keep_label.add_theme_color_override("font_color", Color(0.76, 0.82, 0.88, 1.0))
	else:
		forecast_keep_label.text = " • ".join(keep_parts)
		forecast_keep_label.add_theme_color_override(
			"font_color",
			Color(1.0, 0.9, 0.44, 1.0) if finish_aging > 0 else Color(0.74, 0.94, 1.0, 1.0)
		)

	var total_spoil: int = spoil_unsold + spoil_expired
	if total_spoil > 0:
		var warn_parts: PackedStringArray = PackedStringArray()
		if spoil_unsold > 0:
			warn_parts.append("%d cá 'Bán' chưa bán" % spoil_unsold)
		if spoil_expired > 0:
			warn_parts.append("%d cá hết hạn đá/ủ" % spoil_expired)
		forecast_warn_label.text = "Cảnh báo: %s sẽ HỎNG qua đêm! (Bấm Sắp xếp Kho cá)" % " + ".join(warn_parts)
		forecast_warn_label.add_theme_color_override("font_color", Color(1.0, 0.48, 0.44, 1.0))
	else:
		forecast_warn_label.text = "Kho cá an toàn qua đêm — không có cá nào bị hỏng."
		forecast_warn_label.add_theme_color_override("font_color", Color(0.62, 0.96, 0.7, 1.0))


func _on_storage_changed() -> void:
	if visible:
		refresh_forecast()
