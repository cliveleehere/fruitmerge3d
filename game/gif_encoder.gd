class_name GifEncoder
extends RefCounted
## One independently compressed picture. Its position and delay aren't known
## until the recorder picks the final frames. Only the first needs the footer.

const PALETTE := preload("res://game/gif_palette.res")
const CLEAR := 256
const END := 257

var cancelled := false
var blocks := PackedByteArray()
var _colors := PALETTE.get_data()
var _pixels: PackedByteArray
var _stride: int
var _offset := 0
var _prefix := -1
var _table := {}
var _bits := 0
var _bit_count := 0
var _code_size := 9
var _next_code := END + 1
var _block_start := 0

func _init(image: Image):
	if image.get_format() != Image.FORMAT_RGB8 and image.get_format() != Image.FORMAT_RGBA8:
		image = image.duplicate()
		image.convert(Image.FORMAT_RGB8)
	_stride = 3 if image.get_format() == Image.FORMAT_RGB8 else 4
	_pixels = image.get_data()
	blocks.append(0) # Filled in when this GIF data block ends.
	_write(CLEAR)

## A zero deadline runs to completion on a worker. Check often enough that
## even a single frame's colour mapping and LZW can span many browser ticks.
func advance(deadline: int = 0) -> bool:
	while _offset < _pixels.size():
		if cancelled or (deadline and Time.get_ticks_usec() >= deadline):
			return false
		var stop := mini(_pixels.size(), _offset + 128 * _stride)
		while _offset < stop:
			var key := ((_pixels[_offset] >> 3) << 10) | ((_pixels[_offset + 1] >> 3) << 5) | (_pixels[_offset + 2] >> 3)
			var k := _colors[768 + key]
			_offset += _stride
			if _prefix < 0:
				_prefix = k
				continue
			var pair := (_prefix << 8) | k
			var found: int = _table.get(pair, -1)
			if found != -1:
				_prefix = found
				continue
			_write(_prefix)
			if _next_code == 4096:
				_write(CLEAR)
				_table.clear()
				_next_code = END + 1
				_code_size = 9
			else:
				if _next_code == 1 << _code_size:
					_code_size += 1
				_table[pair] = _next_code
				_next_code += 1
			_prefix = k

	_write(_prefix)
	# The decoder adds one last dictionary entry when it reads the prefix.
	if _next_code == 1 << _code_size and _code_size < 12:
		_code_size += 1
	_write(END)
	if _bit_count:
		_byte(_bits & 255)
	var remaining := blocks.size() - _block_start - 1
	if remaining:
		blocks[_block_start] = remaining
		blocks.append(0)
	return true

func _write(code: int):
	_bits |= code << _bit_count
	_bit_count += _code_size
	while _bit_count >= 8:
		_byte(_bits & 255)
		_bits >>= 8
		_bit_count -= 8

func _byte(value: int):
	blocks.append(value)
	if blocks.size() - _block_start == 256:
		blocks[_block_start] = 255
		_block_start = blocks.size()
		blocks.append(0)

static func _u16(out: PackedByteArray, value: int):
	out.append(value & 255)
	out.append((value >> 8) & 255)

## Leave the first frame's paper and caption in place. All subsequent
## pictures overwrite the whole square, so dropping frames never breaks it.
static func assemble(pictures: Array[Image], cache: Dictionary, border: int, length: float, hold: float) -> PackedByteArray:
	var out := "GIF89a".to_ascii_buffer()
	_u16(out, pictures[0].get_width())
	_u16(out, pictures[0].get_height())
	out.append_array([0xF7, 0, 0])
	out.append_array(PALETTE.get_data().slice(0, 768))
	out.append_array([0x21, 0xFF, 0x0B])
	out.append_array("NETSCAPE2.0".to_ascii_buffer())
	out.append_array([3, 1, 0, 0, 0])
	var delay := clampi(roundi(length * 100.0 / pictures.size()), 3, 12)
	for i in pictures.size():
		var image := pictures[i]
		var inset := 0 if i == 0 else border
		out.append_array([0x21, 0xF9, 4, 0x04])
		_u16(out, maxi(roundi(hold * 100.0), delay) if i == pictures.size() - 1 else delay)
		out.append_array([0, 0, 0x2C])
		_u16(out, inset)
		_u16(out, inset)
		_u16(out, image.get_width())
		_u16(out, image.get_height())
		out.append_array([0, 8])
		out.append_array(cache[image])
	out.append(0x3B)
	return out
