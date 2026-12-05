class_name CameraZone
extends Area2D

@export var is_static_room: bool = false
@export var room_zoom: Vector2 = Vector2(0.85, 0.85)

var _active_tween: Tween

func apply_to_player(player: Player, instant: bool = false) -> void:
	if not player or not player.has_node("Camera2D"):
		return
	var cam: Camera2D = player.get_node("Camera2D")
	var shape: CollisionShape2D = get_node_or_null("CollisionShape2D")
	if not shape or not shape.shape:
		return

	var rect_size: Vector2 = shape.shape.get_rect().size
	var center: Vector2 = global_position + shape.position
	var top_left: Vector2 = center - (rect_size / 2.0)

	if _active_tween and _active_tween.is_valid():
		_active_tween.kill()

	cam.limit_left = int(top_left.x)
	cam.limit_top = int(top_left.y)
	cam.limit_right = int(top_left.x + rect_size.x)
	cam.limit_bottom = int(top_left.y + rect_size.y)

	if is_static_room or instant:
		cam.position_smoothing_enabled = false
		cam.zoom = room_zoom
		cam.reset_smoothing()
	else:
		cam.position_smoothing_enabled = true
		_active_tween = create_tween()
		_active_tween.tween_property(cam, "zoom", room_zoom, 0.25).set_trans(Tween.TRANS_SINE)
