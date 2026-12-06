class_name DungeonGenerator
extends Node

@export var tile_map: TileMapLayer
@export var loot_scene: PackedScene
@export var player: Player
@export var dungeon_zone: Area2D
@export var map_min: Vector2i = Vector2i(-36, -24)
@export var map_max: Vector2i = Vector2i(35, 23)
@export var shop_safe_min: Vector2i = Vector2i(-6, -4)
@export var shop_safe_max: Vector2i = Vector2i(5, 3)
@export var base_loot_count: int = 38
@export_file("*.tscn") var main_menu_scene: String = "res://main_menu.tscn"


# Dotychczasowe źródła
const SRC_FLOOR := 1
const SRC_WALL := 2       # Zwykła pełna ściana (gdy brak sąsiadującej podłogi)
const SRC_DOOR_R_OUT := 5
const SRC_DOOR_L_OUT := 5
var _wall_src: Dictionary = {}

var _grid: Dictionary = {}
var _explored: Dictionary = {}
var _fog_sprites: Dictionary = {}
var _fog_container: Node2D
var _fog_texture: ImageTexture

# HUD: Lewy górny róg (EXP, Poziom, Piętro, Przycisk Umiejętności)
var _hud_level_label: Label
var _hud_exp_label: Label
var _hud_floor_label: Label
var _hud_exp_bar: ProgressBar
var _floor_prev_btn: Button
var _floor_next_btn: Button
var _skills_toggle_btn: Button
var _skills_style_normal: StyleBoxFlat
var _skills_style_highlight: StyleBoxFlat

# HUD: Prawy górny róg (mała minimapa)
var _minimap_rect: TextureRect

# Overlay pod klawiszem TAB (duża mapa świata)
var _full_map_overlay: Control
var _full_map_rect: TextureRect

# Overlay drzewka umiejętności (slidery)
var _skill_tree_overlay: Control
var _skill_points_label: Label
var _speed_slider: HSlider
var _speed_value_label: Label
var _vision_slider: HSlider
var _vision_value_label: Label

# Ostrzeżenie o północy i ekran Game Over
var _warning_label: Label
var _game_over_overlay: Control
var _game_over_stats_label: Label
var _is_game_over: bool = false

var _last_player_cell: Vector2i = Vector2i(9999, 9999)
var _last_generated_day: int = -1
var _last_generated_floor: int = -1

# 0 = schowana (tylko napis), 1 = mała minimapa, 2 = duża mapa
var _map_mode: int = 1

func _detect_wall_sources() -> void:
	_wall_src.clear()
	if not tile_map or not tile_map.tile_set:
		return
	var ts: TileSet = tile_map.tile_set
	for i in range(ts.get_source_count()):
		var src_id: int = ts.get_source_id(i)
		var raw_src: TileSetSource = ts.get_source(src_id)
		if raw_src is TileSetAtlasSource:
			var atlas_src := raw_src as TileSetAtlasSource
			if atlas_src.texture:
				var fname: String = atlas_src.texture.resource_path.get_file().get_basename()
				_wall_src[fname] = src_id
	print("Wykryte kafelki w TileSet: ", _wall_src)

func _ready() -> void:
	if not tile_map:
		tile_map = get_parent().get_node_or_null("TileMapLayer")
	if not player:
		player = get_parent().get_node_or_null("player")
	if not dungeon_zone:
		dungeon_zone = get_parent().get_node_or_null("camera_zones/dungeon")
	if not loot_scene and ResourceLoader.exists("res://scenes/world/loot_item.tscn"):
		loot_scene = load("res://scenes/world/loot_item.tscn")
	_detect_wall_sources()
	_init_fog_resources()
	_setup_hud_and_overlays()
	
	if TimeManager and TimeManager.has_signal("time_changed"):
		TimeManager.time_changed.connect(_on_time_changed)
	if InventoryManager:
		InventoryManager.progression_changed.connect(_on_progression_changed)
		InventoryManager.skills_changed.connect(_on_skills_changed)
		
	generate_for_current_state()

func _unhandled_input(event: InputEvent) -> void:
	if _is_game_over:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_TAB:
			_toggle_full_map()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_K:
			_toggle_skill_tree()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE:
			if _full_map_overlay and _full_map_overlay.visible:
				_toggle_full_map(false)
				get_viewport().set_input_as_handled()
			elif _skill_tree_overlay and _skill_tree_overlay.visible:
				_toggle_skill_tree(false)
				get_viewport().set_input_as_handled()

func _toggle_full_map(force_state = null) -> void:
	if force_state == false:
		_set_map_mode(0)
	elif force_state == true:
		_set_map_mode(2)
	else:
		_set_map_mode((_map_mode + 1) % 3)

func _set_map_mode(mode: int) -> void:
	_map_mode = mode
	if _minimap_rect:
		_minimap_rect.visible = (_map_mode == 1)
	if _full_map_overlay:
		_full_map_overlay.visible = (_map_mode == 2)
	if _map_mode == 2 and _skill_tree_overlay:
		_skill_tree_overlay.visible = false
	_sync_player_input_lock()

