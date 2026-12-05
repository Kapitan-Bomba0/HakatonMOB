extends Node

const DB_PATH := "res://data/items_db.json"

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

func get_item(id: String) -> ItemData:
	return items_by_id.get(id, null)

func get_dungeon_loot_pool() -> Array[ItemData]:
	var pool: Array[ItemData] = []
	for item: ItemData in items_by_id.values():
		if item.spawn_in_dungeon:
			pool.append(item)
	return pool

func get_items_by_ids(id_list: Array[String]) -> Array[ItemData]:
	var result: Array[ItemData] = []
	for id: String in id_list:
		var item := get_item(id)
		if item != null:
			result.append(item)
	return result

func get_items_by_category(category: String) -> Array[ItemData]:
	var result: Array[ItemData] = []
	for item: ItemData in items_by_id.values():
		if item.category == category:
			result.append(item)
	return result

func calculate_total_value(item_list: Array[ItemData]) -> int:
	var total := 0
	for item in item_list:
		if item:
			total += item.value
	return total
