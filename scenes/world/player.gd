class_name Player
extends GridEntity

# Sygnał dla systemu Oli - informuje, że gracz stanął za ladą
signal shop_counter_entered
var in_shop: bool = false

func _physics_process(_delta: float) -> void:
	if is_moving or in_shop:
		return
		
	var input_dir := Vector2i.ZERO
	
	# Brak ruchu na ukos - if / elif wymusza tylko jedną oś naraz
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
	# Tutaj w przyszłości sprawdzisz np. czy gracz stanął na drzwiach lub pułapce
	print("Aktualna pozycja w siatce: ", grid_pos)
	var tile_data: TileData = tile_map.get_cell_tile_data(grid_pos)
	if tile_data == null:
		return
		
	# 1. Sprawdzamy, czy gracz stanął za ladą sklepową
	if tile_data.get_custom_data("is_counter") == true:
		shop_counter_entered.emit()
		print("Otwieram widok sprzedaży (system Oli)!")
		
	# 2. Sprawdzamy, czy kafelek to drzwi (teleport_to różne od (0,0))
	var target_cell: Vector2i = tile_data.get_custom_data("teleport_to")
	if target_cell != Vector2i.ZERO:
		teleport_to_grid(target_cell)
		
	if tile_data.get_custom_data("is_counter") == true:
		in_shop = true
		shop_counter_entered.emit()

func teleport_to_grid(new_grid_pos: Vector2i) -> void:
	grid_pos = new_grid_pos
	position = tile_map.map_to_local(grid_pos)