func _toggle_skill_tree(force_state = null) -> void:
	if not _skill_tree_overlay:
		return
	var next_vis: bool = not _skill_tree_overlay.visible if force_state == null else bool(force_state)
	_skill_tree_overlay.visible = next_vis
	if next_vis and _full_map_overlay:
		_full_map_overlay.visible = false
	_sync_skill_tree_ui()
	_sync_player_input_lock()

func _sync_player_input_lock() -> void:
	if player:
		var map_open := _full_map_overlay != null and _full_map_overlay.visible
		var skills_open := _skill_tree_overlay != null and _skill_tree_overlay.visible
		player.ui_blocks_movement = map_open or skills_open or _is_game_over

func _init_fog_resources() -> void:
	_fog_container = Node2D.new()
	_fog_container.name = "FogOfWarLayer"
	_fog_container.z_index = 20
	add_child(_fog_container)
	
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.03, 0.03, 0.05, 1.0))
	_fog_texture = ImageTexture.create_from_image(img)

func _is_in_shop_safe_zone(cell: Vector2i) -> bool:
	return (
		cell.x >= shop_safe_min.x and cell.x <= shop_safe_max.x and
		cell.y >= shop_safe_min.y and cell.y <= shop_safe_max.y
	)

func _on_time_changed(_formatted: String, total_minutes: int) -> void:
	if _is_game_over:
		return
		
	var day: int = TimeManager.get_day()
	var in_dungeon: bool = player != null and not _is_in_shop_safe_zone(player.grid_pos)
	
	# Północ (zmiana dnia) poza sklepem = Śmierć!
	if day > _last_generated_day:
		if in_dungeon:
			_trigger_game_over()
			return
		else:
			generate_for_current_state()
			
	# Ostrzeżenie od 22:00 (1320 minuta dnia)
	var minutes_in_day: int = total_minutes % 1440
	if _warning_label:
		_warning_label.visible = in_dungeon and minutes_in_day >= 22 * 60

func _on_progression_changed(_lvl: int, _exp: int, _next_exp: int, flr: int) -> void:
	_update_hud_labels()
	if flr != _last_generated_floor:
		generate_for_current_state()

func _on_skills_changed() -> void:
	_update_hud_labels()
	_sync_skill_tree_ui()
	if player:
		_reveal_around_player(player.grid_pos)
		_redraw_maps()

func generate_for_current_state() -> void:
	if not tile_map:
		push_error("DungeonGenerator: Brak TileMapLayer!")
		return
		
	var day: int = TimeManager.get_day() if TimeManager else 1
	var floor_num: int = InventoryManager.current_floor if InventoryManager else 1
	_last_generated_day = day
	_last_generated_floor = floor_num
	
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(day * 10007 + floor_num * 97)
	
	_grid.clear()
	
	for x in range(map_min.x, map_max.x + 1):
		for y in range(map_min.y, map_max.y + 1):
			var cell := Vector2i(x, y)
			if not _is_in_shop_safe_zone(cell):
				_grid[cell] = SRC_WALL
				
	var right_entry := Rect2i(7, -2, 6, 5)
	var left_entry := Rect2i(-13, -2, 6, 5)
	var rooms: Array[Rect2i] = [right_entry, left_entry]
	_carve_room(right_entry)
	_carve_room(left_entry)
	
	for i in range(44):
		var w := rng.randi_range(4, 8)
		var h := rng.randi_range(4, 7)
		var rx := rng.randi_range(map_min.x + 2, map_max.x - w - 1)
		var ry := rng.randi_range(map_min.y + 2, map_max.y - h - 1)
		var candidate := Rect2i(rx, ry, w, h)
		
		var padded := candidate.grow(1)
		if padded.end.x >= shop_safe_min.x and padded.position.x <= shop_safe_max.x and padded.end.y >= shop_safe_min.y and padded.position.y <= shop_safe_max.y:
			continue
			
		var overlaps := false
		for existing in rooms:
			if candidate.grow(2).intersects(existing):
				overlaps = true
				break
		if not overlaps:
			rooms.append(candidate)
			_carve_room(candidate)
			
	for i in range(1, rooms.size()):
		_carve_corridor_around_shop(rooms[i - 1].get_center(), rooms[i].get_center(), rng)
		
	var top_y := rng.randi_range(map_min.y + 3, shop_safe_min.y - 4)
	var bot_y := rng.randi_range(shop_safe_max.y + 4, map_max.y - 3)
	_carve_horizontal_tunnel(-14, 13, top_y)
	_carve_horizontal_tunnel(-14, 13, bot_y)
	_carve_vertical_tunnel(top_y, bot_y, -14)
	_carve_vertical_tunnel(top_y, bot_y, 13)
	
	_grid[Vector2i(7, 0)] = SRC_DOOR_R_OUT
	_grid[Vector2i(-8, 0)] = SRC_DOOR_L_OUT
	
	# 6. Wpisujemy siatkę do TileMapLayer z automatycznym doborem kafelków ścian
	for cell: Vector2i in _grid:
		if _is_in_shop_safe_zone(cell):
			continue
		var cell_type: int = _grid[cell]
		if cell_type == SRC_WALL:
			var wall_info := _pick_wall_source_and_alt(cell)
			tile_map.set_cell(cell, wall_info.x, Vector2i.ZERO, wall_info.y)
		else:
			tile_map.set_cell(cell, cell_type, Vector2i.ZERO)
			
	_update_dungeon_camera_zone()
	_populate_floor_loot(day, floor_num, rng)
	
	_rebuild_fog_of_war(day, floor_num)
	_update_hud_labels()
	_last_player_cell = Vector2i(9999, 9999)
	if player:
		_reveal_around_player(player.grid_pos)
	_redraw_maps()

