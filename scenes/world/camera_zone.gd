class_name CameraZone
extends Area2D

# Wyznacz granice pokoju w pikselach (można też wyliczyć z CollisionShape2D)
@export var is_static_room: bool = false
@export var room_zoom: Vector2 = Vector2(0.85, 0.85)

func _ready() -> void:
	body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	if body is Player:
		var cam: Camera2D = body.get_node("Camera2D")
		var shape: CollisionShape2D = get_node("CollisionShape2D")
		var rect_size: Vector2 = shape.shape.get_rect().size
		var top_left: Vector2 = global_position - (rect_size / 2.0)
		
		# Ustawiamy limity kamery na granice tego Area2D
		cam.limit_left = int(top_left.x)
		cam.limit_top = int(top_left.y)
		cam.limit_right = int(top_left.x + rect_size.x)
		cam.limit_bottom = int(top_left.y + rect_size.y)
		
		# Jeśli pokój jest statyczny, wyłączamy wygładzanie przy przejściu, 
		# żeby kamera od razu "wskoczyła" na środek pokoju
		if is_static_room:
			cam.position_smoothing_enabled = false
			cam.zoom = room_zoom
			cam.reset_smoothing()
		else:
			cam.position_smoothing_enabled = true
			var tween := create_tween()
			tween.tween_property(cam, "zoom", room_zoom, 0.35).set_trans(Tween.TRANS_SINE)
