class_name FruitSounds
extends Node
## Cute bubble sounds: a soft "bloop" when a fruit is dropped and a bright
## "pop" when two fruits merge.
##
## The sounds are synthesised bubbles, generated ahead of time by
## game/sounds/make_sounds.gd. They're preloaded, so Godot's resource cache
## keeps them: restarting the game (a scene reload) doesn't load them again.
## Merges are pitched to a pentatonic scale, high for small fruits and low for
## big ones, so a chain of merges plays a little tune instead of a buzz.

const DROP_SOUND := preload("res://game/sounds/drop.wav")
const POP_SOUND := preload("res://game/sounds/pop.wav")

## The cursor whose drops make a sound.
@export var cursor: Node3D
@export_range(-40.0, 6.0, 0.5) var drop_volume_db := -8.0
@export_range(-40.0, 6.0, 0.5) var merge_volume_db := -4.0
## Merges as semitones above the pop's base pitch, smallest resulting fruit
## first (major pentatonic, descending). Each step up the catalog drops a note.
const MERGE_NOTES := [19, 16, 14, 12, 9, 7, 4, 2, 0, -3, -5]
## Players to share out, so overlapping sounds (merge chains) don't cut each
## other off; each sets its own pitch.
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

## `result` is the new fruit, or null when two of the biggest fruit vanish
## (they get the lowest note).
func _on_merged(result: Fruit):
	var index := MERGE_NOTES.size() - 1
	if result and result.data:
		index = clampi(Fruit.CATALOG.index_of(result.data), 0, MERGE_NOTES.size() - 1)
	_play(POP_SOUND, merge_volume_db, pow(2.0, MERGE_NOTES[index] / 12.0))

## Play `stream` on the next free-ish voice at `pitch`, nudged a little at
## random so repeats don't sound mechanical.
func _play(stream: AudioStream, volume_db: float, pitch: float):
	var player := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch * randf_range(0.97, 1.03)
	player.play()
