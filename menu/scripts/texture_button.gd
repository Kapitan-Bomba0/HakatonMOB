extends TextureButton

class_name animated_texture_button

# transformacje
const REST_SCALE := Vector2.ONE
const HOVER_SCALE := Vector2(1.05, 1.05)
const SQUASH_SCALE := Vector2(1.15, 0.9)
# timing
const HOVER_TIME := 0.2
const SQUASH_TIME := 0.2

var _tween: Tween = null

# on ready
func _ready() -> void:
	
	offset_transform_enabled = true
	mouse_entered.connect(_on_button_mouse_entered)
	mouse_exited.connect(_on_button_mouse_exited)
	button_down.connect(_on_button_button_down)
	button_up.connect(_on_button_button_up)
	
	pass # Replace with function body.

func _on_button_mouse_entered() -> void: #jeżeli hover
	if _tween: #a jest w animacji
		_tween.kill() #to skończ
	_tween = create_tween() #zrób nowy
	_tween.tween_property(self, "offset_transform_scale", HOVER_SCALE, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK) #animacja
	pass #i chuj
	


func _on_button_mouse_exited() -> void: #koniec hover
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "offset_transform_scale", REST_SCALE, 0.2).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	pass # Replace with function body.


func _on_button_button_down() -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "offset_transform_scale", SQUASH_SCALE, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)
	pass # Replace with function body.
	
func _on_button_button_up() -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(self, "offset_transform_scale", REST_SCALE, 0.3).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_ELASTIC)
	pass