func _update_dungeon_camera_zone() -> void:
	if not dungeon_zone or not dungeon_zone.has_node("CollisionShape2D"):
		return
	var col: CollisionShape2D = dungeon_zone.get_node("CollisionShape2D")
	if not (col.shape is RectangleShape2D):
		return
		
	var tiles_w := map_max.x - map_min.x + 1
	var tiles_h := map_max.y - map_min.y + 1
	col.shape.size = Vector2(tiles_w * 64, tiles_h * 64)
	
	var center_tile := Vector2(map_min.x + map_max.x + 1, map_min.y + map_max.y + 1) * 0.5
	dungeon_zone.position = center_tile * 64.0
	col.position = Vector2.ZERO

# --- LOGIKA FOG OF WAR ---

func _rebuild_fog_of_war(day: int, floor_num: int) -> void:
	for child in _fog_container.get_children():
		child.queue_free()
	_fog_sprites.clear()
	
	if InventoryManager:
		_explored = InventoryManager.get_explored_for_day_floor(day, floor_num)
	else:
		_explored = {}
		
	for x in range(map_min.x, map_max.x + 1):
		for y in range(map_min.y, map_max.y + 1):
			var cell := Vector2i(x, y)
			if _is_in_shop_safe_zone(cell):
				continue
			var spr := Sprite2D.new()
			spr.texture = _fog_texture
			spr.position = tile_map.map_to_local(cell)
			spr.modulate.a = 0.45 if _explored.has(cell) else 1.0
			_fog_container.add_child(spr)
			_fog_sprites[cell] = spr

func _reveal_around_player(center: Vector2i) -> void:
	var radius: int = InventoryManager.vision_radius if InventoryManager else 1
	
	for cell: Vector2i in _explored:
		if _fog_sprites.has(cell):
			_fog_sprites[cell].modulate.a = 0.45
			
	# Kwadratowy zasięg (Czebyszewa): dla radius=1 odsłania 3x3 wokół gracza (1 kratka w każdą stronę)
	for dx in range(-radius, radius + 1):
		for dy in range(-radius, radius + 1):
			var cell := Vector2i(center.x + dx, center.y + dy)
			if _is_in_shop_safe_zone(cell):
				continue
			if cell.x < map_min.x or cell.x > map_max.x or cell.y < map_min.y or cell.y > map_max.y:
				continue
			_explored[cell] = true
			if _fog_sprites.has(cell):
				_fog_sprites[cell].modulate.a = 0.0
				
	for child in get_children():
		if child is LootItem:
			child.visible = _explored.has(child.grid_pos) or _is_in_shop_safe_zone(child.grid_pos)

func _carve_room(rect: Rect2i) -> void:
	for x in range(rect.position.x, rect.end.x):
		for y in range(rect.position.y, rect.end.y):
			var cell := Vector2i(x, y)
			if not _is_in_shop_safe_zone(cell):
				_grid[cell] = SRC_FLOOR

func _carve_horizontal_tunnel(x1: int, x2: int, y: int) -> void:
	for x in range(mini(x1, x2), maxi(x1, x2) + 1):
		var cell := Vector2i(x, y)
		if not _is_in_shop_safe_zone(cell):
			_grid[cell] = SRC_FLOOR

func _carve_vertical_tunnel(y1: int, y2: int, x: int) -> void:
	for y in range(mini(y1, y2), maxi(y1, y2) + 1):
		var cell := Vector2i(x, y)
		if not _is_in_shop_safe_zone(cell):
			_grid[cell] = SRC_FLOOR

func _carve_corridor_around_shop(from: Vector2i, to: Vector2i, rng: RandomNumberGenerator) -> void:
	var safe_min_x := shop_safe_min.x - 1
	var safe_max_x := shop_safe_max.x + 1
	var safe_min_y := shop_safe_min.y - 1
	var safe_max_y := shop_safe_max.y + 1
	
	var crosses_x := (from.x <= safe_min_x and to.x >= safe_max_x) or (to.x <= safe_min_x and from.x >= safe_max_x)
	var crosses_y := (from.y <= safe_min_y and to.y >= safe_max_y) or (to.y <= safe_min_y and from.y >= safe_max_y)
	
	if crosses_x:
		var detour_y := safe_min_y - 2 if rng.randf() < 0.5 else safe_max_y + 2
		var mid := Vector2i(0, detour_y)
		_carve_l_corridor(from, mid, rng)
		_carve_l_corridor(mid, to, rng)
	elif crosses_y:
		var detour_x := safe_min_x - 2 if rng.randf() < 0.5 else safe_max_x + 2
		var mid := Vector2i(detour_x, 0)
		_carve_l_corridor(from, mid, rng)
		_carve_l_corridor(mid, to, rng)
	else:
		_carve_l_corridor(from, to, rng)

