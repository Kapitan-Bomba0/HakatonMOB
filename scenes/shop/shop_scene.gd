extends Control

@export var test_customer: CustomerData
## Ścieżka do pliku JSON z bazą przedmiotów (używana tylko do testów F6, gdy plecak w lochu jest pusty)
@export_file("*.json") var items_json_path: String = "res://data/items.json"

@onready var customer_portrait: TextureRect = $CustomerPortrait
@onready var dialog_bubble: Control = $DialogBubble
@onready var dialog_text: RichTextLabel = $DialogBubble/DialogText
@onready var inventory_drawer: Control = $InventoryDrawer
@onready var grid_container: GridContainer = $InventoryDrawer/ScrollContainer/GridContainer
@onready var customer_offer_icon: TextureRect = $TradeZone/CustomerOfferSlot
@onready var player_offer_container: HBoxContainer = $TradeZone/PlayerOfferSlots
@onready var trade_button: Button = $TradeButton
@onready var refuse_button: Button = $RefuseButton
@onready var value_label: Label = $TradeZone/ValueLabel

var is_drawer_open: bool = false
var drawer_closed_x: float
var drawer_open_x: float
var offered_items: Array[ItemData] = []
var all_database_items: Array[ItemData] = []

func _ready() -> void:
	_sync_time_mode()
	visibility_changed.connect(_sync_time_mode)
	
	drawer_open_x = inventory_drawer.position.x
	var local_screen_width: float = get_viewport_rect().size.x / scale.x
	drawer_closed_x = local_screen_width - 95.0
	inventory_drawer.position.x = drawer_closed_x
	
	_load_items_database()
	
	var inv_mgr = get_node_or_null("/root/InventoryManager")
	if inv_mgr:
		if not inv_mgr.inventory_changed.is_connected(refresh_inventory_ui):
			inv_mgr.inventory_changed.connect(refresh_inventory_ui)
		# Tylko do testów F6, gdy plecak jest pusty:
		if inv_mgr.items.is_empty():
			for item in all_database_items:
				inv_mgr.add_item(item, 1)
			
	refresh_inventory_ui()
	if test_customer:
		setup_customer(test_customer)

<<<<<<< Updated upstream
func _sync_time_mode() -> void:
	TimeManager.set_realtime_mode(is_visible_in_tree())

func _get_inventory() -> Array:
=======
func _load_items_database() -> void:
	all_database_items.clear()
	if not FileAccess.file_exists(items_json_path):
		push_error("BŁĄD: Nie znaleziono pliku JSON pod ścieżką: " + items_json_path)
		return
	var file = FileAccess.open(items_json_path, FileAccess.READ)
	var parsed = JSON.parse_string(file.get_as_text())
	if parsed == null:
		push_error("BŁĄD: Plik JSON ma błąd składni (sprawdź przecinki i nawiasy)!")
		return
	if typeof(parsed) == TYPE_DICTIONARY and parsed.has("items"):
		for entry in parsed["items"]:
			all_database_items.append(ItemData.from_dict(entry))
		print("Załadowano przedmiotów z bazy: ", all_database_items.size())

func _load_debug_items_from_json(inv_mgr: Node) -> void:
	if not FileAccess.file_exists(items_json_path):
		return
	var file = FileAccess.open(items_json_path, FileAccess.READ)
	var parsed = JSON.parse_string(file.get_as_text())
	if typeof(parsed) == TYPE_DICTIONARY and parsed.has("items"):
		for entry in parsed["items"]:
			var item := ItemData.from_dict(entry)
			inv_mgr.add_item(item, 1)

func _get_inventory() -> Array[ItemData]:
>>>>>>> Stashed changes
	var inv_mgr = get_node_or_null("/root/InventoryManager")
	if inv_mgr:
		return inv_mgr.items
	return []

func _on_toggle_button_pressed() -> void:
	is_drawer_open = !is_drawer_open
	var target_x = drawer_open_x if is_drawer_open else drawer_closed_x
	var tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(inventory_drawer, "position:x", target_x, 0.25)

func refresh_inventory_ui() -> void:
	# Czyścimy stare sloty i generujemy dokładnie tyle, ile jest zebranych przedmiotów
	for child in grid_container.get_children():
		child.queue_free()
		
	var inv = _get_inventory()
	for i in range(inv.size()):
		var item: ItemData = inv[i]
		if item == null:
			continue
			
		var btn := TextureButton.new()
		btn.texture_normal = item.icon
		btn.ignore_texture_size = true
		btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		btn.custom_minimum_size = Vector2(52, 52)
		# Pozwala przewijać ScrollContainer kółkiem myszy nawet nad przyciskiem
		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		btn.tooltip_text = "%s (%s)\nWartość: %d\n%s" % [item.item_name, item.category, item.value, item.description]
		
		if item in offered_items:
			btn.disabled = true
			btn.modulate = Color(1, 1, 1, 0.4)
			
		btn.pressed.connect(_on_slot_pressed.bind(item, btn))
		grid_container.add_child(btn)

func _on_slot_pressed(item: ItemData, source_btn: TextureButton) -> void:
	if item in offered_items:
		return
		
	offered_items.append(item)
	source_btn.disabled = true
	source_btn.modulate = Color(1, 1, 1, 0.4)
	
	var offer_btn = TextureButton.new()
	offer_btn.texture_normal = item.icon
	offer_btn.ignore_texture_size = true
	offer_btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	offer_btn.custom_minimum_size = Vector2(48, 48)
	offer_btn.tooltip_text = "%s (Wartość: %d) - kliknij, aby zdjąć" % [item.item_name, item.value]
	offer_btn.pressed.connect(func():
		offered_items.erase(item)
		offer_btn.queue_free()
		refresh_inventory_ui()
		_recalculate_trade()
	)
	player_offer_container.add_child(offer_btn)
	_recalculate_trade()

