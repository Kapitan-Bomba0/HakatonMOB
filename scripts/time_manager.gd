extends Node

signal time_changed(formatted_time: String, total_minutes: int)

# Start np. o 08:00 (8 * 60 = 480 minut)
var total_minutes: int = 8 * 60

var is_realtime: bool = false
var time_scale: float = 1.0
var _second_accumulator: float = 0.0

var _time_label: Label
var _speed_buttons_box: HBoxContainer

func _ready() -> void:
	_setup_hud()
	_update_label()

func _process(delta: float) -> void:
	if not is_realtime:
		return
		
	_second_accumulator += delta * time_scale
	# 1 sekunda (przy 1x) = 1 minuta w grze
	while _second_accumulator >= 1.0:
		_second_accumulator -= 1.0
		advance_minutes(1)

func set_realtime_mode(enabled: bool) -> void:
	is_realtime = enabled
	_second_accumulator = 0.0
	if not enabled:
		time_scale = 1.0
	if _speed_buttons_box:
		_speed_buttons_box.visible = enabled
	_update_label()

func set_time_scale(new_scale: float) -> void:
	time_scale = new_scale
	_update_label()

func advance_minutes(amount: int = 1) -> void:
	total_minutes += amount
	_update_label()
	time_changed.emit(get_formatted_time(), total_minutes)

func get_formatted_time() -> String:
	var minutes_in_day: int = total_minutes % 1440
	var hours: int = minutes_in_day / 60
	var minutes: int = minutes_in_day % 60
	return "%02d:%02d" % [hours, minutes]

func get_day() -> int:
	return (total_minutes / 1440) + 1

func _update_label() -> void:
	if _time_label:
		var speed_suffix := " (%.0fx)" % time_scale if is_realtime and time_scale > 1.0 else ""
		_time_label.text = "Dzień %d | %s%s" % [get_day(), get_formatted_time(), speed_suffix]

func _setup_hud() -> void:
	var canvas := CanvasLayer.new()
	canvas.layer = 50
	add_child(canvas)

	var panel := PanelContainer.new()
	# Kotwica w lewym dolnym rogu ekranu
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.grow_horizontal = Control.GROW_DIRECTION_END
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = 16
	panel.offset_top = -16
	panel.offset_right = 16
	panel.offset_bottom = -16
	canvas.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	panel.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 8)
	margin.add_child(hbox)

	_time_label = Label.new()
	_time_label.add_theme_font_size_override("font_size", 18)
	hbox.add_child(_time_label)

	_speed_buttons_box = HBoxContainer.new()
	_speed_buttons_box.add_theme_constant_override("separation", 4)
	_speed_buttons_box.visible = false
	hbox.add_child(_speed_buttons_box)

	for spd in [1.0, 2.0, 4.0]:
		var btn := Button.new()
		btn.text = "%dx" % int(spd)
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(func(): set_time_scale(spd))
		_speed_buttons_box.add_child(btn)
