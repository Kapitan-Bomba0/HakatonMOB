class_name ItemData
extends Resource

@export var item_name: String
@export var icon: Texture2D
@export var base_value: int = 10
@export_enum("Weapon", "Potion", "MonsterPart", "Relic") var category: String
