extends Control

@export var test_customer: CustomerData
@export var fallback_inventory: Array[ItemData] = []

@onready var inventory_drawer: Control = $InventoryDrawer
@onready var grid_container: GridContainer = $InventoryDrawer/GridContainer
@onready var dialog_text: RichTextLabel = $DialogBubble/DialogText
@onready var customer_offer_icon: TextureRect = $TradeZone/CustomerOfferSlot
@onready var player_offer_container: HBoxContainer = $TradeZone/PlayerOfferSlots
@onready var trade_button: Button = $TradeButton

var is_drawer_open: bool = false
var drawer_closed_x: float
var drawer_open_x: float
var offered_items: Array[ItemData] = []

func _ready() -> void:
	drawer_open_x = inventory_drawer.position.x
	drawer_closed_x = get_viewport_rect().size.x - 20.0
	inventory_drawer.position.x = drawer_closed_x
	
	refresh_inventory_ui()
	if test_customer:
		setup_customer(test_customer)

func _get_active_inventory() -> Array:
	if Engine.has_singleton("InventoryManager") or get_node_or_null("/root/InventoryManager"):
		var inv_mgr = get_node("/root/InventoryManager")
		if "inventory" in inv_mgr and inv_mgr.inventory.size() > 0:
			return inv_mgr.inventory
		elif "items" in inv_mgr and inv_mgr.items.size() > 0:
			return inv_mgr.items
	return fallback_inventory

func _on_toggle_button_pressed() -> void:
	is_drawer_open = !is_drawer_open
	var target_x = drawer_open_x if is_drawer_open else drawer_closed_x
	var tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(inventory_drawer, "position:x", target_x, 0.25)

func refresh_inventory_ui() -> void:
	var inv = _get_active_inventory()
	var slots = grid_container.get_children()
	for i in range(slots.size()):
		var btn = slots[i] as TextureButton
		if not btn:
			continue
		if i < inv.size() and inv[i] != null:
			btn.texture_normal = inv[i].icon
			btn.disabled = false
			if not btn.pressed.is_connected(_on_slot_pressed):
				btn.pressed.connect(_on_slot_pressed.bind(i))
		else:
			btn.texture_normal = null
			btn.disabled = true

func _on_slot_pressed(index: int) -> void:
	var inv = _get_active_inventory()
	if index >= inv.size():
		return
	var item = inv[index]
	if item in offered_items:
		return
		
	offered_items.append(item)
	var icon = TextureRect.new()
	icon.texture = item.icon
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.custom_minimum_size = Vector2(48, 48)
	player_offer_container.add_child(icon)
	_recalculate_trade()

func setup_customer(customer: CustomerData) -> void:
	test_customer = customer
	offered_items.clear()
	for c in player_offer_container.get_children():
		c.queue_free()
	dialog_text.text = customer.dialogue_greeting
	if customer.offered_item:
		customer_offer_icon.texture = customer.offered_item.icon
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
	var inv = _get_active_inventory()
	for item in offered_items:
		inv.erase(item)
	if test_customer.offered_item:
		inv.append(test_customer.offered_item)
	
	offered_items.clear()
	for c in player_offer_container.get_children():
		c.queue_free()
		
	dialog_text.text = "Dobry interes..."
	trade_button.disabled = true
	refresh_inventory_ui()

func _on_leave_button_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/world/map.tscn")
