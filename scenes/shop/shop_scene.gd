extends Control

@export var test_customer: CustomerData
@export var test_inventory: Array[ItemData] = []

@onready var customer_portrait: TextureRect = $CustomerPortrait # Zmień nazwę, jeśli w drzewie sceny nazywa się inaczej!
@onready var dialog_bubble: Control = $DialogBubble
@onready var dialog_text: RichTextLabel = $DialogBubble/DialogText
@onready var inventory_drawer: Control = $InventoryDrawer
@onready var grid_container: GridContainer = $InventoryDrawer/GridContainer
@onready var customer_offer_icon: TextureRect = $TradeZone/CustomerOfferSlot
@onready var player_offer_container: HBoxContainer = $TradeZone/PlayerOfferSlots
@onready var trade_button: Button = $TradeButton

var is_drawer_open: bool = false
var drawer_closed_x: float
var drawer_open_x: float
var offered_items: Array[ItemData] = []

func _ready() -> void:
	drawer_open_x = inventory_drawer.position.x
	var local_screen_width: float = get_viewport_rect().size.x / scale.x
	# Chowa ciało szuflady dokładnie za wewnętrzną krawędzią prawej belki (ok. 95 px od prawej)
	drawer_closed_x = local_screen_width - 95.0
	inventory_drawer.position.x = drawer_closed_x
	
	refresh_inventory_ui()
	if test_customer:
		setup_customer(test_customer)

# Pobiera ekwipunek Maksa (jeśli coś zebrał), a jak jest pusty -> bierze Twój test_inventory
func _get_inventory() -> Array:
	var inv_mgr = get_node_or_null("/root/InventoryManager")
	if inv_mgr:
		if "inventory" in inv_mgr and inv_mgr.inventory.size() > 0:
			return inv_mgr.inventory
		elif "items" in inv_mgr and inv_mgr.items.size() > 0:
			return inv_mgr.items
	return test_inventory

# Guzik "<" do wysuwania/chowania ekwipunku
func _on_toggle_button_pressed() -> void:
	is_drawer_open = !is_drawer_open
	var target_x = drawer_open_x if is_drawer_open else drawer_closed_x
	var tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(inventory_drawer, "position:x", target_x, 0.25)

# Rysuje ikony przedmiotów w slotach szuflady
func refresh_inventory_ui() -> void:
	var inv = _get_inventory()
	var slots = grid_container.get_children()
	for i in range(slots.size()):
		var btn = slots[i] as TextureButton
		if not btn:
			continue
			
		# Czyścimy stare połączenia guzika, żeby nie dublowały kliknięć po wymianie
		for conn in btn.pressed.get_connections():
			btn.pressed.disconnect(conn.callable)
			
		if i < inv.size() and inv[i] != null:
			btn.texture_normal = inv[i].icon
			btn.disabled = false
			btn.pressed.connect(_on_slot_pressed.bind(i))
		else:
			btn.texture_normal = null
			btn.disabled = true

# Kliknięcie przedmiotu w szufladzie -> kładzie go na ladę
func _on_slot_pressed(index: int) -> void:
	var inv = _get_inventory()
	if index >= inv.size():
		return
	var item = inv[index]
	if item in offered_items:
		return
		
	offered_items.append(item)
	
	# Tworzymy guzik na ladzie - kliknięcie w niego zdejmie przedmiot ze stołu!
	var offer_btn = TextureButton.new()
	offer_btn.texture_normal = item.icon
	offer_btn.ignore_texture_size = true
	offer_btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	offer_btn.custom_minimum_size = Vector2(48, 48)
	offer_btn.pressed.connect(func():
		offered_items.erase(item)
		offer_btn.queue_free()
		_recalculate_trade()
	)
	player_offer_container.add_child(offer_btn)
	_recalculate_trade()

# Ustawia naszego jednego NPC-a na starcie
func setup_customer(customer: CustomerData) -> void:
	test_customer = customer
	offered_items.clear()
	for child in player_offer_container.get_children():
		child.queue_free()
		
	# 1. Blokujemy guziki i chowamy dymek na czas wejścia NPC-a
	trade_button.disabled = true
	dialog_bubble.visible = false
	if customer.offered_item:
		customer_offer_icon.texture = customer.offered_item.icon
		
	# 2. Zapamiętujemy docelową pozycję ze sceny (środek) i przesuwamy NPC-a poza lewą krawędź
	var target_pos: Vector2 = customer_portrait.position
	var base_y: float = target_pos.y
	customer_portrait.position.x = -customer_portrait.size.x - 50.0
	
	# 3. Płynny przejazd z lewej strony na środek (0.8 sekundy)
	var move_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	move_tween.tween_property(customer_portrait, "position:x", target_pos.x, 0.8)
	
	# 4. Opcjonalny efekt "kroków" (delikatne podskakiwanie góra-dół w trakcie marszu)
	var step_tween = create_tween().set_loops(4)
	step_tween.tween_property(customer_portrait, "position:y", base_y - 10.0, 0.1)
	step_tween.tween_property(customer_portrait, "position:y", base_y, 0.1)
	
	# 5. Czekamy, aż NPC dojdzie na środek, a potem pokazujemy dymek i witamy gracza
	await move_tween.finished
	customer_portrait.position = target_pos # Upewniamy się, że stoi równo na miejscu
	
	dialog_bubble.visible = true
	dialog_text.text = customer.dialogue_greeting
	_recalculate_trade()
# Przelicza wartość przedmiotów na ladzie i zmienia tekst w dymku
func _recalculate_trade() -> void:
	if not test_customer:
		return
		
	var total = 0
	for item in offered_items:
		var val = item.base_value
		if item.category == test_customer.wanted_category:
			val = int(val * 1.5)
		total += val
		
	if offered_items.is_empty():
		dialog_text.text = test_customer.dialogue_greeting
	elif total < test_customer.required_value:
		dialog_text.text = "Za mało... Dołóż coś jeszcze."
	else:
		dialog_text.text = "To wystarczy. Dobijmy targu!"
		
	trade_button.disabled = total < test_customer.required_value

# Kliknięcie guzika "Wymień"
func _on_trade_button_pressed() -> void:
	var inv = _get_inventory()
	
	# Zabieramy przedmioty gracza, dajemy przedmiot NPC-a
	for item in offered_items:
		inv.erase(item)
	if test_customer.offered_item:
		inv.append(test_customer.offered_item)
		
	offered_items.clear()
	for child in player_offer_container.get_children():
		child.queue_free()
		
	# Czyścimy ofertę NPC-a, bo już ją oddał
	customer_offer_icon.texture = null
	dialog_text.text = "Dobry interes! Dzięki."
	trade_button.disabled = true
	refresh_inventory_ui()

# Kliknięcie guzika "Odejdź od lady"
func _on_leave_button_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/world/map.tscn")
