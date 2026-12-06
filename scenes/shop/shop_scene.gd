extends Control

@export var test_customer: CustomerData
## Ścieżka do pliku JSON z bazą przedmiotów (używana tylko do testów F6, gdy plecak w lochu jest pusty)
@export_file("*.json") var items_json_path: String = "res://data/items_db.json"
@export var npc_portraits: Array[Texture2D] = []
@export var npc_portraits_exit: Array[Texture2D] = []
@export var max_wait_seconds: int = 20

const GREETINGS: Array[String] = [
	"Witaj, handlarzu. Mam coś, co może cię zainteresować:",
	"Ciemność sprzyja interesom. Spójrz, co przyniosłem:",
	"Szukasz rzadkiego towaru? Mam dziś na wymianę:",
	"Nie marnujmy czasu. Interesuje cię ten przedmiot?",
	"Znalazłem to głęboko pod ziemią. Chcesz się wymienić?"
]

const TOO_LOW_LINES: Array[String] = [
	"Za mało... Dołóż coś jeszcze.",
	"Chyba żartujesz. To nie pokryje wartości.",
	"Dorzuć jeszcze trochę, a może się dogadamy.",
	"To za skromna oferta jak na taki towar."
]

const READY_TO_TRADE_LINES: Array[String] = [
	"To wystarczy. Dobijmy targu!",
	"Uczciwa wymiana. Biorę to.",
	"Zgoda. Możemy się wymienić.",
	"Taka cena mi odpowiada. Interes stoi."
]

const TRADE_SUCCESS_LINES: Array[String] = [
	"Dobry interes! Dzięki.",
	"Z przyjemnością tu wrócę.",
	"Niech ci dobrze służy, handlarzu.",
	"Uczciwy handel w tych czasach to rzadkość."
]

const REFUSE_LINES: Array[String] = [
	"Nie to nie. Tylko marnujesz mój czas...",
	"Szkoda. Znajdę innego kupca.",
	"Jak chcesz. Może następnym razem.",
	"Pff... Strata czasu."
]

const SAME_ITEM_LINES: Array[String] = [
	"Jak tak można to samo oferować?! Nie rób sobie ze mnie żartów.",
	"Serio chcesz mi dać dokładnie to, co sam przyniosłem?",
	"Po co mi mój własny towar? Zdejmij to z lady.",
	"Próbujesz mnie oszukać? Mam już taki sam przedmiot!"
]

var current_too_low_line: String = ""
var current_ready_line: String = ""
var current_same_item_line: String = ""

@onready var customer_portrait: TextureRect = $CustomerPortrait
@onready var dialog_bubble: Control = $DialogBubble
@onready var dialog_text: RichTextLabel = $DialogBubble/DialogText
@onready var inventory_drawer: Control = $InventoryDrawer
@onready var grid_container: GridContainer = $InventoryDrawer/ScrollContainer/GridContainer
@onready var customer_offer_icon: TextureRect = $TradeZone/CustomerOfferSlot
@onready var player_offer_container: Control = $TradeZone/PlayerOfferSlots
@onready var trade_button: Button = $TradeButton
@onready var refuse_button: Button = $RefuseButton
@onready var value_label: Label = $TradeZone/ValueLabel
@onready var exp_label: Label = $ExpLabel
@onready var storage_drawer: Control = $StorageDrawer
@onready var storage_grid: GridContainer = $StorageDrawer/StorageScroll/StorageGrid

var is_drawer_open: bool = false
var drawer_closed_x: float
var drawer_open_x: float
var is_storage_open: bool = false
var storage_closed_x: float
var storage_open_x: float
var offered_items: Array[ItemData] = []
var all_database_items: Array[ItemData] = []
var text_tween: Tween
var customer_home_pos: Vector2
var is_customer_present: bool = false
var wait_accumulator: float = 0.0
var seconds_waited: int = 0
var trade_streak: int = 0
var current_portrait_index: int = -1


