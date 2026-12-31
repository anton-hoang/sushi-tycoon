class_name DiveHUD
extends Control

signal retry_requested()

@export_group("Màu thanh Oxy")
@export var oxygen_color_high: Color = Color(0.25, 0.82, 0.96, 1.0)
@export var oxygen_color_mid: Color = Color(0.96, 0.78, 0.22, 1.0)
@export var oxygen_color_low: Color = Color(0.92, 0.26, 0.24, 1.0)

@export_group("Màu Độ sâu")
@export var mid_depth_meters: float = 18.0
@export var deep_depth_meters: float = 36.0
@export var depth_color_shallow: Color = Color(0.68, 0.96, 0.98, 1.0)
@export var depth_color_mid: Color = Color(0.48, 0.82, 1.0, 1.0)
@export var depth_color_deep: Color = Color(0.72, 0.68, 1.0, 1.0)

@export_group("Màu thanh Căng Dây")
@export var tension_color_safe: Color = Color(0.3, 0.84, 0.45, 1.0)
@export var tension_color_warn: Color = Color(0.98, 0.78, 0.2, 1.0)
@export var tension_color_danger: Color = Color(0.95, 0.26, 0.24, 1.0)

@export_group("Thông báo bắt cá")
@export var catch_popup_duration: float = 2.6

var _oxygen_fill_style: StyleBoxFlat
var _tension_fill_style: StyleBoxFlat
var _catch_popup_style: StyleBoxFlat
var _notice_timer: float = 0.0
var _catch_popup_timer: float = 0.0

@onready var oxygen_label: Label = $OxygenBox/OxygenLabel
@onready var oxygen_bar: ProgressBar = $OxygenBox/OxygenBar
@onready var depth_label: Label = $OxygenBox/DepthLabel
@onready var bag_summary_label: Label = $BagBox/BagSummaryLabel
@onready var bag_detail_panel: PanelContainer = $BagBox/BagDetailPanel
@onready var bag_items_list: VBoxContainer = $BagBox/BagDetailPanel/MarginContainer/VBoxContainer/ScrollContainer/BagItemsList
@onready var boat_prompt_panel: PanelContainer = $BoatPromptPanel
@onready var boat_prompt_label: Label = $BoatPromptPanel/MarginContainer/BoatPromptLabel
@onready var catch_popup_panel: PanelContainer = $CatchPopupPanel
@onready var catch_grade_label: Label = $CatchPopupPanel/MarginContainer/VBoxContainer/CatchGradeLabel
@onready var catch_detail_label: Label = $CatchPopupPanel/MarginContainer/VBoxContainer/CatchDetailLabel
@onready var tension_box: VBoxContainer = $TensionBox
@onready var tension_label: Label = $TensionBox/TensionLabel
@onready var tension_bar: ProgressBar = $TensionBox/TensionBar
@onready var notice_label: Label = $NoticeLabel
@onready var out_of_oxygen_overlay: ColorRect = $OutOfOxygenOverlay
@onready var out_of_oxygen_message: Label = $OutOfOxygenOverlay/CenterContainer/OutOfOxygenPanel/MarginContainer/VBoxContainer/MessageLabel
@onready var retry_button: Button = $OutOfOxygenOverlay/CenterContainer/OutOfOxygenPanel/MarginContainer/VBoxContainer/RetryButton
@onready var dive_success_overlay: ColorRect = $DiveSuccessOverlay
@onready var success_summary_label: Label = $DiveSuccessOverlay/CenterContainer/DiveSuccessPanel/MarginContainer/VBoxContainer/SummaryLabel
@onready var success_items_list: VBoxContainer = $DiveSuccessOverlay/CenterContainer/DiveSuccessPanel/MarginContainer/VBoxContainer/ScrollContainer/SuccessItemsList
@onready var continue_dive_button: Button = $DiveSuccessOverlay/CenterContainer/DiveSuccessPanel/MarginContainer/VBoxContainer/ContinueButton


func _ready() -> void:
	var base_oxygen_fill: StyleBox = oxygen_bar.get_theme_stylebox("fill")
	if base_oxygen_fill is StyleBoxFlat:
		_oxygen_fill_style = base_oxygen_fill.duplicate() as StyleBoxFlat
		oxygen_bar.add_theme_stylebox_override("fill", _oxygen_fill_style)

	var base_tension_fill: StyleBox = tension_bar.get_theme_stylebox("fill")
	if base_tension_fill is StyleBoxFlat:
		_tension_fill_style = base_tension_fill.duplicate() as StyleBoxFlat
		tension_bar.add_theme_stylebox_override("fill", _tension_fill_style)

	var base_popup_style: StyleBox = catch_popup_panel.get_theme_stylebox("panel")
	if base_popup_style is StyleBoxFlat:
		_catch_popup_style = base_popup_style.duplicate() as StyleBoxFlat
		catch_popup_panel.add_theme_stylebox_override("panel", _catch_popup_style)

	retry_button.pressed.connect(_on_retry_button_pressed)
	continue_dive_button.pressed.connect(_on_retry_button_pressed)
	out_of_oxygen_overlay.visible = false
	dive_success_overlay.visible = false
	boat_prompt_panel.visible = false
	tension_box.visible = false
	notice_label.visible = false
	catch_popup_panel.visible = false
	bag_detail_panel.visible = false


