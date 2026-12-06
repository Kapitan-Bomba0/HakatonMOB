extends Node

signal time_changed(formatted_time: String, total_minutes: int)

# Start o 00:00
var total_minutes: int = 0

var is_realtime: bool = false
var time_scale: float = 1.0
var _second_accumulator: float = 0.0
var _step_seconds_accumulator: float = 0.0

var _time_label: Label
var _speed_buttons_box: HBoxContainer
var _hud_canvas: CanvasLayer

func _ready() -> void:
	_setup_hud()
	_update_label()

func _process(delta: float) -> void:
	if not is_realtime:
		return
		
	_second_accumulator += delta * time_scale
	# W sklepie: 1 sekunda (przy 1x) = 1 minuta w grze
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

# Dodaje czas w sekundach za wykonany krok w lochu (np. 10s na start)
# Każde 60 sekund przelicza się na +1 minutę zegara
func advance_step_seconds(seconds: float) -> void:
	_step_seconds_accumulator += seconds
	while _step_seconds_accumulator >= 60.0:
		_step_seconds_accumulator -= 60.0
		advance_minutes(1)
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
		var sec_info := " (+%ds)" % int(_step_seconds_accumulator) if not is_realtime and _step_seconds_accumulator > 0 else ""
		_time_label.text = "Dzień %d | %s%s%s" % [get_day(), get_formatted_time(), sec_info, speed_suffix]
func set_hud_visible(is_visible: bool) -> void:
	if _hud_canvas:
		_hud_canvas.visible = is_visible
func _setup_hud() -> void:
	_hud_canvas = CanvasLayer.new()
	_hud_canvas.layer = 50
	add_child(_hud_canvas)

	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.grow_horizontal = Control.GROW_DIRECTION_END
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = 8
	panel.offset_top = -8
	panel.offset_right = 8
	panel.offset_bottom = -8
	_hud_canvas.add_child(panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_bottom", 3)
	panel.add_child(margin)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 6)
	margin.add_child(hbox)

	_time_label = Label.new()
	_time_label.add_theme_font_size_override("font_size", 14) # Rozmiar napisu "Dzień 1 | 00:02"
	hbox.add_child(_time_label)

	_speed_buttons_box = HBoxContainer.new()
	_speed_buttons_box.add_theme_constant_override("separation", 3)
	_speed_buttons_box.visible = false
	hbox.add_child(_speed_buttons_box)

	for spd in [1.0, 2.0, 4.0]:
		var btn := Button.new()
		btn.text = "%dx" % int(spd)
		btn.add_theme_font_size_override("font_size", 11) # Rozmiar czcionki na przyciskach
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(func(): set_time_scale(spd))
		_speed_buttons_box.add_child(btn)
