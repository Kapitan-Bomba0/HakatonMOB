extends Control




# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	TimeManager.set_hud_visible(false)
	pass # Replace with function body.


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	pass

#zmienia scenę na map.tscn
func _on_button_start_pressed() -> void:
	TimeManager.set_hud_visible(true)
	get_tree().change_scene_to_file("res://scenes/world/map.tscn")
	pass # Replace with function body.


func _on_button_quit_pressed() -> void:
	get_tree().quit()
	pass # Replace with function body.
