class_name LootSpawner
extends Node2D

@export var tile_map: TileMapLayer
@export var dungeon_zone: Area2D
@export var loot_scene: PackedScene
@export var possible_items: Array[ItemData] = []
@export var spawn_count: int = 8

func _ready() -> void:
	await get_tree().process_frame
	_generate_new_loot()

func _generate_new_loot() -> void:
	if not tile_map or not loot_scene or possible_items.is_empty():
		push_error("LootSpawner: Brakuje tile_map, loot_scene lub possible_items!")
		return
		
	var valid_cells: Array[Vector2i] = _get_valid_dungeon_cells()
	print("LootSpawner DEBUG -> Wszystkie kafelki na mapie: ", tile_map.get_used_cells().size(), " | Wolne kafelki do spawnu: ", valid_cells.size())
	
	if valid_cells.is_empty():
		return
		
	valid_cells.shuffle()
	var count_to_spawn := mini(spawn_count, valid_cells.size())
	for i in range(count_to_spawn):
		var cell: Vector2i = valid_cells[i]
		var random_item: ItemData = possible_items.pick_random()
		InventoryManager.spawned_world_loot[cell] = random_item
		_spawn_loot_node(cell, random_item)

func _spawn_loot_node(cell: Vector2i, item_data: ItemData) -> void:
	var loot_instance: LootItem = loot_scene.instantiate()
	loot_instance.item_data = item_data
	loot_instance.grid_pos = cell
	loot_instance.position = tile_map.map_to_local(cell)
	loot_instance.z_index = 5
	add_child(loot_instance)

func _get_valid_dungeon_cells() -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var ts := tile_map.tile_set
	var player := get_tree().get_first_node_in_group("player")
	
	# Pobieramy granice sklepu, żeby tam nie spawnować
	var shop_zone := get_node_or_null("../camera_zones/shop")
	var shop_rect := Rect2()
	if shop_zone and shop_zone.has_node("CollisionShape2D"):
		var s_shape: CollisionShape2D = shop_zone.get_node("CollisionShape2D")
		var r: Rect2 = s_shape.shape.get_rect()
		shop_rect = Rect2(shop_zone.global_position + r.position, r.size)
	
	for cell: Vector2i in tile_map.get_used_cells():
		var tile_data := tile_map.get_cell_tile_data(cell)
		if tile_data == null:
			continue
			
		# Pomijamy obszar sklepu
		var cell_world_pos := tile_map.to_global(tile_map.map_to_local(cell))
		if shop_rect.has_point(cell_world_pos):
			continue
			
		# Sprawdzamy czy kafelek ma walkable == true
		if ts.has_custom_data_layer_by_name("walkable"):
			if tile_data.get_custom_data("walkable") != true:
				continue
				
		if player and player.grid_pos == cell:
			continue
			
		cells.append(cell)
		
	return cells
