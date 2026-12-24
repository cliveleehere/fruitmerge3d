extends SceneTree
## Run with godot --headless --path . -s res://tests/recap_gif.gd

class TestMaker extends GifMaker:
	# Replace only the footer render so the test needs no display.
	func _draw_frame(size: Vector2i, _caption: String, _include_grain: bool) -> Image:
		var frame := Image.create_empty(size.x + BORDER * 2, size.y + BORDER + BAND, false, Image.FORMAT_RGB8)
		frame.fill(PAPER_COLOR)
		return frame

func _initialize():
	await process_frame
	_check_merge_filter()
	_check_limits()
	assert(not GifEncoder.PALETTE.get_data().slice(768).has(GifEncoder.TRANSPARENT))
	var paper := Image.create_empty(90, 142, false, Image.FORMAT_RGB8)
	paper.fill(GifMaker.PAPER_COLOR)
	GifMaker._round_corners(paper)
	for x in [0, 89]:
		for y in [0, 141]:
			assert(paper.get_pixel(x, y).a == 0)
		assert(paper.get_pixel(x, 7).a == 1)
	assert(paper.get_pixel(2, 2).a == 1)
	var reference := PackedByteArray()
	for threaded in [false, true]:
		var result := _exercise(threaded)
		if result.is_empty() or (not reference.is_empty() and reference != result):
			quit(1)
			return
		reference = result
	print("GIF scheduling and output checks passed")
	quit()

func _check_merge_filter():
	var recorder := RecapRecorder.new()
	recorder._busy = true # Count events without rendering a viewport.
	var source := Fruit.new()
	var result := Fruit.new()
	recorder._on_node_added(source)
	result.data = Fruit.CATALOG.fruits[-2]
	source.merged.emit(result)
	assert(recorder._events == 0)
	result.data = Fruit.CATALOG.fruits[-1]
	source.merged.emit(result)
	assert(recorder._events == 1)
	source.merged.emit(null)
	assert(recorder._events == 2)
	recorder._stopped = true
	source.merged.emit(null)
	assert(recorder._events == 2)
	source.free()
	result.free()
	assert(recorder.gif_maker == null)
	recorder.free()

func _check_limits():
	var recorder := RecapRecorder.new()
	recorder.gif_maker = TestMaker.new()
	recorder.mobile_limits = true
	# Incompressible snapshots hit the byte limit before the frame limit.
	var data := PackedByteArray()
	data.resize(512 * 512 * 3)
	var rng := RandomNumberGenerator.new()
	for i in range(0, data.size(), 4):
		data.encode_u32(i, rng.randi())
	var noisy := Image.create_from_data(512, 512, false, Image.FORMAT_RGB8, data)
	for fast in [false, true]:
		var picture := GifEncoder.Picture.new(noisy, 0, fast)
		assert(picture.decode().get_data() == data)
	for i in 50:
		if i % recorder._stride == 0:
			recorder._add(noisy, i)
		assert(recorder._stored_bytes <= RecapRecorder.MOBILE_BYTES)
	assert(recorder._stride == 2)
	recorder.gif_maker.free()
	recorder.free()

	recorder = RecapRecorder.new()
	recorder.gif_maker = TestMaker.new()
	recorder.mobile_limits = false
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	for i in 400:
		recorder._add(image, i)
	assert(recorder.frames.size() == 400)
	recorder.gif_maker.free()
	recorder.free()

func _exercise(threaded: bool) -> PackedByteArray:
	var recorder := RecapRecorder.new()
	var maker := TestMaker.new()
	recorder.gif_maker = maker
	maker.use_thread = threaded
	recorder.mobile_limits = true
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGB8)
	for i in 100:
		image.fill(Color.from_hsv(i / 100.0, 1.0, 1.0))
		recorder._add(image, i)
		assert(recorder.frames.back().decode().get_data() == image.get_data())
	assert(recorder._stored_bytes < 100 * 64 * 64)
	maker.rest()
	maker._process(1.0 / 30)
	assert(not maker._encoder)
	maker._resume_at = 0
	_drive(maker, true)
	assert(maker.encoded_frame_count() == 99)
	assert(not recorder.frames[99].blocks.is_empty())
	assert(recorder.frames[0].blocks.is_empty())
	recorder._add(image, 100, true)
	maker.make(recorder.frames, 1.5, "test")
	assert(maker.progress > 0.95 and maker.progress < 1.0)
	_drive(maker, false)
	assert(maker.progress == 1.0)
	assert(maker.encoded_frame_count() == 101)
	var result := maker.gif
	_check(result, 101, 100)
	for picture in recorder.frames:
		assert(picture.blocks.is_empty())
	var cold := TestMaker.new()
	cold.use_thread = threaded
	cold.prioritize_finish()
	cold.make(recorder.frames, 1.5, "test")
	_drive(cold, false)
	assert(result == cold.gif)
	cold.free()
	maker.free()

	recorder.frames = []
	recorder._stored_bytes = 0
	maker = TestMaker.new()
	maker.use_thread = threaded
	recorder.gif_maker = maker
	for i in 1001:
		if i % recorder._stride == 0:
			recorder._add(image, i)
		if i == 359:
			maker._last_tick = Time.get_ticks_usec()
			maker._process(1.0 / 60)
			assert(maker._encoder != null)
		assert(recorder.frames.size() <= RecapRecorder.MOBILE_FRAMES)
	recorder._add(image, 1001, true)
	assert(recorder._stride == 4 and recorder.frames[0].event == 0)
	maker.make(recorder.frames, 1.5, "test")
	_drive(maker, false)
	_check(maker.gif, 252, 1001)
	maker.free()
	recorder.free()

	var interrupted := TestMaker.new()
	interrupted.use_thread = threaded
	root.add_child(interrupted)
	interrupted.prepare([GifEncoder.Picture.new(image, 0), GifEncoder.Picture.new(image, 1)], false)
	interrupted._last_tick = Time.get_ticks_usec()
	interrupted._process(1.0 / 60)
	assert(interrupted._encoder != null)
	interrupted.free()
	return result

func _check(data: PackedByteArray, count: int, events: int):
	assert(data.slice(0, 6).get_string_from_ascii() == "GIF89a")
	var offset := 13 + 768 + 19
	var elapsed := 0
	for i in count:
		assert(data[offset] == 0x21 and data[offset + 1] == 0xF9)
		assert(data[offset + 3] == (5 if i == 0 else 4))
		assert(data[offset + 6] == GifEncoder.TRANSPARENT)
		if i == 0:
			# The first two 9-bit codes are CLEAR and the top-left pixel.
			assert((data.decode_u32(offset + 20) >> 9) & 511 == GifEncoder.TRANSPARENT)
		var delay := data.decode_u16(offset + 4)
		if i == count - 1:
			assert(delay == 150)
		else:
			elapsed += delay
		offset += 19
		while data[offset]:
			offset += data[offset] + 1
		offset += 1
	assert(offset == data.size() - 1 and data[offset] == 0x3B)
	assert(elapsed == roundi(events * 100.0 / 12.0))

func _drive(maker: GifMaker, playing: bool):
	var timeout := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < timeout:
		maker._process(1.0 / 60)
		if playing and not maker._encoder and maker._next == maker._pictures.size():
			return
		if not maker.gif.is_empty():
			return
		if maker.use_thread:
			OS.delay_usec(200)
	assert(false, "GIF work timed out")
