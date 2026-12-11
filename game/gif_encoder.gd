class_name GifEncoder
extends RefCounted
## Encodes frames of the same size as an animated GIF that loops forever.
##
## Colours: one palette of up to 256 for all frames, by median cut over the
## frames' colours (5 bits per channel). Each frame after the first stores
## only the band of rows that changed, which keeps time-lapses of a mostly
## still scene small and quick to encode.
##
## Plain GDScript, so slow for big images: run it on a thread (see
## GifMaker). `progress` goes from 0 to 1 as it works; set `cancelled` to stop
## early (encode() then returns an empty array).

var progress := 0.0
var cancelled := false

## `frames`: images all the same size. `delays`: how long each frame shows, in
## hundredths of a second.
func encode(frames: Array[Image], delays: PackedInt32Array) -> PackedByteArray:
	if frames.is_empty():
		return PackedByteArray()
	var width := frames[0].get_width()
	var height := frames[0].get_height()
	var pixels: Array[PackedByteArray] = []
	for image in frames:
		var rgb := image.duplicate() as Image
		rgb.convert(Image.FORMAT_RGB8)
		pixels.append(rgb.get_data())

	var palette := _make_palette(pixels)
	if cancelled:
		return PackedByteArray()

	# Index each frame, keeping only the rows that changed since the frame
	# before. A frame that didn't change at all adds its time to the last one.
	var parts: Array[Dictionary] = []  # {top, rows, indices, delay}
	var previous := PackedByteArray()
	for f in pixels.size():
		var indices := _index(pixels[f], palette)
		var top := 0
		var bottom := height - 1
		if not previous.is_empty():
			while top < height and _row(indices, top, width) == _row(previous, top, width):
				top += 1
			if top == height:
				parts.back().delay += delays[f]
				continue
			while _row(indices, bottom, width) == _row(previous, bottom, width):
				bottom -= 1
		parts.append({
			top = top, rows = bottom - top + 1, delay = delays[f],
			indices = indices.slice(top * width, (bottom + 1) * width),
		})
		previous = indices
		progress = 0.1 + 0.4 * (f + 1) / pixels.size()
		if cancelled:
			return PackedByteArray()

	var out := PackedByteArray()
	out.append_array("GIF89a".to_ascii_buffer())
	_u16(out, width)
	_u16(out, height)
	out.append_array([0xF7, 0, 0])  # Global palette of 256 colours follows.
	out.append_array(palette.colors)
	# Loop forever (the NETSCAPE2.0 extension).
	out.append_array([0x21, 0xFF, 0x0B])
	out.append_array("NETSCAPE2.0".to_ascii_buffer())
	out.append_array([3, 1, 0, 0, 0])
	for i in parts.size():
		var part: Dictionary = parts[i]
		# Graphic control: leave the frame in place under the next (disposal
		# 1), and how long to show it.
		out.append_array([0x21, 0xF9, 4, 0x04])
		_u16(out, part.delay)
		out.append_array([0, 0])
		# Image descriptor: this frame's band of rows, full width.
		out.append(0x2C)
		_u16(out, 0)
		_u16(out, part.top)
		_u16(out, width)
		_u16(out, part.rows)
		out.append(0)
		out.append(8)  # Minimum LZW code size.
		out.append_array(_blocks(_lzw(part.indices)))
		progress = 0.5 + 0.5 * (i + 1) / parts.size()
		if cancelled:
			return PackedByteArray()
	out.append(0x3B)
	return out

func _row(indices: PackedByteArray, y: int, width: int) -> PackedByteArray:
	return indices.slice(y * width, (y + 1) * width)

func _u16(out: PackedByteArray, value: int):
	out.append(value & 0xFF)
	out.append((value >> 8) & 0xFF)

## Colour key: the top 5 bits of each channel.
static func _key(r: int, g: int, b: int) -> int:
	return ((r >> 3) << 10) | ((g >> 3) << 5) | (b >> 3)

## The palette: {colors: 768 bytes of RGB, lookup: colour key -> palette index
## (-1 where not worked out yet)}.
func _make_palette(pixels: Array[PackedByteArray]) -> Dictionary:
	# How often each colour key appears, from every other pixel.
	var counts := PackedInt32Array()
	counts.resize(32768)
	for data in pixels:
		for i in range(0, data.size(), 6):
			counts[_key(data[i], data[i + 1], data[i + 2])] += 1
	var keys := PackedInt32Array()
	for k in 32768:
		if counts[k] > 0:
			keys.append(k)

	# Median cut: keep splitting the box of colours that is widest (weighted
	# by how many pixels it covers) at its median, until there are 256.
	var boxes: Array[Dictionary] = [_box(keys, counts)]
	while boxes.size() < 256:
		var best := -1
		for b in boxes.size():
			if boxes[b].keys.size() > 1 and (best == -1 or boxes[b].score > boxes[best].score):
				best = b
		if best == -1:
			break
		var halves := _split(boxes[best], counts)
		boxes[best] = halves[0]
		boxes.append(halves[1])
		if cancelled:
			break

	var colors := PackedByteArray()
	colors.resize(768)
	var lookup := PackedInt32Array()
	lookup.resize(32768)
	lookup.fill(-1)
	for b in boxes.size():
		var r := 0.0
		var g := 0.0
		var bl := 0.0
		var total := 0.0
		for k in boxes[b].keys:
			var n := float(counts[k])
			r += ((k >> 10) & 31) * n
			g += ((k >> 5) & 31) * n
			bl += (k & 31) * n
			total += n
			lookup[k] = b
		colors[b * 3] = mini(255, int(r / total * 8.0 + 4.0))
		colors[b * 3 + 1] = mini(255, int(g / total * 8.0 + 4.0))
		colors[b * 3 + 2] = mini(255, int(bl / total * 8.0 + 4.0))
	progress = 0.1
	return {colors = colors, lookup = lookup, size = boxes.size()}

