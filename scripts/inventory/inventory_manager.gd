extends Node

signal inventory_changed

# Tablica przechowująca zebrane obiekty ItemData (zgodna z shop_scene.gd Oli)
var items: Array[ItemData] = []

# Zapamiętany stan lootu w lochu: { Vector2i(kratka) : ItemData }
var spawned_world_loot: Dictionary = {}
var is_dungeon_loot_generated: bool = false

# Ostatnia pozycja gracza przed wejściem do sklepu Oli
var last_player_grid_pos: Vector2i = Vector2i.ZERO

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
