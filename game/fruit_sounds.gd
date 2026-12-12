class_name FruitSounds
extends Node
## Cute bubble sounds: a soft "bloop" when a fruit is dropped and a bright
## "pop" when two fruits merge.
##
## The sounds are made in code at startup rather than loaded from files: each
## is a sine tone whose pitch sweeps quickly upward as it fades, which is what
## makes a bubble sound like a bubble. Merges are pitched to a pentatonic
## scale, high for small fruits and low for big ones, so a chain of merges
## plays a little tune instead of a buzz.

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
const MIX_RATE := 44100

var _drop: AudioStreamWAV
var _pop: AudioStreamWAV
var _players: Array[AudioStreamPlayer] = []
var _next_player := 0

func _ready():
	# A slow, low bubble: the fruit plopping into the box.
	_drop = _make_sound([{from = 260.0, to = 620.0, length = 0.16, delay = 0.0, gain = 1.0}])
	# A quick, bright bubble with a tiny second one just after: pop-pip.
	_pop = _make_sound([
		{from = 520.0, to = 1250.0, length = 0.09, delay = 0.0, gain = 1.0},
		{from = 900.0, to = 1900.0, length = 0.06, delay = 0.05, gain = 0.45},
	])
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
	_play(_drop, drop_volume_db, 1.0)

## `result` is the new fruit, or null when two of the biggest fruit vanish
## (they get the lowest note).
func _on_merged(result: Fruit):
	var index := MERGE_NOTES.size() - 1
	if result and result.data:
		index = clampi(Fruit.CATALOG.index_of(result.data), 0, MERGE_NOTES.size() - 1)
	_play(_pop, merge_volume_db, pow(2.0, MERGE_NOTES[index] / 12.0))

## Play `stream` on the next free-ish voice at `pitch`, nudged a little at
## random so repeats don't sound mechanical.
func _play(stream: AudioStream, volume_db: float, pitch: float):
	var player := _players[_next_player]
	_next_player = (_next_player + 1) % _players.size()
	player.stream = stream
	player.volume_db = volume_db
	player.pitch_scale = pitch * randf_range(0.97, 1.03)
	player.play()

## Mix bubbles into one 16-bit mono sound. Each bubble is a sine sweeping from
## `from` to `to` Hz (exponentially, as a real bubble's pitch rises) over
## `length` seconds, starting `delay` seconds in, fading out exponentially,
## with a 3 ms fade-in so it starts without a click.
func _make_sound(bubbles: Array) -> AudioStreamWAV:
	var end := 0.0
	for b: Dictionary in bubbles:
		end = maxf(end, b.delay + b.length)
	var samples := PackedFloat32Array()
	samples.resize(int(end * MIX_RATE) + 1)
	for b: Dictionary in bubbles:
		var start := int(b.delay * MIX_RATE)
		var length: float = b.length
		var count := int(length * MIX_RATE)
		var phase := 0.0
		for i in count:
			var t := float(i) / MIX_RATE
			var progress := t / length
			var freq: float = b.from * pow(b.to / b.from, progress)
			phase += TAU * freq / MIX_RATE
			var envelope := minf(t / 0.003, 1.0) * exp(-5.0 * progress) * (1.0 - progress)
			samples[start + i] += sin(phase) * envelope * b.gain
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i] * 0.8, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.data = data
	return wav