func _carve_l_corridor(a: Vector2i, b: Vector2i, rng: RandomNumberGenerator) -> void:
	if rng.randf() < 0.5:
		_carve_horizontal_tunnel(a.x, b.x, a.y)
		_carve_vertical_tunnel(a.y, b.y, b.x)
	else:
		_carve_vertical_tunnel(a.y, b.y, a.x)
		_carve_horizontal_tunnel(a.x, b.x, b.y)

func _populate_floor_loot(day: int, floor_num: int, rng: RandomNumberGenerator) -> void:
	for child in get_children():
		if child is LootItem:
			child.queue_free()
			
	if not loot_scene:
		return
		
	var saved_loot := InventoryManager.get_loot_for_day_floor(day, floor_num)
	
	if not InventoryManager.is_day_floor_generated(day, floor_num):
		var pool := _get_loot_pool_for_floor(floor_num)
		if pool.is_empty():
			return
			
		var floor_cells: Array[Vector2i] = []
		for cell: Vector2i in _grid:
			if _grid[cell] != SRC_FLOOR or _is_in_shop_safe_zone(cell):
				continue
			if player and player.grid_pos == cell:
				continue
			floor_cells.append(cell)
			
		for i in range(floor_cells.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp := floor_cells[i]
			floor_cells[i] = floor_cells[j]
			floor_cells[j] = tmp
			
		var count := mini(base_loot_count + (floor_num - 1) * 6, floor_cells.size())
		for i in range(count):
			var cell := floor_cells[i]
			var item: ItemData = pool[rng.randi_range(0, pool.size() - 1)]
			saved_loot[cell] = item
			
		InventoryManager.mark_day_floor_generated(day, floor_num)
		
	for cell: Vector2i in saved_loot:
		var item_data: ItemData = saved_loot[cell]
		if item_data == null:
			continue
		var loot_instance: LootItem = loot_scene.instantiate()
		loot_instance.item_data = item_data
		loot_instance.grid_pos = cell
		loot_instance.position = tile_map.map_to_local(cell)
		loot_instance.z_index = 5
		loot_instance.visible = _explored.has(cell)
		add_child(loot_instance)

func _get_loot_pool_for_floor(floor_num: int) -> Array[ItemData]:
	var all_dungeon := ItemDatabase.get_dungeon_loot_pool()
	var filtered: Array[ItemData] = []
	var max_val := 20 if floor_num == 1 else (45 if floor_num == 2 else 9999)
	for item in all_dungeon:
		if item.value <= max_val:
			filtered.append(item)
	return filtered if not filtered.is_empty() else all_dungeon

func _process(_delta: float) -> void:
	if player and player.grid_pos != _last_player_cell:
		_last_player_cell = player.grid_pos
		_reveal_around_player(player.grid_pos)
		_redraw_maps()
		if _warning_label and _is_in_shop_safe_zone(player.grid_pos):
			_warning_label.visible = false

# --- HUD (LEWY GÓRNY: EXP/PIĘTRO/UMIEJĘTNOŚCI, PRAWY GÓRNY: MAŁA MINIMAPA, TAB: DUŻA MAPA) ---

func _setup_hud_and_overlays() -> void:
	var canvas := CanvasLayer.new()
	canvas.layer = 40
	add_child(canvas)
	
	# 1. LEWY GÓRNY RÓG: EXP, Poziom, Wybór piętra i przycisk Drzewka Umiejętności
	var top_left_panel := PanelContainer.new()
	top_left_panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	top_left_panel.offset_left = 16
	top_left_panel.offset_top = 16
	top_left_panel.custom_minimum_size = Vector2(220, 0)
	top_left_panel.add_theme_stylebox_override("panel", _make_hud_panel_style())
	canvas.add_child(top_left_panel)
	
	var tl_vbox := VBoxContainer.new()
	tl_vbox.add_theme_constant_override("separation", 6)
	top_left_panel.add_child(tl_vbox)
	
	# Wiersz 1: Poziom (lewo) + EXP (środek) + Piętro (prawo)
	var header_row := HBoxContainer.new()
	header_row.add_theme_constant_override("separation", 8)
	tl_vbox.add_child(header_row)
	
	_hud_level_label = Label.new()
	_hud_level_label.add_theme_font_size_override("font_size", 14)
	_hud_level_label.add_theme_color_override("font_color", Color("#e8e8ec"))
	header_row.add_child(_hud_level_label)
	
	_hud_exp_label = Label.new()
	_hud_exp_label.add_theme_font_size_override("font_size", 11)
	_hud_exp_label.add_theme_color_override("font_color", Color("#9a9aa2"))
	_hud_exp_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud_exp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud_exp_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_row.add_child(_hud_exp_label)
	
	_hud_floor_label = Label.new()
	_hud_floor_label.add_theme_font_size_override("font_size", 13)
	_hud_floor_label.add_theme_color_override("font_color", Color("#c8c8d0"))
	header_row.add_child(_hud_floor_label)
	
	# Wiersz 2: Pasek postępu EXP (czerwony akcent)
	_hud_exp_bar = ProgressBar.new()
	_hud_exp_bar.custom_minimum_size = Vector2(0, 6)
	_hud_exp_bar.show_percentage = false
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.12, 0.12, 0.14, 0.75)
	bar_bg.set_corner_radius_all(3)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = Color("#c44545")
	bar_fill.set_corner_radius_all(3)
	_hud_exp_bar.add_theme_stylebox_override("background", bar_bg)
	_hud_exp_bar.add_theme_stylebox_override("fill", bar_fill)
	tl_vbox.add_child(_hud_exp_bar)
	
	# Wiersz 3: Przyciski pięter (< / >) + Umiejętności
	var controls_bar := HBoxContainer.new()
	controls_bar.add_theme_constant_override("separation", 6)
	tl_vbox.add_child(controls_bar)
	
	_floor_prev_btn = Button.new()
	_floor_prev_btn.text = " < "
	_floor_prev_btn.tooltip_text = "Poprzednie piętro"
	_floor_prev_btn.focus_mode = Control.FOCUS_NONE
	_style_hud_button(_floor_prev_btn)
	_floor_prev_btn.pressed.connect(func():
		InventoryManager.set_floor(InventoryManager.current_floor - 1)
	)
	controls_bar.add_child(_floor_prev_btn)
	
	_floor_next_btn = Button.new()
	_floor_next_btn.text = " > "
	_floor_next_btn.tooltip_text = "Następne piętro"
	_floor_next_btn.focus_mode = Control.FOCUS_NONE
	_style_hud_button(_floor_next_btn)
	_floor_next_btn.pressed.connect(func():
		InventoryManager.set_floor(InventoryManager.current_floor + 1)
	)
	controls_bar.add_child(_floor_next_btn)
	
	_skills_toggle_btn = Button.new()
	_skills_toggle_btn.text = "Umiejętności [K]"
	_skills_toggle_btn.focus_mode = Control.FOCUS_NONE
	_skills_toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_skills_style_normal = _style_hud_button(_skills_toggle_btn)
	_skills_style_highlight = _skills_style_normal.duplicate()
	_skills_style_highlight.border_color = Color("#c44545")
	_skills_style_highlight.bg_color = Color(0.24, 0.09, 0.09, 0.72)
	_skills_toggle_btn.pressed.connect(func(): _toggle_skill_tree())
	controls_bar.add_child(_skills_toggle_btn)
	
	# 2. PRAWY GÓRNY RÓG: Przycisk Menu
	var menu_btn := Button.new()
	menu_btn.text = "Menu"
	menu_btn.focus_mode = Control.FOCUS_NONE
	menu_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	menu_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	menu_btn.offset_right = -16
	menu_btn.offset_top = 16
	_style_hud_button(menu_btn)
	menu_btn.pressed.connect(_go_to_main_menu)
	canvas.add_child(menu_btn)
	
	# 3. PRAWY DOLNY RÓG: Minimapa zwijana do samego napisu Mapa [TAB] (tylko klawisz TAB)
	var minimap_panel := PanelContainer.new()
	minimap_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	minimap_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	minimap_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	minimap_panel.offset_right = -16
	minimap_panel.offset_bottom = -16
	minimap_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_panel.add_theme_stylebox_override("panel", _make_hud_panel_style())
	canvas.add_child(minimap_panel)
	
	var tr_vbox := VBoxContainer.new()
	tr_vbox.add_theme_constant_override("separation", 4)
	tr_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_panel.add_child(tr_vbox)
	
	_minimap_rect = TextureRect.new()
	_minimap_rect.custom_minimum_size = Vector2(132, 88)
	_minimap_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_minimap_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_minimap_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_minimap_rect.visible = (_map_mode == 1)
	tr_vbox.add_child(_minimap_rect)
	
	var map_hint := Label.new()
	map_hint.text = "Mapa [TAB]"
	map_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	map_hint.add_theme_font_size_override("font_size", 11)
	map_hint.add_theme_color_override("font_color", Color("#a0a0a8"))
	map_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr_vbox.add_child(map_hint)
	
	# 4. DUŻA MAPA POD KLAWISZEM TAB
	_full_map_overlay = ColorRect.new()
	_full_map_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_full_map_overlay.color = Color(0.0, 0.0, 0.0, 0.72)
	_full_map_overlay.visible = false
	canvas.add_child(_full_map_overlay)
	
	var map_center := CenterContainer.new()
	map_center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_full_map_overlay.add_child(map_center)
	
	var big_panel := PanelContainer.new()
	big_panel.add_theme_stylebox_override("panel", _make_hud_panel_style())
	map_center.add_child(big_panel)
	
	var big_vbox := VBoxContainer.new()
	big_vbox.add_theme_constant_override("separation", 8)
	big_panel.add_child(big_vbox)
	
	var big_title := Label.new()
	big_title.text = "MAPA LOCHU (Naciśnij TAB, aby zamknąć)"
	big_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big_title.add_theme_font_size_override("font_size", 16)
	big_vbox.add_child(big_title)
	
	_full_map_rect = TextureRect.new()
	_full_map_rect.custom_minimum_size = Vector2(460, 260)
	_full_map_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_full_map_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	big_vbox.add_child(_full_map_rect)
	
	# 5. DRZEWKO UMIEJĘTNOŚCI (SLIDERY)
	_setup_skill_tree_overlay(canvas)
	
	# 6. OSTRZEŻENIE O 22:00 (Dół-środek ekranu)
	_warning_label = Label.new()
	_warning_label.text = "UWAGA: Zbliża się północ! Wróć do sklepu!"
	_warning_label.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_warning_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_warning_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_warning_label.offset_bottom = -24
	_warning_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warning_label.add_theme_font_size_override("font_size", 18)
	_warning_label.add_theme_color_override("font_color", Color("#ff5c5c"))
	_warning_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_warning_label.add_theme_constant_override("outline_size", 4)
	_warning_label.visible = false
	canvas.add_child(_warning_label)
	
	# 7. EKRAN GAME OVER
	_setup_game_over_overlay(canvas)
	

