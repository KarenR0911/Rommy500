extends Node

var player: AudioStreamPlayer
var sfx_player: AudioStreamPlayer
var actual: AudioStream

func _ready() -> void:
	player = AudioStreamPlayer.new()
	add_child(player)

	sfx_player = AudioStreamPlayer.new()
	add_child(sfx_player)

func play(stream: AudioStream) -> void:
	if stream == null or stream == actual:
		return
	actual = stream
	player.stream = stream
	player.play()

func play_sfx(stream: AudioStream) -> void:
	if stream == null:
		return
	sfx_player.stream = stream
	sfx_player.play()
