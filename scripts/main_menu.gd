extends Control

# Podmień ścieżkę poniżej na dokładną ścieżkę Waszego obrazka z historyjką!
const STORY_TEXTURE: Texture2D = preload("res://assets/splash/chuj.png")

var _story_layer: CanvasLayer
var _is_showing_story: bool = false

func _ready() -> void:
	TimeManager.set_hud_visible(false)

func _on_button_start_pressed() -> void:
	if _is_showing_story:
		return
		
	_is_showing_story = true
	
	# Tworzymy warstwę na wierzchu ekranu bezpośrednio w kodzie
	_story_layer = CanvasLayer.new()
	_story_layer.layer = 100
	add_child(_story_layer)
	
	var rect := TextureRect.new()
	rect.texture = STORY_TEXTURE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_story_layer.add_child(rect)
	
	# Automatyczne przejście do gry po 10 sekundach
	await get_tree().create_timer(10.0).timeout
	if _is_showing_story:
		_start_game()

func _input(event: InputEvent) -> void:
	if not _is_showing_story:
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton and event.pressed):
		get_viewport().set_input_as_handled()
		_start_game()

func _start_game() -> void:
	_is_showing_story = false
	if _story_layer:
		_story_layer.queue_free()
	TimeManager.set_hud_visible(true)
	get_tree().change_scene_to_file("res://scenes/world/map.tscn")

func _on_button_quit_pressed() -> void:
	get_tree().quit()