func _setup_skill_tree_overlay(canvas: CanvasLayer) -> void:
	_skill_tree_overlay = ColorRect.new()
	_skill_tree_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_skill_tree_overlay.color = Color(0.0, 0.0, 0.0, 0.72)
	_skill_tree_overlay.visible = false
	canvas.add_child(_skill_tree_overlay)
	
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_skill_tree_overlay.add_child(center)
	
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(360, 220)
	panel.add_theme_stylebox_override("panel", _make_hud_panel_style())
	center.add_child(panel)
	
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)
	
	var header := Label.new()
	header.text = "DRZEWKO UMIEJĘTNOŚCI"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_font_size_override("font_size", 16)
	header.add_theme_color_override("font_color", Color("#e6c27a"))
	vbox.add_child(header)
	
	_skill_points_label = Label.new()
	_skill_points_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_skill_points_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(_skill_points_label)
	
	# Slider 1: Prędkość (czas za krok)
	_speed_value_label = Label.new()
	_speed_value_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_speed_value_label)
	
	_speed_slider = HSlider.new()
	_speed_slider.min_value = 0
	_speed_slider.max_value = InventoryManager.MAX_SPEED_LEVEL
	_speed_slider.step = 1
	_speed_slider.tick_count = InventoryManager.MAX_SPEED_LEVEL + 1
	_speed_slider.ticks_on_borders = true
	_speed_slider.focus_mode = Control.FOCUS_NONE
	_speed_slider.value_changed.connect(func(val: float):
		if not InventoryManager.set_speed_level(int(val)):
			_sync_skill_tree_ui()
	)
	vbox.add_child(_speed_slider)
	
	# Slider 2: Zasięg wzroku (Fog of War)
	_vision_value_label = Label.new()
	_vision_value_label.add_theme_font_size_override("font_size", 13)
	vbox.add_child(_vision_value_label)
	
	_vision_slider = HSlider.new()
	_vision_slider.min_value = InventoryManager.MIN_VISION_RADIUS
	_vision_slider.max_value = InventoryManager.MAX_VISION_RADIUS
	_vision_slider.step = 1
	_vision_slider.tick_count = InventoryManager.MAX_VISION_RADIUS - InventoryManager.MIN_VISION_RADIUS + 1
	_vision_slider.ticks_on_borders = true
	_vision_slider.focus_mode = Control.FOCUS_NONE
	_vision_slider.value_changed.connect(func(val: float):
		if not InventoryManager.set_vision_radius(int(val)):
			_sync_skill_tree_ui()
	)
	vbox.add_child(_vision_slider)
	
	var close_btn := Button.new()
	close_btn.text = "Zamknij [K]"
	close_btn.focus_mode = Control.FOCUS_NONE
	_style_hud_button(close_btn)
	close_btn.pressed.connect(func(): _toggle_skill_tree(false))
	vbox.add_child(close_btn)

