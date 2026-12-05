class_name Player
extends GridEntity

<<<<<<< HEAD
# Sygnał dla systemu Oli - informuje, że gracz stanął za ladą
signal shop_counter_entered
var in_shop: bool = false
=======
const SHOP_SCENE_PATH := "res://scenes/shop/shop_scene.tscn"

var is_hidden: bool = false

func _ready() -> void:
	super._ready()
	add_to_group("player")
	
	# Bezpieczne odczytanie pozycji po powrocie ze sklepu Oli
	if InventoryManager and InventoryManager.last_player_grid_pos != Vector2i.ZERO:
		teleport_to_grid(InventoryManager.last_player_grid_pos)
		InventoryManager.last_player_grid_pos = Vector2i.ZERO
>>>>>>> 06a970386f523c4a72a9d32e9c5906bff31dc2d3

func _physics_process(_delta: float) -> void:
	if is_moving or in_shop:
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
	if not tile_map or not tile_map.tile_set:
		return
		
	var tile_data: TileData = tile_map.get_cell_tile_data(grid_pos)
	if tile_data == null:
		return
		
	var ts: TileSet = tile_map.tile_set
	
	# 1. Kryjówka (tylko jeśli warstwa "is_hiding_spot" istnieje w TileSet)
	if ts.has_custom_data_layer_by_name("is_hiding_spot"):
		is_hidden = tile_data.get_custom_data("is_hiding_spot") == true
		modulate.a = 0.5 if is_hidden else 1.0
		
<<<<<<< HEAD
	# 2. Sprawdzamy, czy kafelek to drzwi (teleport_to różne od (0,0))
	var target_cell: Vector2i = tile_data.get_custom_data("teleport_to")
	if target_cell != Vector2i.ZERO:
		teleport_to_grid(target_cell)
		
	if tile_data.get_custom_data("is_counter") == true:
		in_shop = true
		shop_counter_entered.emit()
=======
	# 2. Lada sklepowa (tylko jeśli warstwa "is_counter" istnieje w TileSet)
	if ts.has_custom_data_layer_by_name("is_counter"):
		if tile_data.get_custom_data("is_counter") == true:
			InventoryManager.last_player_grid_pos = grid_pos
			get_tree().change_scene_to_file(SHOP_SCENE_PATH)
			return
		
	# 3. Drzwi / Teleport (tylko jeśli warstwa "teleport_to" istnieje w TileSet)
	if ts.has_custom_data_layer_by_name("teleport_to"):
		var target_cell = tile_data.get_custom_data("teleport_to")
		if target_cell is Vector2i and target_cell != Vector2i.ZERO:
			teleport_to_grid(target_cell)
>>>>>>> 06a970386f523c4a72a9d32e9c5906bff31dc2d3

func teleport_to_grid(new_grid_pos: Vector2i) -> void:
	grid_pos = new_grid_pos
	position = tile_map.map_to_local(grid_pos)
