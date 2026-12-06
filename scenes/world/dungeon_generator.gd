class_name DungeonGenerator
extends Node

@export var tile_map: TileMapLayer
@export var loot_scene: PackedScene
@export var player: Player
@export var dungeon_zone: Area2D

# Powiększony świat: x od -36 do 35 (72 kafelki), y od -24 do 23 (48 kafelków)
@export var map_min: Vector2i = Vector2i(-36, -24)
@export var map_max: Vector2i = Vector2i(35, 23)

# Strefa ochronna bazy sklepu — generator jej NIE DOTYKA i jest zawsze odkryta
@export var shop_safe_min: Vector2i = Vector2i(-6, -4)
@export var shop_safe_max: Vector2i = Vector2i(5, 3)

@export var base_loot_count: int = 38

# ID źródeł z TileSet_64x64 w map.tscn
const SRC_FLOOR := 1
const SRC_WALL := 2
const SRC_DOOR_R_OUT := 5
const SRC_DOOR_L_OUT := 5

var _grid: Dictionary = {}
var _explored: Dictionary = {} # Vector2i -> true (odkryte w tym dniu/piętrze)
var _fog_sprites: Dictionary = {} # Vector2i -> Sprite2D (kafelki mgły w świecie)
var _fog_container: Node2D
var _fog_texture: ImageTexture

var _minimap_rect: TextureRect
var _hud_info_label: Label
var _floor_prev_btn: Button
var _floor_next_btn: Button
var _last_player_cell: Vector2i = Vector2i(9999, 9999)

var _last_generated_day: int = -1
var _last_generated_floor: int = -1

func _ready() -> void:
	if not tile_map:
		tile_map = get_parent().get_node_or_null("TileMapLayer")
	if not player:
		player = get_parent().get_node_or_null("player")
	if not dungeon_zone:
		dungeon_zone = get_parent().get_node_or_null("camera_zones/dungeon")
	if not loot_scene and ResourceLoader.exists("res://scenes/world/loot_item.tscn"):
		loot_scene = load("res://scenes/world/loot_item.tscn")

	_init_fog_resources()
	_setup_minimap_hud()
	if TimeManager and TimeManager.has_signal("time_changed"):
		TimeManager.time_changed.connect(_on_time_changed)
	if InventoryManager:
		InventoryManager.progression_changed.connect(_on_progression_changed)
		
	generate_for_current_state()

func _init_fog_resources() -> void:
	_fog_container = Node2D.new()
	_fog_container.name = "FogOfWarLayer"
	_fog_container.z_index = 20 # Nad podłogą, ścianami i lootem, pod HUD-em
	add_child(_fog_container)
	
	# Tekstura 64x64 px w kolorze głębokiej czerni
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.03, 0.03, 0.05, 1.0))
	_fog_texture = ImageTexture.create_from_image(img)

func _is_in_shop_safe_zone(cell: Vector2i) -> bool:
	return (
		cell.x >= shop_safe_min.x and cell.x <= shop_safe_max.x and
		cell.y >= shop_safe_min.y and cell.y <= shop_safe_max.y
	)

func _on_time_changed(_formatted: String, _total_minutes: int) -> void:
	var day: int = TimeManager.get_day()
	if day != _last_generated_day:
		generate_for_current_state()

func _on_progression_changed(_lvl: int, _exp: int, _next_exp: int, flr: int) -> void:
	_update_hud_labels()
	if flr != _last_generated_floor:
		generate_for_current_state()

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
	
	# 1. Wypełniamy ścianami obszar poza strefą sklepu
	for x in range(map_min.x, map_max.x + 1):
		for y in range(map_min.y, map_max.y + 1):
			var cell := Vector2i(x, y)
			if not _is_in_shop_safe_zone(cell):
				_grid[cell] = SRC_WALL
				
	# 2. Pokoje wejściowe po prawej (od x=7) i po lewej (do x=-8)
	var right_entry := Rect2i(7, -2, 6, 5)
	var left_entry := Rect2i(-13, -2, 6, 5)
	var rooms: Array[Rect2i] = [right_entry, left_entry]
	_carve_room(right_entry)
	_carve_room(left_entry)
	
	# 3. Więcej pokoi na powiększonej mapie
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
			
	# 4. Korytarze łączące pokoje oraz obwodowe połączenia lewo-prawo
	for i in range(1, rooms.size()):
		_carve_corridor_around_shop(rooms[i - 1].get_center(), rooms[i].get_center(), rng)
		
	var top_y := rng.randi_range(map_min.y + 3, shop_safe_min.y - 4)
	var bot_y := rng.randi_range(shop_safe_max.y + 4, map_max.y - 3)
	_carve_horizontal_tunnel(-14, 13, top_y)
	_carve_horizontal_tunnel(-14, 13, bot_y)
	_carve_vertical_tunnel(top_y, bot_y, -14)
	_carve_vertical_tunnel(top_y, bot_y, 13)
	
	# 5. Drzwi teleportujące w lochu
	_grid[Vector2i(7, 0)] = SRC_DOOR_R_OUT
	_grid[Vector2i(-8, 0)] = SRC_DOOR_L_OUT
	
	# 6. Wpisujemy siatkę do TileMapLayer
	for cell: Vector2i in _grid:
		if not _is_in_shop_safe_zone(cell):
			tile_map.set_cell(cell, _grid[cell], Vector2i.ZERO)
			
	_update_dungeon_camera_zone()
	_populate_floor_loot(day, floor_num, rng)
	
	# 7. Budujemy warstwę mgły wojny dla tego dnia/piętra
	_rebuild_fog_of_war(day, floor_num)
	_update_hud_labels()
	_last_player_cell = Vector2i(9999, 9999)
	if player:
		_reveal_around_player(player.grid_pos)
	_redraw_minimap()

