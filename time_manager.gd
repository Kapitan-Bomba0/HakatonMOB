extends Node

signal time_updated(day: int, hour: int, minute: int)
signal day_passed(new_day: int)

# Ile minut w grze mija na 1 sekundę rzeczywistą (domyślnie 2.0)
@export var game_minutes_per_real_second: float = 2.0
var time_scale: float = 1.0 # Mnożnik przyspieszenia (np. 1.0 = normalnie, 3.0 = szybko, 0.0 = pauza)

var total_minutes: float = 8 * 60 # Startujemy o 08:00 rano dnia 1
var current_day: int = 1

func _process(delta: float) -> void:
	if time_scale <= 0.0:
		return
		
	total_minutes += delta * game_minutes_per_real_second * time_scale
	
	var new_day := int(total_minutes / (24 * 60)) + 1
	if new_day > current_day:
		current_day = new_day
		day_passed.emit(current_day)
		
	var minutes_today := int(total_minutes) % (24 * 60)
	var hour := minutes_today / 60
	var minute := minutes_today % 60
	
	time_updated.emit(current_day, hour, minute)

# Pomocnicza funkcja do wyświetlania godziny na UI (np. "08:30")
func get_formatted_time() -> String:
	var minutes_today := int(total_minutes) % (24 * 60)
	return "%02d:%02d" % [minutes_today / 60, minutes_today % 60]