func _ready() -> void:
	_sync_time_mode()
	visibility_changed.connect(_sync_time_mode)
	
	customer_home_pos = customer_portrait.position
	drawer_open_x = inventory_drawer.position.x
	var local_screen_width: float = get_viewport_rect().size.x / scale.x
	drawer_closed_x = local_screen_width - 95.0
	inventory_drawer.position.x = drawer_closed_x
	storage_open_x = storage_drawer.position.x
	storage_closed_x = local_screen_width - 95.0
	storage_drawer.position.x = storage_closed_x
	
	_load_items_database()
	
	var inv_mgr = get_node_or_null("/root/InventoryManager")
	if inv_mgr:
			if not inv_mgr.progression_changed.is_connected(_on_progression_changed):
				inv_mgr.progression_changed.connect(_on_progression_changed)
			_on_progression_changed(inv_mgr.player_level, inv_mgr.current_exp, inv_mgr.get_exp_for_next_level(), inv_mgr.current_floor)
			if not inv_mgr.inventory_changed.is_connected(refresh_inventory_ui):
				inv_mgr.inventory_changed.connect(refresh_inventory_ui)
			if not inv_mgr.storage_changed.is_connected(refresh_storage_ui):
				inv_mgr.storage_changed.connect(refresh_storage_ui)
			
			# Tylko do testów F6, gdy plecak jest pusty:
			#if inv_mgr.items.is_empty():
				#for item in all_database_items:
					#inv_mgr.add_item(item, 1)
			
	refresh_inventory_ui()
	refresh_storage_ui()
	# Pierwszy klient wchodzi od razu po wejściu do sklepu
	if test_customer:
		_spawn_next_customer()

func _process(delta: float) -> void:
	if is_customer_present:
		return
		
	wait_accumulator += delta
	if wait_accumulator >= 1.0:
		wait_accumulator -= 1.0
		seconds_waited += 1
		
		# Szansa rośnie co sekundę: 1s = 5%, 2s = 10%, ..., 20s = 100% (gwarantowane)
		var spawn_chance: float = float(seconds_waited) / float(max_wait_seconds)
		if seconds_waited >= max_wait_seconds or randf() < spawn_chance:
			_spawn_next_customer()

func _sync_time_mode() -> void:
	var in_shop := is_visible_in_tree()
	TimeManager.set_realtime_mode(in_shop)
	if in_shop:
		MusicManager.play_shop()
	else:
		MusicManager.play_dungeon()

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

func _get_inventory() -> Array[ItemData]:
	var inv_mgr = get_node_or_null("/root/InventoryManager")
	if inv_mgr:
		return inv_mgr.items
	return []

func _on_toggle_button_pressed() -> void:
	is_drawer_open = !is_drawer_open
	var target_x = drawer_open_x if is_drawer_open else drawer_closed_x
	var tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(inventory_drawer, "position:x", target_x, 0.25)

func _on_toggle_storage_button_pressed() -> void:
	is_storage_open = !is_storage_open
	var target_x = storage_open_x if is_storage_open else storage_closed_x
	var tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(storage_drawer, "position:x", target_x, 0.25)

func refresh_inventory_ui() -> void:
	for child in grid_container.get_children():
		child.queue_free()
		
	var inv_mgr = get_node_or_null("/root/InventoryManager")
	var inv = _get_inventory()
	var marked_offered: Dictionary = {}
	
	for i in range(inv.size()):
		var item: ItemData = inv[i]
		if item == null:
			continue
			
		var btn := TextureButton.new()
		btn.texture_normal = item.icon
		btn.ignore_texture_size = true
		btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		btn.custom_minimum_size = Vector2(52, 52)
		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		btn.tooltip_text = "%s (%s)\nWartość: %d\n%s\nLPM: Na ladę | PPM: Do magazynu" % [item.item_name, item.category, item.value, item.description]
		
		# Blokujemy tylko tyle kopii, ile faktycznie leży na ladzie
		var already_marked: int = marked_offered.get(item, 0)
		if already_marked < offered_items.count(item):
			marked_offered[item] = already_marked + 1
			btn.disabled = true
			btn.modulate = Color(1, 1, 1, 0.4)
			
		btn.pressed.connect(_on_slot_pressed.bind(item, btn))
		btn.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
				if is_drawer_open and is_storage_open and inv_mgr and not btn.disabled:
					inv_mgr.move_to_storage(item)
		)
		grid_container.add_child(btn)

func refresh_storage_ui() -> void:
	if not storage_grid:
		return
	for child in storage_grid.get_children():
		child.queue_free()
		
	var inv_mgr = get_node_or_null("/root/InventoryManager")
	if not inv_mgr:
		return
		
	for item in inv_mgr.storage_items:
		var btn := TextureButton.new()
		btn.texture_normal = item.icon
		btn.ignore_texture_size = true
		btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		btn.custom_minimum_size = Vector2(52, 52)
		btn.mouse_filter = Control.MOUSE_FILTER_PASS
		btn.tooltip_text = "%s (Wartość: %d)\nLPM: Zabierz do ekwipunku" % [item.item_name, item.value]
		
		btn.pressed.connect(func():
			if is_drawer_open and is_storage_open:
				inv_mgr.move_to_inventory(item)
		)
		storage_grid.add_child(btn)
		
