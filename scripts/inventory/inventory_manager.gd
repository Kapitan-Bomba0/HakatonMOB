extends Node

signal inventory_changed
signal progression_changed(level: int, exp: int, next_level_exp: int, current_floor: int)

# Tablica przechowująca zebrane obiekty ItemData (zgodna z shop_scene.gd Oli)
var items: Array[ItemData] = []

# Zapamiętany stan lootu w lochu dla klucza "dzień_piętro":
# { "1_1": { Vector2i(kratka) : ItemData } }
var daily_floor_loot: Dictionary = {}
var daily_generated_flags: Dictionary = {}

# Zachowane dla pełnej kompatybilności wstecznej
var spawned_world_loot: Dictionary = {}
var is_dungeon_loot_generated: bool = false

# Ostatnia pozycja gracza przed wejściem do sklepu Oli
var last_player_grid_pos: Vector2i = Vector2i.ZERO

# --- SYSTEM POZIOMÓW I PIĘTER ---
var player_level: int = 1
var current_exp: int = 0
var current_floor: int = 1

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
		leveled_up = true
		
	if leveled_up:
		# Automatycznie awansujemy na nowe piętro odpowiadające poziomowi
		current_floor = player_level
		
	progression_changed.emit(player_level, current_exp, get_exp_for_next_level(), current_floor)
# --- FOG OF WAR I WZROK ---
var vision_radius: int = 3 # Możesz potem ulepszać w sklepie, np. vision_radius += 1
var daily_explored_cells: Dictionary = {} # "dzień_piętro" -> { Vector2i: true }

func get_explored_for_day_floor(day: int, floor_num: int) -> Dictionary:
	var key := get_floor_key(day, floor_num)
	if not daily_explored_cells.has(key):
		daily_explored_cells[key] = {}
	return daily_explored_cells[key]

func upgrade_vision_radius(bonus: int = 1) -> void:
	vision_radius += bonus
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
