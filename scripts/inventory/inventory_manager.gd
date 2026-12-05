extends Node

signal inventory_changed

# Słownik przechowujący { ItemData : ilość }
var items: Dictionary = {}

# Lista ID zebranych obiektów w świecie (żeby nie odrastały po wyjściu ze sklepu)
var collected_world_items: Array[String] = []

# Ostatnia pozycja gracza przed wejściem do sklepu Oli
var last_player_grid_pos: Vector2i = Vector2i.ZERO

func add_item(item: ItemData, amount: int = 1) -> void:
	if item == null:
		return
	if items.has(item):
		items[item] += amount
	else:
		items[item] = amount
	inventory_changed.emit()

func remove_item(item: ItemData, amount: int = 1) -> bool:
	if not items.has(item) or items[item] < amount:
		return false
	items[item] -= amount
	if items[item] <= 0:
		items.erase(item)
	inventory_changed.emit()
	return true

func is_collected(item_id: String) -> bool:
	return collected_world_items.has(item_id)

func mark_collected(item_id: String) -> void:
	if not collected_world_items.has(item_id):
		collected_world_items.append(item_id)