func _on_slot_pressed(item: ItemData, source_btn: TextureButton) -> void:
	if source_btn.disabled or offered_items.count(item) >= _get_inventory().count(item):
		return
		
	offered_items.append(item)
	source_btn.disabled = true
	source_btn.modulate = Color(1, 1, 1, 0.4)
	
	var offer_btn = TextureButton.new()
	offer_btn.texture_normal = item.icon
	offer_btn.ignore_texture_size = true
	offer_btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	offer_btn.size = Vector2(56, 56)
	offer_btn.pivot_offset = offer_btn.size / 2.0
	offer_btn.tooltip_text = "%s (Wartość: %d) - kliknij, aby zdjąć" % [item.item_name, item.value]
	
	offer_btn.pressed.connect(func():
		offered_items.erase(item)
		# Usuwamy z drzewa od razu przed przeliczeniem stosu, żeby przedmioty wyżej opadły
		player_offer_container.remove_child(offer_btn)
		offer_btn.queue_free()
		_restack_player_offers()
		refresh_inventory_ui()
		_recalculate_trade()
	)
	
	player_offer_container.add_child(offer_btn)
	_restack_player_offers(offer_btn)
	_recalculate_trade()

func _restack_player_offers(newly_added: TextureButton = null) -> void:
	var stack_step_y: float = 12.0 # Im mniejsza liczba, tym mocniej itemy na siebie nachodzą
	var children = player_offer_container.get_children()
	
	for i in range(children.size()):
		var btn := children[i] as TextureButton
		if not btn:
			continue
			
		# Lekkie przesunięcie na boki (zygzak), żeby stos wyglądał naturalnie
		var offset_x: float = 4.0 if (i % 2 == 1) else -4.0
		var target_pos := Vector2(offset_x, -i * stack_step_y)
		
		if btn == newly_added:
			# Nowy przedmiot spada z góry na czubek stosu
			btn.position = target_pos + Vector2(0, -25.0)
			var drop_tween = create_tween().set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
			drop_tween.tween_property(btn, "position", target_pos, 0.25)
		else:
			# Pozostałe przedmioty płynnie opadają, gdy zdejmiesz coś ze środka stosu
			var settle_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			settle_tween.tween_property(btn, "position", target_pos, 0.15)

func _spawn_next_customer() -> void:
	MusicManager.play_new_customer()
	is_customer_present = true
	seconds_waited = 0
	wait_accumulator = 0.0
	
	if not npc_portraits.is_empty():
		current_portrait_index = randi() % npc_portraits.size()
		customer_portrait.texture = npc_portraits[current_portrait_index]
		customer_portrait.flip_h = false
		
	var next_customer: CustomerData = test_customer.duplicate() if test_customer else CustomerData.new()
	setup_customer(next_customer)

