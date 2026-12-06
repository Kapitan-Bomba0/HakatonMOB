extends Node

const SHOP_MUSIC = preload("res://assets/audio/skpeik_pentla.wav")
const DUNGEON_MUSIC = preload("res://assets/audio/zewnątrz lochu pentla.wav")

const SFX_NEW_CUSTOMER = preload("res://assets/audio/ktos przyszedl.wav")
const SFX_PICKUP_ITEM = preload("res://assets/audio/jakies takie pim jak podnosisz item.wav")

var music_player := AudioStreamPlayer.new()
var sfx_player := AudioStreamPlayer.new()

func _ready() -> void:
	add_child(music_player)
	add_child(sfx_player)
	play_dungeon()

func play_shop() -> void:
	_play_stream(SHOP_MUSIC)

func play_dungeon() -> void:
	_play_stream(DUNGEON_MUSIC)

func play_new_customer() -> void:
	sfx_player.stream = SFX_NEW_CUSTOMER
	sfx_player.play()

func play_pickup_item() -> void:
	sfx_player.stream = SFX_PICKUP_ITEM
	sfx_player.play()

func _play_stream(new_stream: AudioStream) -> void:
	if music_player.stream == new_stream and music_player.playing:
		return
	music_player.stream = new_stream
	music_player.play()
