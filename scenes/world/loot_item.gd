class_name LootItem
extends Area2D

@export var item_id: String = "" # Wpisz unikalną nazwę w Inspektorze, np. "herb_1"
@export var item_data: ItemData
@export var amount: int = 1

func _ready() -> void:
	# Jeśli gracz już zebrał ten obiekt w tej sesji, usuń go przy ładowaniu mapy
	if item_id != "" and InventoryManager.is_collected(item_id):
		queue_free()
		return
		
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if body is Player:
		if item_data:
			InventoryManager.add_item(item_data, amount)
		if item_id != "":
			InventoryManager.mark_collected(item_id)
		queue_free()