func _set_dialog_with_offer(speech: String, animate: bool = false) -> void:
	var final_text := speech
	
	if test_customer and test_customer.offered_item:
		var item := test_customer.offered_item
		var icon_bbcode := ""
		if item.icon and item.icon.resource_path != "":
			icon_bbcode = "[img=32x32]%s[/img] " % item.icon.resource_path
			
		final_text += "\n%s[color=#d8b467][b]%s[/b][/color]  [color=#9e9589](Wartość: %d)[/color]" % [
			icon_bbcode,
			item.item_name,
			item.value
		]
		if item.description != "":
			final_text += "\n[font_size=16][color=#b8b0a4][i]%s[/i][/color][/font_size]" % item.description
			
	dialog_text.text = final_text
	
	if animate:
		dialog_text.visible_ratio = 0.0
		if text_tween and text_tween.is_valid():
			text_tween.kill()
		text_tween = create_tween()
		text_tween.tween_property(dialog_text, "visible_ratio", 1.0, 0.45)
	else:
		if text_tween and text_tween.is_valid():
			text_tween.kill()
		dialog_text.visible_ratio = 1.0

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
		customer.dialogue_greeting = GREETINGS.pick_random()
		current_too_low_line = TOO_LOW_LINES.pick_random()
		current_ready_line = READY_TO_TRADE_LINES.pick_random()
		current_same_item_line = SAME_ITEM_LINES.pick_random()
		
	# 2. Na czas wejścia chowamy dymek, ofertę na blacie i blokujemy przyciski
	trade_button.disabled = true
	refuse_button.disabled = true
	dialog_bubble.visible = false
	customer_offer_icon.texture = null
	customer_offer_icon.visible = false
	if value_label:
		value_label.text = ""
		
	# 3. Animacja wejścia NPC-a zza lewej krawędzi na środek lady
	var target_pos: Vector2 = customer_home_pos
	var base_y: float = target_pos.y
	var offscreen_x: float = -(customer_portrait.size.x * customer_portrait.scale.x) - 200.0
	customer_portrait.visible = true
	customer_portrait.flip_h = false
	customer_portrait.position = Vector2(offscreen_x, base_y)
	
	var move_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	move_tween.tween_property(customer_portrait, "position:x", target_pos.x, 0.8)
	
	var step_tween = create_tween().set_loops(4)
	step_tween.tween_property(customer_portrait, "position:y", base_y - 10.0, 0.1)
	step_tween.tween_property(customer_portrait, "position:y", base_y, 0.1)
	
	await move_tween.finished
	customer_portrait.position = target_pos
	
	# 4. Po zatrzymaniu się NPC wita gracza i kładzie wylosowany przedmiot na ladzie
	dialog_bubble.visible = true
	_set_dialog_with_offer(customer.dialogue_greeting, true)
	refuse_button.disabled = false
	
	if customer.offered_item and customer.offered_item.icon:
		customer_offer_icon.texture = customer.offered_item.icon
		customer_offer_icon.visible = true
		customer_offer_icon.tooltip_text = "%s\nWartość: %d\n%s" % [
			customer.offered_item.item_name,
			customer.offered_item.value,
			customer.offered_item.description
		]
		customer_offer_icon.scale = Vector2(0.5, 0.5)
		var item_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		item_tween.tween_property(customer_offer_icon, "scale", Vector2(1.0, 1.0), 0.25)
		
	_recalculate_trade()

func _animate_customer_exit() -> void:
	if not customer_portrait:
		return
		
	# Podmiana grafiki na wersję idącą w drugą stronę (lub odbicie lustrzane jako zapas)
	if current_portrait_index >= 0 and current_portrait_index < npc_portraits_exit.size() and npc_portraits_exit[current_portrait_index] != null:
		customer_portrait.texture = npc_portraits_exit[current_portrait_index]
		customer_portrait.flip_h = false
	else:
		customer_portrait.flip_h = true
		
	var base_y: float = customer_home_pos.y
	var offscreen_x: float = -(customer_portrait.size.x * customer_portrait.scale.x) - 200.0
	
	var exit_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	exit_tween.tween_property(customer_portrait, "position:x", offscreen_x, 0.8)
	
	var step_tween = create_tween().set_loops(4)
	step_tween.tween_property(customer_portrait, "position:y", base_y - 10.0, 0.1)
	step_tween.tween_property(customer_portrait, "position:y", base_y, 0.1)
	
	await exit_tween.finished
	customer_portrait.position.y = base_y
	customer_portrait.visible = false

func _recalculate_trade() -> void:
	if not test_customer:
		return
		
	var total = 0
	var has_same_item := false
	for item in offered_items:
		if test_customer.offered_item and item.id == test_customer.offered_item.id:
			has_same_item = true
		var val = item.value
		if item.category == test_customer.wanted_category:
			val = int(val * 1.5)
		total += val
		
	if value_label:
		value_label.text = "Oferta: %d / %d" % [total, test_customer.required_value]
		if total >= test_customer.required_value and not has_same_item:
			value_label.modulate = Color("#7ed957")
		else:
			value_label.modulate = Color("#e06c75")
	
	if has_same_item:
		_set_dialog_with_offer(current_same_item_line, false)
		trade_button.disabled = true
		return
		
	if offered_items.is_empty():
		_set_dialog_with_offer(test_customer.dialogue_greeting, false)
	elif total < test_customer.required_value:
		_set_dialog_with_offer(current_too_low_line, false)
	else:
		_set_dialog_with_offer(current_ready_line, false)
		
	trade_button.disabled = total < test_customer.required_value

