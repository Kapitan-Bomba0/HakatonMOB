class_name LootItem
extends Area2D

@export var item_data: ItemData
@export var amount: int = 1
@export var harvest_time: float = 0.6

var grid_pos: Vector2i = Vector2i.ZERO
var player_in_range: bool = false
var current_progress: float = 0.0

@onready var sprite: Sprite2D = $Sprite2D
@onready var progress_bar: ProgressBar = $ProgressBar

func _ready() -> void:
	if item_data:
		if "icon" in item_data and item_data.icon:
			sprite.texture = item_data.icon
		elif "texture" in item_data and item_data.texture:
			sprite.texture = item_data.texture
			
	if progress_bar:
		progress_bar.max_value = harvest_time
		progress_bar.value = 0.0
		progress_bar.visible = false
		
	body_entered.connect(_on_body_entered)
	body_exited.connect(_on_body_exited)

func _process(delta: float) -> void:
	if not player_in_range:
		return
		
	if harvest_time <= 0.0:
		_collect()
		return
		
	if Input.is_action_pressed("interact"):
		if progress_bar:
			progress_bar.visible = true
		current_progress += delta
		if progress_bar:
			progress_bar.value = current_progress
			
		if current_progress >= harvest_time:
			_collect()
	else:
		current_progress = 0.0
		if progress_bar:
			progress_bar.value = 0.0
			progress_bar.visible = false

func _on_body_entered(body: Node2D) -> void:
	if body is Player:
		player_in_range = true

func _on_body_exited(body: Node2D) -> void:
	if body is Player:
		player_in_range = false
		current_progress = 0.0
		if progress_bar:
			progress_bar.visible = false

func _collect() -> void:
	if item_data:
		InventoryManager.add_item(item_data, amount)
	InventoryManager.remove_world_loot_at(grid_pos)
	queue_free()	
