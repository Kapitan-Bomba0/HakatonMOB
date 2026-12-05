class_name Player
extends GridEntity

func _physics_process(_delta: float) -> void:
	if is_moving:
		return
		
	var input_dir := Vector2i.ZERO
	
	# Brak ruchu na ukos - if / elif wymusza tylko jedną oś naraz
	if Input.is_action_pressed("move_up"):
		input_dir.y = -1
	elif Input.is_action_pressed("move_down"):
		input_dir.y = 1
	elif Input.is_action_pressed("move_left"):
		input_dir.x = -1
	elif Input.is_action_pressed("move_right"):
		input_dir.x = 1
		
	if input_dir != Vector2i.ZERO:
		try_move(input_dir)

func on_step_finished() -> void:
	# Tutaj w przyszłości sprawdzisz np. czy gracz stanął na drzwiach lub pułapce
	print("Aktualna pozycja w siatce: ", grid_pos)
