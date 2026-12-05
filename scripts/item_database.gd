extends Node

const DB_PATH := "res://data/items_db.json"

# Słownik { "id_itemu" : ItemData }
var items_by_id: Dictionary = {}

func _ready() -> void:
	load_database()

func load_database() -> void:
	items_by_id.clear()
	if not FileAccess.file_exists(DB_PATH):
		push_error("ItemDatabase: Nie znaleziono pliku ", DB_PATH)
		return
		
	var file := FileAccess.open(DB_PATH, FileAccess.READ)
	var json_text := file.get_as_text()
	var parsed = JSON.parse_string(json_text)
	
	if typeof(parsed) != TYPE_DICTIONARY or not parsed.has("items"):
		push_error("ItemDatabase: Błędny format JSON w ", DB_PATH)
		return
		
	for entry: Dictionary in parsed["items"]:
		var item := ItemData.from_dict(entry)
		if item.id != "":
			items_by_id[item.id] = item
			
	print("ItemDatabase: Załadowano ", items_by_id.size(), " przedmiotów z JSON.")

# Pobiera konkretny przedmiot po ID (np. ItemDatabase.get_item("skeleton_bone"))
func get_item(id: String) -> ItemData:
	return items_by_id.get(id, null)

# Zwraca wszystkie przedmioty, które mogą zrespić się w lochu
func get_dungeon_loot_pool() -> Array[ItemData]:
	var pool: Array[ItemData] = []
	for item: ItemData in items_by_id.values():
		if item.spawn_in_dungeon:
			pool.append(item)
	return pool

# Zwraca przedmioty z konkretnej kategorii (przyda się za 3h do alchemii!)
func get_items_by_category(category: String) -> Array[ItemData]:
	var result: Array[ItemData] = []
	for item: ItemData in items_by_id.values():
		if item.category == category:
			result.append(item)
	return result

# Liczy łączną wartość listy przedmiotów (gotowe pod system targowania z NPC!)
func calculate_total_value(item_list: Array[ItemData]) -> int:
	var total := 0
	for item in item_list:
		if item:
			total += item.value
	return total
# Zwraca listę obiektów ItemData na podstawie podanej listy ID z JSON-a
func get_items_by_ids(id_list: Array[String]) -> Array[ItemData]:
	var result: Array[ItemData] = []
	for id: String in id_list:
		var item := get_item(id)
		if item != null:
			result.append(item)
		else:
			push_warning("ItemDatabase: Nie znaleziono itemu o ID: ", id)
	return result