func _setup_game_over_overlay(canvas: CanvasLayer) -> void:
	_game_over_overlay = ColorRect.new()
	_game_over_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game_over_overlay.color = Color(0.08, 0.0, 0.0, 0.82)
	_game_over_overlay.visible = false
	canvas.add_child(_game_over_overlay)
	
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_game_over_overlay.add_child(center)
	
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(380, 210)
	panel.add_theme_stylebox_override("panel", _make_hud_panel_style())
	center.add_child(panel)
	
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(vbox)
	
	var title := Label.new()
	title.text = "POCHŁONĘŁA CIĘ CIEMNOŚĆ"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color("#e06c75"))
	vbox.add_child(title)
	
	var desc := Label.new()
	desc.text = "Nie zdążyłeś wrócić do sklepu przed północą."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 14)
	desc.add_theme_color_override("font_color", Color("#dcd7ce"))
	vbox.add_child(desc)
	
	_game_over_stats_label = Label.new()
	_game_over_stats_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_game_over_stats_label.add_theme_font_size_override("font_size", 13)
	_game_over_stats_label.add_theme_color_override("font_color", Color("#e6c27a"))
	vbox.add_child(_game_over_stats_label)
	
	var restart_btn := Button.new()
	restart_btn.text = "Zagraj ponownie"
	restart_btn.focus_mode = Control.FOCUS_NONE
	_style_hud_button(restart_btn)
	restart_btn.pressed.connect(_on_restart_pressed)
	vbox.add_child(restart_btn)
	
	var go_menu_btn := Button.new()
	go_menu_btn.text = "Wróć do Menu"
	go_menu_btn.focus_mode = Control.FOCUS_NONE
	_style_hud_button(go_menu_btn)
	go_menu_btn.pressed.connect(_go_to_main_menu)
	vbox.add_child(go_menu_btn)

