extends SceneTree
## Run capture_gif_palette.gd first, then --headless -s res://game/bake_gif_palette.gd.
## Quantize in the same RGB555 bins used by GifEncoder. Fit the colors to
## actual pixel means, including the score footer and rare late-game fruit.
const DIR := "res://.godot/gif_samples/"
const BINS := 32768
const COLORS := GifEncoder.TRANSPARENT
var totals := PackedVector3Array()
var counts := PackedInt32Array()

func _initialize():
	totals.resize(BINS)
	counts.resize(BINS)
	var files := FileAccess.get_file_as_string(DIR + "samples.txt").split("\n", false)
	for round_index in 4:
		var samples := 0
		for file in files:
			if file.begins_with(str(round_index) + "_") and file.ends_with(".png"):
				_sample(DIR + file, 5 if round_index == 3 else 1)
				samples += 1
		if samples == 0:
			push_error("Missing replay screenshots for round %d" % round_index)
			quit(1)
			return
	_sample(DIR + "footer.png", 3)
	var keys := PackedInt32Array()
	for key in BINS:
		if counts[key]:
			totals[key] /= counts[key]
			keys.append(key)
	if keys.size() < COLORS:
		quit(1)
		return
	var palette := _fit(keys)
	var data := PackedByteArray()
	for color in palette:
		data.append(roundi(color.x))
		data.append(roundi(color.y))
		data.append(roundi(color.z))
	data.resize(768) # Index 255 is reserved for transparency.
	for key in BINS:
		var center := Vector3((key >> 10) * 8 + 4, ((key >> 5) & 31) * 8 + 4, (key & 31) * 8 + 4)
		data.append(_nearest(totals[key] if counts[key] else center, palette))
	var table := Image.create_from_data(256, 131, false, Image.FORMAT_R8, data)
	print("Baked ", COLORS, " colors from ", keys.size(), " occupied RGB555 bins")
	quit(ResourceSaver.save(table, "res://game/gif_palette.res", ResourceSaver.FLAG_COMPRESS))

func _sample(path: String, weight: int):
	var image := Image.load_from_file(path)
	image.convert(Image.FORMAT_RGB8)
	var pixels := image.get_data()
	for i in range(0, pixels.size(), 3):
		var key := ((pixels[i] >> 3) << 10) | ((pixels[i + 1] >> 3) << 5) | (pixels[i + 2] >> 3)
		totals[key] += Vector3(pixels[i], pixels[i + 1], pixels[i + 2]) * weight
		counts[key] += weight

func _nearest(point: Vector3, palette: PackedVector3Array) -> int:
	var best := 0
	var distance := INF
	for i in palette.size():
		var d := point.distance_squared_to(palette[i])
		if d < distance:
			best = i
			distance = d
	return best

func _fit(keys: PackedInt32Array) -> PackedVector3Array:
	# Start with the paper, then pick distant colors. Temper the pixel
	# frequencies so a large, nearly static floor cannot dominate the fruit.
	var palette := PackedVector3Array([Vector3(255, 250, 240)])
	var distances := PackedFloat64Array()
	distances.resize(BINS)
	distances.fill(INF)
	while palette.size() < COLORS:
		var best := -1.0
		var next := 0
		for key in keys:
			distances[key] = minf(distances[key], totals[key].distance_squared_to(palette[-1]))
			var score := distances[key] * sqrt(counts[key])
			if score > best:
				best = score
				next = key
		palette.append(totals[next])
	# Weighted Lloyd iterations refine the initial representatives.
	for iteration in 8:
		var sums := PackedVector3Array()
		var weights := PackedFloat64Array()
		sums.resize(COLORS)
		weights.resize(COLORS)
		for key in keys:
			var index := _nearest(totals[key], palette)
			var weight := pow(counts[key], 0.75)
			sums[index] += totals[key] * weight
			weights[index] += weight
		for i in COLORS:
			if weights[i] > 0:
				palette[i] = sums[i] / weights[i]
	return palette
