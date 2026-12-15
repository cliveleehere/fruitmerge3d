extends SceneTree
## Run with godot --headless --path . -s res://tests/recap_gif.gd

class TestMaker extends GifMaker:
	# Replace only the footer render so the test needs no display.
	func _draw_frame(size: Vector2i, _caption: String) -> Image:
		var frame := Image.create_empty(size.x + BORDER * 2, size.y + BORDER + BAND, false, Image.FORMAT_RGB8)
		frame.fill(PAPER_COLOR)
		return frame

func _initialize():
	await process_frame
	var reference := PackedByteArray()
	for threaded in [false, true]:
		var result := _exercise(threaded)
		if result.is_empty() or (not reference.is_empty() and reference != result):
			quit(1)
			return
		reference = result
	print("GIF scheduling and output checks passed")
	quit()

func _exercise(threaded: bool) -> PackedByteArray:
	var recorder := RecapRecorder.new()
	recorder.max_frames = 100
	recorder.gif_maker.free()
	var maker := TestMaker.new()
	recorder.gif_maker = maker
	maker.use_thread = threaded
	for i in 100:
		var picture := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
		picture.fill(Color.from_hsv(i / 100.0, 1.0, 1.0))
		recorder._add(picture)

	# No work on a steady 30 fps device or immediately after a drop.
	for i in 20:
		maker._process(1.0 / 30)
	assert(maker._cache.is_empty() and not maker._encoder)
	maker._resume_at = 0
	maker.rest()
	maker._process(1.0 / 60)
	assert(not maker._encoder)
	maker._resume_at = 0
	_drive(maker, true)
	assert(maker._cache.size() == maker.max_frames - 1)

	# Cross the recording limit. Dropped pictures must not stay cached.
	recorder._add(recorder.frames[0].duplicate())
	assert(recorder.frames.size() == 51 and recorder._stride == 2)
	for picture in maker._cache:
		assert(recorder.frames.has(picture))
	maker.make(recorder.frames, 4.0, 1.5, "test")
	_drive(maker, false)
	var result := maker.gif
	assert(result.slice(0, 6).get_string_from_ascii() == "GIF89a" and result[-1] == 0x3B)
	maker.free()

	var cold := TestMaker.new()
	cold.use_thread = threaded
	cold.make(recorder.frames, 4.0, 1.5, "test")
	_drive(cold, false)
	assert(result == cold.gif)
	cold.free()
	recorder.free()

	# Simulate leaving during a partially encoded picture or active worker.
	var interrupted := TestMaker.new()
	interrupted.use_thread = threaded
	root.add_child(interrupted)
	var image := Image.create_empty(240, 240, false, Image.FORMAT_RGB8)
	interrupted.prepare([image, image.duplicate()], false)
	interrupted._last_tick = Time.get_ticks_usec()
	interrupted._process(1.0 / 60)
	assert(interrupted._encoder != null)
	interrupted.free()
	return result

func _drive(maker: GifMaker, playing: bool):
	var timeout := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < timeout:
		maker._process(1.0 / 60)
		if playing and not maker._encoder and maker._pending.is_empty():
			return
		if not maker.gif.is_empty():
			return
		if maker.use_thread:
			OS.delay_usec(200)
	assert(false, "GIF work timed out")
