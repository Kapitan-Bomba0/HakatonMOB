extends Control
signal shop_closed

@export var test_customer: CustomerData
@export var player_inventory: Array[ItemData] = []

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
	drawer_closed_x = get_viewport_rect().size.x - 40.0
	inventory_drawer.position.x = drawer_closed_x
	
	refresh_inventory_ui()
	if test_customer:
		setup_customer(test_customer)

func _on_toggle_button_pressed() -> void:
	is_drawer_open = !is_drawer_open
	var target_x = drawer_open_x if is_drawer_open else drawer_closed_x
	var tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(inventory_drawer, "position:x", target_x, 0.25)

func refresh_inventory_ui() -> void:
	var slots = grid_container.get_children()
	for i in range(slots.size()):
		var btn = slots[i] as TextureButton
		if i < player_inventory.size():
			btn.texture_normal = player_inventory[i].icon
			btn.disabled = false
			if not btn.pressed.is_connected(_on_slot_pressed):
				btn.pressed.connect(_on_slot_pressed.bind(i))
		else:
			btn.texture_normal = null
			btn.disabled = true

func _on_slot_pressed(index: int) -> void:
	if index >= player_inventory.size():
		return
	var item = player_inventory[index]
	if item in offered_items:
		return # Nie dodawaj 2 razy tego samego slotu
		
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
	customer_offer_icon.texture = customer.offered_item.icon
	_recalculate_trade()

func _recalculate_trade() -> void:
	var total = 0
	for item in offered_items:
		var val = item.base_value
		if item.category == test_customer.wanted_category:
			val = int(val * 1.5)
		total += val
	trade_button.disabled = total < test_customer.required_value

func _on_trade_button_pressed() -> void:
	for item in offered_items:
		player_inventory.erase(item)
	player_inventory.append(test_customer.offered_item)
	
	offered_items.clear()
	for c in player_offer_container.get_children():
		c.queue_free()
		
	dialog_text.text = "Dobry interes..."
	trade_button.disabled = true
	refresh_inventory_ui()
	
func open_shop() -> void:
	show()
	refresh_inventory_ui()
	if test_customer:
		setup_customer(test_customer)

func _on_leave_button_pressed() -> void:
	hide()
	shop_closed.emit()
