class_name GridEntity
extends CharacterBody2D

@export var tile_size: int = 32
@export var move_speed: float = 0.15 # Czas przejścia o 1 kafelek (w sekundach)

# Pozycja w siatce (liczby całkowite, np. (1, 1))
var grid_pos: Vector2i = Vector2i.ZERO
var is_moving: bool = false

# Referencja do TileMapLayer, po którym się poruszamy
@export var tile_map: TileMapLayer 

func _ready() -> void:
	# Dopasowanie pozycji startowej do siatki na starcie gry
	if tile_map:
		grid_pos = tile_map.local_to_map(position)
		position = tile_map.map_to_local(grid_pos)

# Główna funkcja ruchu o wektor całkowity (np. Vector2i(1, 0))
func try_move(direction: Vector2i) -> bool:
	if is_moving or direction == Vector2i.ZERO:
		return false
	
	var target_grid_pos: Vector2i = grid_pos + direction
	
	# Sprawdzamy czy docelowy kafelek jest wolny i ma odpowiednie właściwości
	if is_tile_walkable(target_grid_pos):
		_execute_move(target_grid_pos)
		return true
	
	return false

# Sprawdzanie właściwości kafelka z TileMapLayer
func is_tile_walkable(target_pos: Vector2i) -> bool:
	if not tile_map:
		return false
		
	# Pobieramy dane kafelka z warstwy
	var tile_data: TileData = tile_map.get_cell_tile_data(target_pos)
	
	# Jeśli brak kafelka (przepaść) -> nie można wejść
	if tile_data == null:
		return false
		
	# Odczytujemy niestandardową właściwość "walkable" (ustawimy ją w edytorze)
	var walkable = tile_data.get_custom_data("walkable")
	return walkable == true

# Płynna animacja przejścia między kafelkami (jak w Undertale / starych RPG)
func _execute_move(target_grid_pos: Vector2i) -> void:
	is_moving = true
	grid_pos = target_grid_pos
	
	var target_world_pos: Vector2 = tile_map.map_to_local(grid_pos)
	
	var tween = create_tween()
	tween.tween_property(self, "position", target_world_pos, move_speed).set_trans(Tween.TRANS_SINE)
	await tween.finished
	
	is_moving = false
	on_step_finished()

# Wirtualna metoda do nadpisania w klasach potomnych (np. wywołanie zdarzenia na kafelku)
func on_step_finished() -> void:
	pass