func _unhandled_input(event: InputEvent) -> void:
	if is_any_overlay_open():
		return
	if event.is_action_pressed("toggle_bag"):
		bag_detail_panel.visible = not bag_detail_panel.visible
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _notice_timer > 0.0:
		_notice_timer -= delta
		if _notice_timer <= 0.0:
			notice_label.visible = false

	if _catch_popup_timer > 0.0:
		_catch_popup_timer -= delta
		if _catch_popup_timer <= 0.0:
			catch_popup_panel.visible = false


func is_any_overlay_open() -> bool:
	return out_of_oxygen_overlay.visible or dive_success_overlay.visible


func update_oxygen(current: float, max_value: float) -> void:
	oxygen_bar.max_value = maxf(1.0, max_value)
	oxygen_bar.value = clampf(current, 0.0, oxygen_bar.max_value)
	oxygen_label.text = "OXY %d/%d" % [ceili(current), ceili(max_value)]

	if _oxygen_fill_style != null and max_value > 0.0:
		var ratio: float = current / max_value
		if ratio > 0.5:
			_oxygen_fill_style.bg_color = oxygen_color_high
		elif ratio > 0.25:
			_oxygen_fill_style.bg_color = oxygen_color_mid
		else:
			_oxygen_fill_style.bg_color = oxygen_color_low


func update_depth(depth_meters: float) -> void:
	depth_label.text = "SÂU %.1fm" % depth_meters
	if depth_meters >= deep_depth_meters:
		depth_label.add_theme_color_override("font_color", depth_color_deep)
	elif depth_meters >= mid_depth_meters:
		depth_label.add_theme_color_override("font_color", depth_color_mid)
	else:
		depth_label.add_theme_color_override("font_color", depth_color_shallow)


func show_boat_prompt(fish_count: int, is_reeling: bool = false) -> void:
	if is_any_overlay_open():
		boat_prompt_panel.visible = false
		return
	if is_reeling:
		boat_prompt_label.text = "Kéo xong cá để lên thuyền!"
	else:
		boat_prompt_label.text = "[E] Lên thuyền (Giữ %d cá)" % fish_count
	boat_prompt_panel.visible = true


func hide_boat_prompt() -> void:
	boat_prompt_panel.visible = false


func show_tension(max_value: float) -> void:
	tension_bar.max_value = maxf(1.0, max_value)
	tension_bar.value = 0.0
	tension_box.visible = true


func update_tension(current: float, max_value: float, is_fish_thrashing: bool) -> void:
	tension_bar.max_value = maxf(1.0, max_value)
	tension_bar.value = clampf(current, 0.0, tension_bar.max_value)
	tension_box.visible = true

	var ratio: float = current / maxf(1.0, max_value)
	if ratio >= 0.8:
		tension_label.text = "SẮP ĐỨT DÂY! (Thả chuột!)"
		tension_label.add_theme_color_override("font_color", tension_color_danger)
		if _tension_fill_style != null:
			_tension_fill_style.bg_color = tension_color_danger
	elif is_fish_thrashing:
		tension_label.text = "CÁ GIẰNG! (Thả chuột)"
		tension_label.add_theme_color_override("font_color", tension_color_warn)
		if _tension_fill_style != null:
			_tension_fill_style.bg_color = tension_color_warn if ratio >= 0.45 else tension_color_safe
	else:
		tension_label.text = "KÉO! (Giữ chuột trái)"
		tension_label.add_theme_color_override("font_color", Color(0.75, 0.96, 1.0, 1.0))
		if _tension_fill_style != null:
			_tension_fill_style.bg_color = tension_color_warn if ratio >= 0.55 else tension_color_safe


func hide_tension() -> void:
	tension_box.visible = false
	tension_bar.value = 0.0


