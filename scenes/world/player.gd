class_name Player
extends GridEntity

@export var tex_down: Texture2D
@export var tex_up: Texture2D
@export var tex_left: Texture2D
@export var tex_right: Texture2D

@onready var sprite: Sprite2D = $Sprite2D

const SHOP_SCENE_PATH := "res://scenes/shop/shop_scene.tscn"

var is_hidden: bool = false
var ui_blocks_movement: bool = false

func _ready() -> void:
	super._ready()
	add_to_group("player")
	
	if InventoryManager and InventoryManager.last_player_grid_pos != Vector2i.ZERO:
		teleport_to_grid(InventoryManager.last_player_grid_pos)
		InventoryManager.last_player_grid_pos = Vector2i.ZERO
	else:
		_update_camera_zone(true)

func _physics_process(_delta: float) -> void:
	if is_moving or ui_blocks_movement:
		return
		
	if InventoryManager:
		move_speed = InventoryManager.get_player_move_duration()
		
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
		_update_direction_sprite(input_dir)
		try_move(input_dir)

func on_step_finished() -> void:
	var step_min: int = InventoryManager.get_step_time_minutes() if InventoryManager else 10
	TimeManager.advance_minutes(step_min)

	if not tile_map or not tile_map.tile_set:
		return
		
	var tile_data: TileData = tile_map.get_cell_tile_data(grid_pos)
	if tile_data == null:
		return
		
	var ts: TileSet = tile_map.tile_set
	
	# 1. Kryjówka
	if ts.has_custom_data_layer_by_name("is_hiding_spot"):
		is_hidden = tile_data.get_custom_data("is_hiding_spot") == true
		modulate.a = 0.5 if is_hidden else 1.0
		
	# 2. Lada sklepowa
	if ts.has_custom_data_layer_by_name("is_counter"):
		if tile_data.get_custom_data("is_counter") == true:
			InventoryManager.last_player_grid_pos = grid_pos
			get_tree().change_scene_to_file(SHOP_SCENE_PATH)
			return
		
	# 3. Drzwi / Teleport (prawe i lewe przejście sklep <-> loch)
	var custom_teleports := {
		Vector2i(4, 0): Vector2i(7, 0),    # Sklep (prawo) -> Loch (prawo)
		Vector2i(7, 0): Vector2i(4, 0),    # Loch (prawo) -> Sklep (prawo)
		Vector2i(-5, 0): Vector2i(-8, 0),  # Sklep (lewo) -> Loch (lewo)
		Vector2i(-8, 0): Vector2i(-5, 0),  # Loch (lewo) -> Sklep (lewo)
	}
	if custom_teleports.has(grid_pos):
		teleport_to_grid(custom_teleports[grid_pos])
		return

	if ts.has_custom_data_layer_by_name("teleport_to"):
		var target_cell = tile_data.get_custom_data("teleport_to")
		if target_cell is Vector2i and target_cell != Vector2i.ZERO:
			teleport_to_grid(target_cell)

func teleport_to_grid(new_grid_pos: Vector2i) -> void:
	grid_pos = new_grid_pos
	position = tile_map.map_to_local(grid_pos)
	_update_camera_zone(false)

func _update_camera_zone(instant: bool = false) -> void:
	var zones := get_parent().get_node_or_null("camera_zones")
	if not zones:
		return
		
	var in_shop := (
		grid_pos.x >= -6 and grid_pos.x <= 5 and
		grid_pos.y >= -4 and grid_pos.y <= 3
	)
	
	var shop_zone := zones.get_node_or_null("shop") as CameraZone
	var dungeon_zone := zones.get_node_or_null("dungeon") as CameraZone
	
	if in_shop and shop_zone:
		shop_zone.apply_to_player(self, instant)
	elif dungeon_zone:
		dungeon_zone.apply_to_player(self, instant)
		
func _update_direction_sprite(dir: Vector2i) -> void:
	if dir == Vector2i.UP and tex_up:
		sprite.texture = tex_up
	elif dir == Vector2i.DOWN and tex_down:
		sprite.texture = tex_down
	elif dir == Vector2i.LEFT and tex_left:
		sprite.texture = tex_left
	elif dir == Vector2i.RIGHT and tex_right:
		sprite.texture = tex_right
