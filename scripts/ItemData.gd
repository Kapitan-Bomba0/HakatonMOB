class_name ItemData
extends Resource

@export var id: String = ""
@export var item_name: String = ""
@export var category: String = "misc" # "herb", "monster_part", "material", "potion", "artifact"
@export var value: int = 10
@export var spawn_in_dungeon: bool = true
@export var icon: Texture2D
@export_multiline var description: String = ""

# Alias dla kodu Oli w shop_scene.gd (odczyt i zapis wskazują na value)
var base_value: int:
	get:
		return value
	set(v):
		value = v

# Tworzy obiekt ItemData bezpośrednio ze słownika JSON
static func from_dict(data: Dictionary) -> ItemData:
	var item := ItemData.new()
	item.id = data.get("id", "")
	item.item_name = data.get("name", "Nieznany przedmiot")
	item.category = data.get("category", "misc")
	# Obsługuje zarówno "value", jak i "base_value" w JSON-ie
	item.value = int(data.get("value", data.get("base_value", 10)))
	item.spawn_in_dungeon = data.get("spawn_in_dungeon", true)
	item.description = data.get("description", "")
	
	var icon_path: String = data.get("icon", "")
	if icon_path != "" and ResourceLoader.exists(icon_path):
		item.icon = load(icon_path)
		
	return item
