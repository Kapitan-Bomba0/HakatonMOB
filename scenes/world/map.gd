extends Node2D

func _on_shop_body_entered(body: Node2D) -> void:
	if body.name == "player":
		MusicManager.play_shop()

func _on_dungeon_body_entered(body: Node2D) -> void:
	if body.name == "player":
		MusicManager.play_dungeon()