## A box of colour keys: the keys, which channel is widest, and how much it
## needs splitting (that width times the pixels it covers).
func _box(keys: PackedInt32Array, counts: PackedInt32Array) -> Dictionary:
	var lo := [31, 31, 31]
	var hi := [0, 0, 0]
	var population := 0
	for k in keys:
		var c := [(k >> 10) & 31, (k >> 5) & 31, k & 31]
		for ch in 3:
			lo[ch] = mini(lo[ch], c[ch])
			hi[ch] = maxi(hi[ch], c[ch])
		population += counts[k]
	var axis := 0
	for ch in 3:
		if hi[ch] - lo[ch] > hi[axis] - lo[axis]:
			axis = ch
	return {keys = keys, axis = axis, score = float(hi[axis] - lo[axis] + 1) * population}

## Split a box in two along its widest channel, at the median pixel.
func _split(box: Dictionary, counts: PackedInt32Array) -> Array[Dictionary]:
	var shift: int = [10, 5, 0][box.axis]
	# Sort by the channel: put it above the key, sort the numbers, take it off.
	var sorted := PackedInt32Array()
	for k in box.keys:
		sorted.append((((k >> shift) & 31) << 15) | k)
	sorted.sort()
	var population := 0
	for v in sorted:
		population += counts[v & 0x7FFF]
	var running := 0
	var cut := 1
	for i in sorted.size() - 1:
		running += counts[sorted[i] & 0x7FFF]
		cut = i + 1
		if running * 2 >= population:
			break
	var first := PackedInt32Array()
	var second := PackedInt32Array()
	for i in sorted.size():
		if i < cut:
			first.append(sorted[i] & 0x7FFF)
		else:
			second.append(sorted[i] & 0x7FFF)
	return [_box(first, counts), _box(second, counts)]

## A frame's RGB bytes as palette indices.
func _index(data: PackedByteArray, palette: Dictionary) -> PackedByteArray:
	var lookup: PackedInt32Array = palette.lookup
	var out := PackedByteArray()
	out.resize(data.size() / 3)
	for p in out.size():
		var i := p * 3
		var key := _key(data[i], data[i + 1], data[i + 2])
		var index := lookup[key]
		if index < 0:
			# A colour the palette sampling missed: use the nearest colour.
			index = _nearest(key, palette)
			lookup[key] = index
		out[p] = index
	return out

func _nearest(key: int, palette: Dictionary) -> int:
	var colors: PackedByteArray = palette.colors
	var r := ((key >> 10) & 31) * 8 + 4
	var g := ((key >> 5) & 31) * 8 + 4
	var b := (key & 31) * 8 + 4
	var best := 0
	var best_distance := 1 << 30
	for i in palette.size:
		var dr := colors[i * 3] - r
		var dg := colors[i * 3 + 1] - g
		var db := colors[i * 3 + 2] - b
		var distance := dr * dr + dg * dg + db * db
		if distance < best_distance:
			best_distance = distance
			best = i
	return best

## GIF's LZW compression of palette indices (8-bit codes to start with).
func _lzw(indices: PackedByteArray) -> PackedByteArray:
	const CLEAR := 256
	const END := 257
	var out := PackedByteArray()
	var bits := 0
	var bit_count := 0
	var code_size := 9
	var next_code := END + 1
	var table := {}

	# Codes go in least significant bit first. (Written out in each place
	# rather than in a lambda: lambdas can't change the locals around them.)
	bits |= CLEAR << bit_count
	bit_count += code_size
	while bit_count >= 8:
		out.append(bits & 0xFF)
		bits >>= 8
		bit_count -= 8

	var prefix := int(indices[0])
	for i in range(1, indices.size()):
		var k := int(indices[i])
		var key := (prefix << 8) | k
		var found: int = table.get(key, -1)
		if found != -1:
			prefix = found
			continue
		bits |= prefix << bit_count
		bit_count += code_size
		while bit_count >= 8:
			out.append(bits & 0xFF)
			bits >>= 8
			bit_count -= 8
		if next_code == 4096:
			# The table is full: start a new one.
			bits |= CLEAR << bit_count
			bit_count += code_size
			while bit_count >= 8:
				out.append(bits & 0xFF)
				bits >>= 8
				bit_count -= 8
			table.clear()
			next_code = END + 1
			code_size = 9
		else:
			# Codes grow a bit once the next one wouldn't fit, in step with
			# what the decoder does.
			if next_code >= (1 << code_size):
				code_size += 1
			table[key] = next_code
			next_code += 1
		prefix = k

	for code in [prefix, END]:
		bits |= code << bit_count
		bit_count += code_size
		while bit_count >= 8:
			out.append(bits & 0xFF)
			bits >>= 8
			bit_count -= 8
	if bit_count > 0:
		out.append(bits & 0xFF)
	return out

## Data split into GIF sub-blocks of at most 255 bytes, then an empty one.
func _blocks(data: PackedByteArray) -> PackedByteArray:
	var out := PackedByteArray()
	for start in range(0, data.size(), 255):
		var chunk := data.slice(start, start + 255)
		out.append(chunk.size())
		out.append_array(chunk)
	out.append(0)
	return out