func setup_customer(customer: CustomerData) -> void:
	test_customer = customer
	offered_items.clear()
	for child in player_offer_container.get_children():
		child.queue_free()
		
	# 1. Losujemy przedmiot niedostępny w lochu (spawn_in_dungeon == false) i ustawiamy jego wartość
	var shop_exclusive_items = all_database_items.filter(func(i): return not i.spawn_in_dungeon)
	var pool = shop_exclusive_items if not shop_exclusive_items.is_empty() else all_database_items
	
	if not pool.is_empty():
		var random_item: ItemData = pool.pick_random()
		customer.offered_item = random_item
		customer.required_value = random_item.value
		customer.dialogue_greeting = "Witaj! Mam na wymianę: %s. Co zaproponujesz?" % random_item.item_name
		
	# 2. Na czas wejścia chowamy dymek, ofertę na blacie i blokujemy przyciski
	trade_button.disabled = true
	refuse_button.disabled = true
	dialog_bubble.visible = false
	customer_offer_icon.texture = null
	customer_offer_icon.visible = false
	if value_label:
		value_label.text = ""
		
	# 3. Animacja wejścia NPC-a zza lewego słupa na środek lady
	var target_pos: Vector2 = customer_portrait.position
	var base_y: float = target_pos.y
	customer_portrait.position.x = -customer_portrait.size.x - 50.0
	
	var move_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	move_tween.tween_property(customer_portrait, "position:x", target_pos.x, 0.8)
	
	var step_tween = create_tween().set_loops(4)
	step_tween.tween_property(customer_portrait, "position:y", base_y - 10.0, 0.1)
	step_tween.tween_property(customer_portrait, "position:y", base_y, 0.1)
	
	await move_tween.finished
	customer_portrait.position = target_pos
	
	# 4. Po zatrzymaniu się NPC wita gracza i kładzie wylosowany przedmiot na ladzie
	dialog_bubble.visible = true
	dialog_text.text = customer.dialogue_greeting
	refuse_button.disabled = false
	
	if customer.offered_item and customer.offered_item.icon:
		customer_offer_icon.texture = customer.offered_item.icon
		customer_offer_icon.visible = true
		customer_offer_icon.tooltip_text = "%s\nWartość: %d\n%s" % [
			customer.offered_item.item_name,
			customer.offered_item.value,
			customer.offered_item.description
		]
		# Delikatna animacja położenia przedmiotu na ladzie
		customer_offer_icon.scale = Vector2(0.5, 0.5)
		var item_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		item_tween.tween_property(customer_offer_icon, "scale", Vector2(1.0, 1.0), 0.25)
		
	_recalculate_trade()

func _recalculate_trade() -> void:
	if not test_customer:
		return
		
	var total = 0
	for item in offered_items:
		var val = item.value
		if item.category == test_customer.wanted_category:
			val = int(val * 1.5)
		total += val
		
	if value_label:
		value_label.text = "Oferta: %d / %d" % [total, test_customer.required_value]
		if total >= test_customer.required_value:
			value_label.modulate = Color("#7ed957")
		else:
			value_label.modulate = Color("#e06c75")
	
	if offered_items.is_empty():
		dialog_text.text = test_customer.dialogue_greeting
	elif total < test_customer.required_value:
		dialog_text.text = "Za mało... Dołóż coś jeszcze."
	else:
		dialog_text.text = "To wystarczy. Dobijmy targu!"
		
	trade_button.disabled = total < test_customer.required_value

func _on_trade_button_pressed() -> void:
	var inv_mgr = get_node_or_null("/root/InventoryManager")
	if inv_mgr:
		for item in offered_items:
			inv_mgr.remove_item(item, 1)
		if test_customer.offered_item:
			inv_mgr.add_item(test_customer.offered_item, 1)
		
	offered_items.clear()
	for child in player_offer_container.get_children():
		child.queue_free()
		
	customer_offer_icon.texture = null
	customer_offer_icon.visible = false
	if value_label:
		value_label.text = ""
		
	dialog_text.text = "Dobry interes! Dzięki."
	trade_button.disabled = true
	refuse_button.disabled = true
	refresh_inventory_ui()
	
	await get_tree().create_timer(1.0).timeout
	dialog_bubble.visible = false
	if customer_portrait:
		var exit_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		exit_tween.tween_property(customer_portrait, "position:x", -customer_portrait.size.x - 50.0, 0.6)

func _on_refuse_button_pressed() -> void:
	if not test_customer:
		return
		
	offered_items.clear()
	for child in player_offer_container.get_children():
		child.queue_free()
		
	customer_offer_icon.texture = null
	customer_offer_icon.visible = false
	trade_button.disabled = true
	refuse_button.disabled = true
	if value_label:
		value_label.text = ""
		
	dialog_text.text = "Nie to nie. Tylko marnujesz mój czas..."
	refresh_inventory_ui()
	
	await get_tree().create_timer(0.8).timeout
	dialog_bubble.visible = false
	if customer_portrait:
		var exit_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		exit_tween.tween_property(customer_portrait, "position:x", -customer_portrait.size.x - 50.0, 0.6)

func _on_leave_button_pressed() -> void:
	TimeManager.set_realtime_mode(false)
	get_tree().change_scene_to_file("res://scenes/world/map.tscn")
