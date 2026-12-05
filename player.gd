class_name Player
extends GridEntity

# Ścieżka do sceny sklepu Oli
const SHOP_SCENE_PATH := "res://scenes/shop/shop_scene.tscn"

func _physics_process(_delta: float) -> void:
	if is_moving:
		return
		
	var input_dir := Vector2i.ZERO
	
	if Input.is_action_pressed("move_up"):
		input_dir.y = -1
	elif Input.is_action_pressed("move_down"):
		input_dir.y = 1
	elif Input.is_action_pressed("move_left"):
		input_dir.x = -1
	elif Input.is_action_pressed("move_right"):
		input_dir.x = 1
		
	if input_dir != Vector2i.ZERO:
		try_move(input_dir)

func on_step_finished() -> void:
	var tile_data: TileData = tile_map.get_cell_tile_data(grid_pos)
	if tile_data == null:
		return
		
	# 1. Wejście za ladę -> przełączenie na widok z pierwszej osoby (scena Oli)
	if tile_data.get_custom_data("is_counter") == true:
		get_tree().change_scene_to_file(SHOP_SCENE_PATH)
		return
		
	# 2. Przejście przez drzwi na inny kafelek
	var target_cell: Vector2i = tile_data.get_custom_data("teleport_to")
	if target_cell != Vector2i.ZERO:
		teleport_to_grid(target_cell)

func teleport_to_grid(new_grid_pos: Vector2i) -> void:
	grid_pos = new_grid_pos
	position = tile_map.map_to_local(grid_pos)
