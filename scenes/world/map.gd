extends Node2D

@onready var player: Player = $player
@onready var shop_scene: Control = $CanvasLayer/ShopScene

func _ready() -> void:
	player.shop_counter_entered.connect(_on_player_entered_counter)
	shop_scene.shop_closed.connect(_on_shop_closed)

func _on_player_entered_counter() -> void:
	shop_scene.open_shop()

func _on_shop_closed() -> void:
	player.in_shop = false