func _trigger_game_over() -> void:
	_is_game_over = true
	if InventoryManager:
		InventoryManager.items.clear()
		InventoryManager.inventory_changed.emit()
	_is_game_over = true
	if _warning_label:
		_warning_label.visible = false
	if _full_map_overlay:
		_full_map_overlay.visible = false
	if _skill_tree_overlay:
		_skill_tree_overlay.visible = false
	if _game_over_stats_label and InventoryManager:
		_game_over_stats_label.text = "Przetrwano dni: %d | Osiągnięty poziom: %d" % [
			_last_generated_day,
			InventoryManager.player_level
		]
	if _game_over_overlay:
		_game_over_overlay.visible = true
	_sync_player_input_lock()

func _on_restart_pressed() -> void:
	if InventoryManager and InventoryManager.has_method("reset_all"):
		InventoryManager.reset_all()
	if TimeManager and TimeManager.has_method("reset_time"):
		TimeManager.reset_time()
	get_tree().reload_current_scene()
	
func _go_to_main_menu() -> void:
	if main_menu_scene == "":
		push_warning("DungeonGenerator: Nie ustawiono ścieżki Main Menu Scene w Inspektorze!")
		return
	if TimeManager and TimeManager.has_method("set_realtime_mode"):
		TimeManager.set_realtime_mode(false)
	get_tree().change_scene_to_file(main_menu_scene)

func _make_hud_panel_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.06, 0.06, 0.07, 0.62)
	s.border_color = Color(0.45, 0.45, 0.48, 0.35)
	s.set_border_width_all(1)
	s.set_corner_radius_all(5)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	return s

func _style_hud_button(btn: Button) -> StyleBoxFlat:
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.12, 0.12, 0.14, 0.68)
	normal.border_color = Color(0.40, 0.40, 0.44, 0.45)
	normal.set_border_width_all(1)
	normal.set_corner_radius_all(4)
	normal.content_margin_left = 8
	normal.content_margin_right = 8
	normal.content_margin_top = 4
	normal.content_margin_bottom = 4
	
	var hover := normal.duplicate()
	hover.bg_color = Color(0.20, 0.14, 0.14, 0.82)
	hover.border_color = Color("#c44545")
	
	var pressed := normal.duplicate()
	pressed.bg_color = Color(0.10, 0.07, 0.07, 0.90)
	pressed.border_color = Color("#e05a5a")
	
	var disabled := normal.duplicate()
	disabled.bg_color = Color(0.08, 0.08, 0.10, 0.45)
	disabled.border_color = Color(0.25, 0.25, 0.28, 0.30)
	
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_color_override("font_color", Color("#e2e2e6"))
	btn.add_theme_color_override("font_disabled_color", Color("#5c5c64"))
	btn.add_theme_font_size_override("font_size", 13)
	return normal

func _sync_skill_tree_ui() -> void:
	if not InventoryManager or not _skill_points_label:
		return
	_skill_points_label.text = "Dostępne punkty umiejętności: %d" % InventoryManager.skill_points
	
	_speed_value_label.text = "Prędkość (Poz. %d/%d) — Koszt ruchu: %d min / krok" % [
		InventoryManager.speed_level,
		InventoryManager.MAX_SPEED_LEVEL,
		InventoryManager.get_step_time_minutes()
	]
	if _speed_slider:
		_speed_slider.set_value_no_signal(InventoryManager.speed_level)
		
	_vision_value_label.text = "Zasięg wzroku — %d kratki wokół postaci" % InventoryManager.vision_radius
	if _vision_slider:
		_vision_slider.set_value_no_signal(InventoryManager.vision_radius)

