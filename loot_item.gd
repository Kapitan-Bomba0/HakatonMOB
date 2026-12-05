class_name LootItem
extends Area2D

@export var item_data: ItemData # Tutaj w Inspektorze przeciągniesz np. bone.tres lub potion.tres
@export var amount: int = 1

func _ready() -> void:
	if item_data and item_data.texture: # Dopasuj nazwę pola tekstury do ItemData.gd Oli!
		$Sprite2D.texture = item_data.texture
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if body is Player:
		InventoryManager.add_item(item_data, amount)
		print("Podniesiono: ", item_data.resource_path)
		queue_free() # Przedmiot znika z mapy
