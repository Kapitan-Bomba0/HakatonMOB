class_name LootSpawner
extends Node2D

@export var tile_map: TileMapLayer
@export var spawn_zone: Area2D # Strefa konkretnego pokoju, w którym ten spawner działa
@export var loot_scene: PackedScene
@export var allowed_item_ids: Array[String] = [] # Wpisujesz ID z JSON-a, np. "cave_moss", "skeleton_bone"
@export var spawn_count: int = 5

func _ready() -> void:
	await get_tree().process_frame
	_generate_new_loot()

func _generate_new_loot() -> void:
	if not tile_map or not spawn_zone or not loot_scene:
		push_error("LootSpawner (" + name + "): Brakuje tile_map, spawn_zone lub loot_scene!")
		return
		
	# Pobieramy z JSON-a tylko te przedmioty, na które pozwala ten pokój
	var pool: Array[ItemData] = []
	if not allowed_item_ids.is_empty():
		pool = ItemDatabase.get_items_by_ids(allowed_item_ids)
	else:
		pool = ItemDatabase.get_dungeon_loot_pool()
		
	if pool.is_empty():
		push_warning("LootSpawner (" + name + "): Pula itemów do wylosowania jest pusta!")
		return
		
	var valid_cells: Array[Vector2i] = _get_valid_zone_cells()
	if valid_cells.is_empty():
		return
		
	valid_cells.shuffle()
	var count_to_spawn := mini(spawn_count, valid_cells.size())
	
	for i in range(count_to_spawn):
		var cell: Vector2i = valid_cells[i]
		# Nie kładziemy dwóch przedmiotów na tej samej kratce
		if InventoryManager.spawned_world_loot.has(cell):
			continue
			
		var random_item: ItemData = pool.pick_random()
		InventoryManager.spawned_world_loot[cell] = random_item
		_spawn_loot_node(cell, random_item)

func _spawn_loot_node(cell: Vector2i, item_data: ItemData) -> void:
	var loot_instance: LootItem = loot_scene.instantiate()
	loot_instance.item_data = item_data
	loot_instance.grid_pos = cell
	loot_instance.position = tile_map.map_to_local(cell)
	loot_instance.z_index = 5
	add_child(loot_instance)

func _get_valid_zone_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	if not spawn_zone.has_node("CollisionShape2D"):
		return cells
		
	var shape_node: CollisionShape2D = spawn_zone.get_node("CollisionShape2D")
	var r: Rect2 = shape_node.shape.get_rect()
	var zone_rect := Rect2(spawn_zone.global_position + r.position, r.size)
	
	var ts := tile_map.tile_set
	var player := get_tree().get_first_node_in_group("player")
	
	for cell: Vector2i in tile_map.get_used_cells():
		# 1. Sprawdzamy, czy kratka leży wewnątrz tego konkretnego pokoju (spawn_zone)
		var cell_world_pos := tile_map.to_global(tile_map.map_to_local(cell))
		if not zone_rect.has_point(cell_world_pos):
			continue
			
		var tile_data := tile_map.get_cell_tile_data(cell)
		if tile_data == null:
			continue
			
		# 2. Musi dać się chodzić
		if ts.has_custom_data_layer_by_name("walkable") and tile_data.get_custom_data("walkable") != true:
			continue
			
		# 3. Nie respimy na drzwiach ani pod nogami gracza
		if ts.has_custom_data_layer_by_name("teleport_to") and tile_data.get_custom_data("teleport_to") != Vector2i.ZERO:
			continue
		if player and player.grid_pos == cell:
			continue
			
		cells.append(cell)
		
	return cells