func _update_hud_labels() -> void:
	if not _hud_level_label or not InventoryManager:
		return
	var next_exp: int = InventoryManager.get_exp_for_next_level()
	_hud_level_label.text = "Poz. %d" % InventoryManager.player_level
	_hud_exp_label.text = "%d / %d EXP" % [InventoryManager.current_exp, next_exp]
	_hud_floor_label.text = "Piętro %d" % InventoryManager.current_floor
	
	if _hud_exp_bar:
		_hud_exp_bar.max_value = next_exp
		_hud_exp_bar.value = InventoryManager.current_exp
		
	if _skills_toggle_btn:
		var pts: int = InventoryManager.skill_points
		_skills_toggle_btn.text = "Umiejętności (%d) [K]" % pts
		_skills_toggle_btn.add_theme_stylebox_override(
			"normal",
			_skills_style_highlight if pts > 0 else _skills_style_normal
		)
	if _floor_prev_btn:
		_floor_prev_btn.disabled = InventoryManager.current_floor <= 1
	if _floor_next_btn:
		_floor_next_btn.disabled = InventoryManager.current_floor >= InventoryManager.player_level

func _redraw_maps() -> void:
	if _grid.is_empty():
		return
		
	var w := map_max.x - map_min.x + 1
	var h := map_max.y - map_min.y + 1
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	
	for x in range(w):
		for y in range(h):
			var cell := Vector2i(map_min.x + x, map_min.y + y)
			var col := Color(0.03, 0.03, 0.05, 1.0)
			if _is_in_shop_safe_zone(cell):
				col = Color(0.85, 0.65, 0.25, 1.0)
			elif _explored.has(cell):
				var src: int = _grid.get(cell, SRC_WALL)
				if src == SRC_FLOOR:
					col = Color(0.45, 0.48, 0.55, 1.0)
				elif src == SRC_DOOR_R_OUT or src == SRC_DOOR_L_OUT:
					col = Color(0.25, 0.85, 0.95, 1.0)
				else:
					col = Color(0.16, 0.16, 0.20, 1.0)
			img.set_pixel(x, y, col)
			
	if InventoryManager:
		for loot_cell: Vector2i in InventoryManager.spawned_world_loot:
			if not _explored.has(loot_cell):
				continue
			var lx := loot_cell.x - map_min.x
			var ly := loot_cell.y - map_min.y
			if lx >= 0 and lx < w and ly >= 0 and ly < h:
				img.set_pixel(lx, ly, Color(0.95, 0.9, 0.2, 1.0))
				
	if player:
		var px := player.grid_pos.x - map_min.x
		var py := player.grid_pos.y - map_min.y
		if px >= 0 and px < w and py >= 0 and py < h:
			img.set_pixel(px, py, Color(0.2, 1.0, 0.3, 1.0))
			
	var tex := ImageTexture.create_from_image(img)
	if _minimap_rect:
		_minimap_rect.texture = tex
	if _full_map_rect:
		_full_map_rect.texture = tex

func _is_walkable_floor(cell: Vector2i) -> bool:
	if _is_in_shop_safe_zone(cell):
		return false
	var t: int = _grid.get(cell, SRC_WALL)
	return t == SRC_FLOOR or t == SRC_DOOR_R_OUT or t == SRC_DOOR_L_OUT

# Zwraca Vector2i(source_id, alternative_tile_flags) dla danej kratki ściany
func _pick_wall_source_and_alt(cell: Vector2i) -> Vector2i:
	var n := _is_walkable_floor(cell + Vector2i(0, -1))
	var s := _is_walkable_floor(cell + Vector2i(0, 1))
	var w := _is_walkable_floor(cell + Vector2i(-1, 0))
	var e := _is_walkable_floor(cell + Vector2i(1, 0))

	var mask := (1 if n else 0) | (2 if s else 0) | (4 if w else 0) | (8 if e else 0)

	const FLIP_H := TileSetAtlasSource.TRANSFORM_FLIP_H
	const FLIP_V := TileSetAtlasSource.TRANSFORM_FLIP_V

	var solid: int = _wall_src.get("wall", SRC_WALL)
	var w_all: int = _wall_src.get("tile_all", solid)
	var w_lr: int = _wall_src.get("tile_left_right", solid)
	var w_ud: int = _wall_src.get("tile_up_down", solid)
	var w_d: int = _wall_src.get("tile_wall_down", solid)
	var w_dl: int = _wall_src.get("tile_wall_down_left", solid)
	var w_dlr: int = _wall_src.get("tile_wall_down_left_right", solid)
	var w_dlu: int = _wall_src.get("tile_wall_down_left_up", solid)
	var w_dr: int = _wall_src.get("tile_wall_down_right", solid)

	match mask:
		0:  return Vector2i(solid, 0)
		1:  return Vector2i(w_d, FLIP_V)
		2:  return Vector2i(w_d, 0)
		3:  return Vector2i(w_ud, 0)
		4:  return Vector2i(w_dl, 0)
		5:  return Vector2i(w_dl, FLIP_V)
		6:  return Vector2i(w_dl, 0)
		7:  return Vector2i(w_dlu, 0)
		8:  return Vector2i(w_dr, 0)
		9:  return Vector2i(w_dr, FLIP_V)
		10: return Vector2i(w_dr, 0)
		11: return Vector2i(w_dlu, FLIP_H)
		12: return Vector2i(w_lr, 0)
		13: return Vector2i(w_dlr, FLIP_V)
		14: return Vector2i(w_dlr, 0)
		15: return Vector2i(w_all, 0)

	return Vector2i(solid, 0)
