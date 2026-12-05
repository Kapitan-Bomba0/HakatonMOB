extends Control

@export var test_customer: CustomerData
@export var test_inventory: Array[ItemData] = []

@onready var customer_portrait: TextureRect = $CustomerPortrait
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
	_sync_time_mode()
	visibility_changed.connect(_sync_time_mode)
	
	drawer_open_x = inventory_drawer.position.x
	var local_screen_width: float = get_viewport_rect().size.x / scale.x
	drawer_closed_x = local_screen_width - 95.0
	inventory_drawer.position.x = drawer_closed_x
	
	refresh_inventory_ui()
	if test_customer:
		setup_customer(test_customer)

func _sync_time_mode() -> void:
	TimeManager.set_realtime_mode(is_visible_in_tree())

func _get_inventory() -> Array:
	var inv_mgr = get_node_or_null("/root/InventoryManager")
	if inv_mgr:
		if "inventory" in inv_mgr and inv_mgr.inventory.size() > 0:
			return inv_mgr.inventory
		elif "items" in inv_mgr and inv_mgr.items.size() > 0:
			return inv_mgr.items
	return test_inventory

func _on_toggle_button_pressed() -> void:
	is_drawer_open = !is_drawer_open
	var target_x = drawer_open_x if is_drawer_open else drawer_closed_x
	var tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(inventory_drawer, "position:x", target_x, 0.25)

func refresh_inventory_ui() -> void:
	var inv = _get_inventory()
	var slots = grid_container.get_children()
	for i in range(slots.size()):
		var btn = slots[i] as TextureButton
		if not btn:
			continue
			
		for conn in btn.pressed.get_connections():
			btn.pressed.disconnect(conn.callable)
			
		if i < inv.size() and inv[i] != null:
			btn.texture_normal = inv[i].icon
			btn.disabled = false
			btn.pressed.connect(_on_slot_pressed.bind(i))
		else:
			btn.texture_normal = null
			btn.disabled = true

func _on_slot_pressed(index: int) -> void:
	var inv = _get_inventory()
	if index >= inv.size():
		return
	var item = inv[index]
	if item in offered_items:
		return
		
	offered_items.append(item)
	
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

func setup_customer(customer: CustomerData) -> void:
	test_customer = customer
	offered_items.clear()
	for child in player_offer_container.get_children():
		child.queue_free()
		
	trade_button.disabled = true
	dialog_bubble.visible = false
	if customer.offered_item:
		customer_offer_icon.texture = customer.offered_item.icon
		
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
	
	dialog_bubble.visible = true
	dialog_text.text = customer.dialogue_greeting
	_recalculate_trade()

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

func _on_trade_button_pressed() -> void:
	var inv = _get_inventory()
	
	for item in offered_items:
		inv.erase(item)
	if test_customer.offered_item:
		inv.append(test_customer.offered_item)
		
	var inv_mgr = get_node_or_null("/root/InventoryManager")
	if inv_mgr and inv_mgr.has_signal("inventory_changed"):
		inv_mgr.inventory_changed.emit()
		
	offered_items.clear()
	for child in player_offer_container.get_children():
		child.queue_free()
		
	customer_offer_icon.texture = null
	dialog_text.text = "Dobry interes! Dzięki."
	trade_button.disabled = true
	refresh_inventory_ui()

func _on_leave_button_pressed() -> void:
	TimeManager.set_realtime_mode(false)
	get_tree().change_scene_to_file("res://scenes/world/map.tscn")
