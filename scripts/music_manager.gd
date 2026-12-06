extends Node

const SHOP_MUSIC = preload("res://assets/audio/skpeik_pentla.wav")
const DUNGEON_MUSIC = preload("res://assets/audio/zewnątrz lochu pentla.wav")

var player := AudioStreamPlayer.new()

func _ready() -> void:
	add_child(player)
	play_dungeon()

func play_shop() -> void:
	_play_stream(SHOP_MUSIC)

func play_dungeon() -> void:
	_play_stream(DUNGEON_MUSIC)

func _play_stream(new_stream: AudioStream) -> void:
	if player.stream == new_stream and player.playing:
		return
	player.stream = new_stream
	player.play()