func _update_dungeon_camera_zone() -> void:
	if not dungeon_zone or not dungeon_zone.has_node("CollisionShape2D"):
		return
	var col: CollisionShape2D = dungeon_zone.get_node("CollisionShape2D")
	if not (col.shape is RectangleShape2D):
		return
		
	var tiles_w := map_max.x - map_min.x + 1 # 72 kafelki = 4608 px
	var tiles_h := map_max.y - map_min.y + 1 # 48 kafelków = 3072 px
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
	var radius: int = InventoryManager.vision_radius if InventoryManager else 3
	var r_sq := radius * radius
	
	# Najpierw przyciemniamy wcześniej odkryte kafelki do półmroku (pamięć mapy)
	for cell: Vector2i in _explored:
		if _fog_sprites.has(cell):
			_fog_sprites[cell].modulate.a = 0.45
			
	# Odkrywamy okrąg o promieniu `vision_radius` wokół gracza
	for dx in range(-radius, radius + 1):
		for dy in range(-radius, radius + 1):
			if dx * dx + dy * dy > r_sq:
				continue
			var cell := Vector2i(center.x + dx, center.y + dy)
			if _is_in_shop_safe_zone(cell):
				continue
			if cell.x < map_min.x or cell.x > map_max.x or cell.y < map_min.y or cell.y > map_max.y:
				continue
			_explored[cell] = true
			if _fog_sprites.has(cell):
				_fog_sprites[cell].modulate.a = 0.0 # Pełna widoczność w zasięgu wzroku
				
	# Ukrywamy loot leżący w całkowicie nieodkrytej mgle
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
		_redraw_minimap()

func _setup_minimap_hud() -> void:
	var canvas := CanvasLayer.new()
	canvas.layer = 40
	add_child(canvas)
	
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_left = -16
	panel.offset_top = 16
	panel.offset_right = -16
	panel.offset_bottom = 16
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(panel)
	
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(margin)
	
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	margin.add_child(vbox)
	
	_hud_info_label = Label.new()
	_hud_info_label.add_theme_font_size_override("font_size", 14)
	vbox.add_child(_hud_info_label)
	
	var floor_bar := HBoxContainer.new()
	floor_bar.add_theme_constant_override("separation", 4)
	vbox.add_child(floor_bar)
	
	_floor_prev_btn = Button.new()
	_floor_prev_btn.text = "< Piętro"
	_floor_prev_btn.focus_mode = Control.FOCUS_NONE
	_floor_prev_btn.pressed.connect(func():
		InventoryManager.set_floor(InventoryManager.current_floor - 1)
	)
	floor_bar.add_child(_floor_prev_btn)
	
	_floor_next_btn = Button.new()
	_floor_next_btn.text = "Piętro >"
	_floor_next_btn.focus_mode = Control.FOCUS_NONE
	_floor_next_btn.pressed.connect(func():
		InventoryManager.set_floor(InventoryManager.current_floor + 1)
	)
	floor_bar.add_child(_floor_next_btn)
	
	_minimap_rect = TextureRect.new()
	_minimap_rect.custom_minimum_size = Vector2(180, 120)
	_minimap_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_minimap_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_minimap_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_minimap_rect)

func _update_hud_labels() -> void:
	if not _hud_info_label or not InventoryManager:
		return
	_hud_info_label.text = "Poz. %d (EXP: %d/%d) | Piętro: %d" % [
		InventoryManager.player_level,
		InventoryManager.current_exp,
		InventoryManager.get_exp_for_next_level(),
		InventoryManager.current_floor
	]
	if _floor_prev_btn:
		_floor_prev_btn.disabled = InventoryManager.current_floor <= 1
	if _floor_next_btn:
		_floor_next_btn.disabled = InventoryManager.current_floor >= InventoryManager.player_level

func _redraw_minimap() -> void:
	if not _minimap_rect or _grid.is_empty():
		return
		
	var w := map_max.x - map_min.x + 1
	var h := map_max.y - map_min.y + 1
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	
	for x in range(w):
		for y in range(h):
			var cell := Vector2i(map_min.x + x, map_min.y + y)
			var col := Color(0.03, 0.03, 0.05, 1.0) # Nieodkryta mgła na minimapie
			if _is_in_shop_safe_zone(cell):
				col = Color(0.85, 0.65, 0.25, 1.0)
			elif _explored.has(cell):
				var src: int = _grid.get(cell, SRC_WALL)
				if src == SRC_FLOOR:
					col = Color(0.45, 0.48, 0.55, 1.0)
				elif src == SRC_DOOR_R_OUT or src == SRC_DOOR_L_OUT:
					col = Color(0.25, 0.85, 0.95, 1.0)
				else:
					col = Color(0.16, 0.16, 0.20, 1.0) # Odkryta ściana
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
			
	_minimap_rect.texture = ImageTexture.create_from_image(img)
