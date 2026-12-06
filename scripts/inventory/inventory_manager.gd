extends Node

signal inventory_changed
signal progression_changed(level: int, exp: int, next_level_exp: int, current_floor: int)
signal skills_changed
signal storage_changed

var storage_items: Array[ItemData] = []
var items: Array[ItemData] = []

var daily_floor_loot: Dictionary = {}
var daily_generated_flags: Dictionary = {}
var spawned_world_loot: Dictionary = {}
var is_dungeon_loot_generated: bool = false
var last_player_grid_pos: Vector2i = Vector2i.ZERO

# --- SYSTEM POZIOMÓW I PIĘTER ---
var player_level: int = 1
var current_exp: int = 0
var current_floor: int = 1

# --- DRZEWKO UMIEJĘTNOŚCI (SLIDERY) ---
var skill_points: int = 1 # 1 punkt na start + 1 za każdy kolejny poziom

# Prędkość: poziom 0..6 (0 = 10 min za ruch, każdy poziom skraca czas, min 1 min)
const MAX_SPEED_LEVEL: int = 6
var speed_level: int = 0
var base_step_minutes: int = 10

func get_step_time_minutes() -> int:
	return maxi(1, int(round(base_step_minutes - speed_level * 1.5)))

# Zasięg wzroku (Fog of War): start = 1 kratka, max = 6 kratek
const MIN_VISION_RADIUS: int = 1
const MAX_VISION_RADIUS: int = 6
var vision_radius: int = 1

var daily_explored_cells: Dictionary = {}



func get_player_move_duration() -> float:
	# Wizualna szybkość przesuwania postaci na kafelku (od 0.16s do 0.08s)
	return clampf(0.16 - speed_level * 0.013, 0.08, 0.16)

func set_speed_level(target_level: int) -> bool:
	target_level = clampi(target_level, 0, MAX_SPEED_LEVEL)
	var diff := target_level - speed_level
	if diff == 0:
		return false
	if diff > 0:
		if skill_points < diff:
			return false
		skill_points -= diff
		speed_level = target_level
	else:
		# Pozwala też cofnąć suwak i odzyskać punkty w drzewku
		skill_points += abs(diff)
		speed_level = target_level
	skills_changed.emit()
	return true

func set_vision_radius(target_radius: int) -> bool:
	target_radius = clampi(target_radius, MIN_VISION_RADIUS, MAX_VISION_RADIUS)
	var diff := target_radius - vision_radius
	if diff == 0:
		return false
	if diff > 0:
		if skill_points < diff:
			return false
		skill_points -= diff
		vision_radius = target_radius
	else:
		skill_points += abs(diff)
		vision_radius = target_radius
	skills_changed.emit()
	return true

func get_explored_for_day_floor(day: int, floor_num: int) -> Dictionary:
	var key := get_floor_key(day, floor_num)
	if not daily_explored_cells.has(key):
		daily_explored_cells[key] = {}
	return daily_explored_cells[key]

func get_exp_for_next_level() -> int:
	return player_level * 100

func add_exp(amount: int) -> void:
	if amount <= 0:
		return
	current_exp += amount
	var leveled_up := false
	while current_exp >= get_exp_for_next_level():
		current_exp -= get_exp_for_next_level()
		player_level += 1
		skill_points += 1
		leveled_up = true
		
	if leveled_up:
		current_floor = player_level
		skills_changed.emit()
		
	progression_changed.emit(player_level, current_exp, get_exp_for_next_level(), current_floor)

func set_floor(floor_num: int) -> void:
	current_floor = clampi(floor_num, 1, player_level)
	progression_changed.emit(player_level, current_exp, get_exp_for_next_level(), current_floor)

func get_floor_key(day: int, floor_num: int) -> String:
	return "%d_%d" % [day, floor_num]

func get_loot_for_day_floor(day: int, floor_num: int) -> Dictionary:
	var key := get_floor_key(day, floor_num)
	if not daily_floor_loot.has(key):
		daily_floor_loot[key] = {}
	spawned_world_loot = daily_floor_loot[key]
	return daily_floor_loot[key]

func is_day_floor_generated(day: int, floor_num: int) -> bool:
	return daily_generated_flags.get(get_floor_key(day, floor_num), false)

func mark_day_floor_generated(day: int, floor_num: int) -> void:
	daily_generated_flags[get_floor_key(day, floor_num)] = true

func add_item(item: ItemData, amount: int = 1) -> void:
	MusicManager.play_pickup_item()
	if item == null:
		return
	for i in range(amount):
		items.append(item)
	inventory_changed.emit()

func remove_item(item: ItemData, amount: int = 1) -> bool:
	if items.count(item) < amount:
		return false
	for i in range(amount):
		var idx := items.find(item)
		if idx != -1:
			items.remove_at(idx)
	inventory_changed.emit()
	return true

func remove_world_loot_at(grid_pos: Vector2i) -> void:
	spawned_world_loot.erase(grid_pos)
	
func move_to_storage(item: ItemData) -> void:
	if item == null:
		return
	var idx := items.find(item)
	if idx != -1:
		items.remove_at(idx)
		storage_items.append(item)
		inventory_changed.emit()
		storage_changed.emit()

func move_to_inventory(item: ItemData) -> void:
	if item == null:
		return
	var idx := storage_items.find(item)
	if idx != -1:
		storage_items.remove_at(idx)
		items.append(item)
		inventory_changed.emit()
		storage_changed.emit()
		
func reset_all() -> void:
	items.clear()
	storage_items.clear()
	daily_floor_loot.clear()
	daily_generated_flags.clear()
	spawned_world_loot.clear()
	daily_explored_cells.clear()
	last_player_grid_pos = Vector2i.ZERO
	player_level = 1
	current_exp = 0
	current_floor = 1
	skill_points = 1
	speed_level = 0
	vision_radius = MIN_VISION_RADIUS
	inventory_changed.emit()
	storage_changed.emit()
	skills_changed.emit()
	progression_changed.emit(player_level, current_exp, get_exp_for_next_level(), current_floor)
