class_name FruitSounds
extends Node
## The sounds are preloaded, so Godot's resource cache keeps them: restarting
## the game (a scene reload) doesn't load them again. Merges are pitched to a
## pentatonic scale so a chain of merges plays a little tune instead of a buzz.

const DROP_SOUND := preload("res://game/sounds/drop.wav")
const POP_SOUND := preload("res://game/sounds/pop.wav")
## On top of the pop for the game's two big moments, each cut from a longer
## recording (see CLAUDE.md for the ffmpeg commands): polite applause when a
## merge makes a watermelon (it is never dropped, so it only comes from a
## merge), and a crowd cheering when two watermelons merge and vanish.
const CLAP_SOUND := preload("res://game/sounds/polite_clap.ogg")
const CHEER_SOUND := preload("res://game/sounds/crowd_cheer.ogg")

## The cursor whose drops make a sound.
@export var cursor: Node3D
@export_range(-40.0, 6.0, 0.5) var drop_volume_db := -8.0
@export_range(-40.0, 6.0, 0.5) var merge_volume_db := -4.0
@export_range(-40.0, 6.0, 0.5) var clap_volume_db := -6.0
@export_range(-40.0, 6.0, 0.5) var cheer_volume_db := -6.0
## Semitones above the pop's base pitch, smallest resulting fruit first.
const MERGE_NOTES := [19, 16, 14, 12, 9, 7, 4, 2, 0, -3, -5]
## Reusable players for short drops and merge pops, each with its own pitch.
const VOICES := 8

var _players: Array[AudioStreamPlayer] = []
var _next_player := 0

func _ready():
	for i in VOICES:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_players.append(player)
	if cursor and cursor.has_signal("fruit_dropped"):
		cursor.fruit_dropped.connect(_on_dropped.unbind(1))
	else:
		push_warning("FruitSounds: no cursor set; drops are silent.")
	# Fruits made after now (dropped or merged) report their merges.
	get_tree().node_added.connect(_on_node_added)

func _on_node_added(node: Node):
	if node is Fruit:
		node.merged.connect(_on_merged)

func _on_dropped():
	_play(DROP_SOUND, drop_volume_db, 1.0)

func _on_merged(result: Fruit):
	var index := MERGE_NOTES.size() - 1
	if result and result.data:
		index = clampi(Fruit.CATALOG.index_of(result.data), 0, MERGE_NOTES.size() - 1)
	_play(POP_SOUND, merge_volume_db, pow(2.0, MERGE_NOTES[index] / 12.0))
	if result == null:  # Only two of the largest fruit merge into nothing.
		_play(CHEER_SOUND, cheer_volume_db, 1.0)
	elif result.data == Fruit.CATALOG.fruits[-1]:
		_play(CLAP_SOUND, clap_volume_db, 1.0)

## The pitch is nudged a little at random so repeats don't sound mechanical.
func _play(stream: AudioStream, volume_db: float, pitch: float):
	var player: AudioStreamPlayer
	if stream == CHEER_SOUND or stream == CLAP_SOUND:
		# Crowd reactions can outlast a full rotation of the short sounds.
		player = AudioStreamPlayer.new()
		add_child(player)
		player.finished.connect(player.queue_free)
	else:
		player = _players[_next_player]
		_next_player = (_next_player + 1) % _players.size()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch * randf_range(0.97, 1.03)
	player.play()