func update_bag(catches: Array[CatchRecord]) -> void:
	var counts: Dictionary = _count_grades(catches)
	bag_summary_label.text = "Túi: %d (A:%d B:%d C:%d) [Tab]" % [
		catches.size(),
		counts[GameEnums.CatchGrade.A],
		counts[GameEnums.CatchGrade.B],
		counts[GameEnums.CatchGrade.C],
	]
	_populate_catch_list(bag_items_list, catches, "(Túi đang trống)")


func set_bag_panel_visible(visible_state: bool) -> void:
	bag_detail_panel.visible = visible_state


func _count_grades(catches: Array[CatchRecord]) -> Dictionary:
	var counts: Dictionary = {
		GameEnums.CatchGrade.A: 0,
		GameEnums.CatchGrade.B: 0,
		GameEnums.CatchGrade.C: 0,
	}
	for record: CatchRecord in catches:
		if counts.has(record.grade):
			counts[record.grade] = int(counts[record.grade]) + 1
	return counts


func _populate_catch_list(container: VBoxContainer, catches: Array[CatchRecord], empty_text: String) -> void:
	for child: Node in container.get_children():
		child.queue_free()

	if catches.is_empty():
		var empty_label := Label.new()
		empty_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		empty_label.add_theme_font_size_override("font_size", 7)
		empty_label.add_theme_color_override("font_color", Color(0.68, 0.78, 0.86, 1.0))
		empty_label.text = empty_text
		container.add_child(empty_label)
		return

	for i: int in range(catches.size() - 1, -1, -1):
		var record: CatchRecord = catches[i]
		var row_label := Label.new()
		row_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row_label.add_theme_font_size_override("font_size", 7)
		row_label.add_theme_color_override("font_color", GameEnums.grade_to_color(record.grade))
		row_label.text = record.get_bag_row_text(i + 1)
		container.add_child(row_label)


func show_catch_popup(record: CatchRecord) -> void:
	if record == null:
		return
	var grade_str: String = GameEnums.grade_to_string(record.grade)
	var grade_color: Color = GameEnums.grade_to_color(record.grade)
	var spot_text: String = "Điểm yếu" if record.hit_weak_spot else "Thân"

	notice_label.visible = false
	_notice_timer = 0.0

	catch_grade_label.text = "BẮT ĐƯỢC! HẠNG %s" % grade_str
	catch_grade_label.add_theme_color_override("font_color", grade_color)
	catch_detail_label.text = "%s • %s • %.1fs" % [record.get_display_name(), spot_text, record.struggle_time]
	if _catch_popup_style != null:
		_catch_popup_style.border_color = grade_color

	catch_popup_panel.visible = true
	_catch_popup_timer = catch_popup_duration


func hide_catch_popup() -> void:
	catch_popup_panel.visible = false
	_catch_popup_timer = 0.0


func show_notice(text: String, color: Color = Color.WHITE, duration: float = 2.0) -> void:
	if catch_popup_panel.visible:
		hide_catch_popup()
	notice_label.text = text
	notice_label.modulate = color
	notice_label.visible = true
	_notice_timer = duration


func show_out_of_oxygen(lost_fish_count: int) -> void:
	hide_tension()
	hide_catch_popup()
	hide_boat_prompt()
	set_bag_panel_visible(false)
	dive_success_overlay.visible = false
	if lost_fish_count > 0:
		out_of_oxygen_message.text = "Bạn phải quay về mặt nước\nvà đánh mất %d con cá trong túi." % lost_fish_count
	else:
		out_of_oxygen_message.text = "Bạn phải quay về mặt nước.\nTúi hiện không có cá nào bị mất."
	out_of_oxygen_overlay.visible = true
	retry_button.grab_focus()


func hide_out_of_oxygen() -> void:
	retry_button.release_focus()
	out_of_oxygen_overlay.visible = false


func show_dive_success(catches: Array[CatchRecord], max_depth_meters: float) -> void:
	hide_tension()
	hide_catch_popup()
	hide_boat_prompt()
	set_bag_panel_visible(false)
	out_of_oxygen_overlay.visible = false

	var counts: Dictionary = _count_grades(catches)
	success_summary_label.text = "Giữ được: %d cá (A:%d B:%d C:%d) • Sâu nhất: %.1fm" % [
		catches.size(),
		counts[GameEnums.CatchGrade.A],
		counts[GameEnums.CatchGrade.B],
		counts[GameEnums.CatchGrade.C],
		max_depth_meters,
	]
	_populate_catch_list(success_items_list, catches, "Chưa bắt được con cá nào trong chuyến lặn này.")
	dive_success_overlay.visible = true
	continue_dive_button.grab_focus()


func hide_dive_success() -> void:
	continue_dive_button.release_focus()
	dive_success_overlay.visible = false


func _on_retry_button_pressed() -> void:
	retry_requested.emit()
