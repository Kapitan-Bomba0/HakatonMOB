class_name LootItem
extends Area2D

@export var item_id: String = "" # Unikalna nazwa, np. "herb_1", "bone_1"
@export var item_data: ItemData
@export var amount: int = 1
@export var harvest_time: float = 0.6 # Czas zbierania w sekundach (0 = natychmiast po wejściu)

var player_in_range: bool = false
var current_progress: float = 0.0

@onready var sprite: Sprite2D = $Sprite2D
@onready var progress_bar: ProgressBar = $ProgressBar

func _ready() -> void:
	# Jeśli już zebrano w tej sesji, usuń z mapy
	if item_id != "" and InventoryManager.is_collected(item_id):
		queue_free()
		return
		
	# Ustawienie grafiki z zasobu ItemData Oli (sprawdź w ItemData.gd czy pole nazywa się icon czy texture)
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
		# Reset paska, jeśli gracz puści klawisz przed końcem (buduje napięcie, gdy idzie potwór!)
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
		print("Zebrano: ", item_data.resource_path, " x", amount)
	if item_id != "":
		InventoryManager.mark_collected(item_id)
	queue_free()