func _calculate_trade_xp(total_offered: int, required_value: int, matched_category: bool) -> Dictionary:
	# Baza: 20% wartości transakcji (minimum 5 XP)
	var base_xp: float = max(5.0, float(required_value) * 0.20)
	var bonuses: Array[String] = []
	var multiplier: float = 1.0
	
	# Bonus za idealną ofertę (margines max +5)
	if total_offered <= required_value + 5:
		multiplier += 0.5
		bonuses.append("Idealny targ! (+50%)")
		
	# Bonus za ulubioną kategorię NPC-a
	if matched_category:
		multiplier += 0.25
		bonuses.append("Ulubiony towar (+25%)")
		
	# Seria udanych transakcji (Combo: max +100% przy 5 klientach z rzędu)
	var streak_bonus: float = min(float(trade_streak) * 0.2, 1.0)
	if streak_bonus > 0.0:
		multiplier += streak_bonus
		bonuses.append("Seria x%.1f" % (1.0 + streak_bonus))
		
	return {
		"xp": int(round(base_xp * multiplier)),
		"bonuses": bonuses
	}

func _on_trade_button_pressed() -> void:
	# 1. Liczymy wartość oferty i sprawdzamy ulubioną kategorię przed wyczyszczeniem stosu
	var total_offered: int = 0
	var matched_category: bool = false
	for item in offered_items:
		var val = item.value
		if item.category == test_customer.wanted_category:
			val = int(val * 1.5)
			matched_category = true
		total_offered += val
		
	var xp_result = _calculate_trade_xp(total_offered, test_customer.required_value, matched_category)
	var gained_xp: int = xp_result["xp"]
	var bonus_list: Array = xp_result["bonuses"]
	trade_streak += 1
	
	# 2. Aktualizujemy ekwipunek i dodajemy EXP w InventoryManager
	var inv_mgr = get_node_or_null("/root/InventoryManager")
	var old_level: int = inv_mgr.player_level if inv_mgr else 1
	if inv_mgr:
		for item in offered_items:
			inv_mgr.remove_item(item, 1)
		if test_customer.offered_item:
			inv_mgr.add_item(test_customer.offered_item, 1)
			if test_customer.offered_item.id in ["tallow_candle", "soul_lantern"]:
				inv_mgr.upgrade_vision_radius(1)
		inv_mgr.add_exp(gained_xp)
		
	# 3. Czyścimy ladę
	offered_items.clear()
	for child in player_offer_container.get_children():
		child.queue_free()
		
	customer_offer_icon.texture = null
	customer_offer_icon.visible = false
	
	# 4. Pokazujemy wynik EXP / Awans w value_label
	if value_label:
		var bonus_text := " (" + ", ".join(bonus_list) + ")" if not bonus_list.is_empty() else ""
		if inv_mgr and inv_mgr.player_level > old_level:
			value_label.text = "AWANS! Poziom %d (Nowe piętro!) +%d EXP" % [inv_mgr.player_level, gained_xp]
			value_label.modulate = Color("#7ed957")
		else:
			value_label.text = "+%d EXP%s" % [gained_xp, bonus_text]
			value_label.modulate = Color("#f2c97d")
			
	dialog_text.text = TRADE_SUCCESS_LINES.pick_random()
	trade_button.disabled = true
	refuse_button.disabled = true
	refresh_inventory_ui()
	
	await get_tree().create_timer(1.2).timeout
	dialog_bubble.visible = false
	if value_label:
		value_label.text = ""
	await _animate_customer_exit()
		
	is_customer_present = false
	seconds_waited = 0
	wait_accumulator = 0.0

func _on_refuse_button_pressed() -> void:
	trade_streak = 0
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
		
	dialog_text.text = REFUSE_LINES.pick_random()
	refresh_inventory_ui()
	
	await get_tree().create_timer(0.8).timeout
	dialog_bubble.visible = false
	await _animate_customer_exit()
		
	is_customer_present = false
	seconds_waited = 0
	wait_accumulator = 0.0

func _on_leave_button_pressed() -> void:
	TimeManager.set_realtime_mode(false)
	get_tree().change_scene_to_file("res://scenes/world/map.tscn")

func _on_progression_changed(lvl: int, exp_val: int, next_exp: int, _flr: int) -> void:
	if exp_label:
		exp_label.text = "Poz. %d (EXP: %d/%d)" % [lvl, exp_val, next_exp]
