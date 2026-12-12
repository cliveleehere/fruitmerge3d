extends SceneTree
## Each bubble's pitch sweeps quickly upward as it fades, which is what makes a
## bubble sound like a bubble. The game loads the files rather than making the
## sounds at startup: making them took ~20 ms (more on slow machines), on
## every restart.
##
## Regenerate after editing, then rescan so Godot reimports them:
##   Godot_console.exe --headless --path . -s res://game/sounds/make_sounds.gd
##   Godot_console.exe --headless --path . --import

const MIX_RATE := 44100

func _initialize():
	_save("res://game/sounds/drop.wav", _make_sound([
		{from = 260.0, to = 620.0, length = 0.16, delay = 0.0, gain = 1.0},
	]))
	_save("res://game/sounds/pop.wav", _make_sound([
		{from = 520.0, to = 1250.0, length = 0.09, delay = 0.0, gain = 1.0},
		{from = 900.0, to = 1900.0, length = 0.06, delay = 0.05, gain = 0.45},
	]))
	quit()

func _save(path: String, wav: AudioStreamWAV):
	var error := wav.save_to_wav(ProjectSettings.globalize_path(path))
	if error != OK:
		push_error("Couldn't write %s: %s" % [path, error_string(error)])
	else:
		print("Wrote ", path)

## The sweep is exponential, as a real bubble's pitch rises, and each bubble
## fades in over 3 ms so it starts without a click.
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
