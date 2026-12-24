extends SceneTree
## Run capture_gif_palette.gd first, then this script headless with FFmpeg on PATH.
## The warm GIF measures only the remaining game-over work after gameplay encoding.

class BenchMaker extends GifMaker:
	func _draw_frame(_size: Vector2i, _caption: String, _include_grain: bool) -> Image:
		return Image.load_from_file("res://.godot/gif_samples/footer.png")

func _initialize():
	await process_frame
	root.get_node("Music").stop()
	var files := FileAccess.get_file_as_string("res://.godot/gif_samples/samples.txt").split("\n", false)
	if files.is_empty():
		push_error("Run capture_gif_palette.gd first to create real game samples.")
		quit(1)
		return
	var pictures: Array[GifEncoder.Picture] = []
	for i in files.size():
		var image := Image.load_from_file("res://.godot/gif_samples/" + files[i].strip_edges())
		pictures.append(GifEncoder.Picture.new(image, i))
	for mode: String in ["cold GIF", "warm GIF", "MP4"]:
		var video := mode == "MP4"
		var maker := BenchMaker.new()
		maker.prefer_video = video
		root.add_child(maker)
		maker.prioritize_finish()
		if mode == "warm GIF":
			maker.prepare(pictures, false)
			while maker.encoded_frame_count() < pictures.size() - 1:
				await process_frame
		var start := Time.get_ticks_usec()
		maker.make(pictures, 1.5, "test")
		await maker.finished
		var ext := maker.replay_extension()
		var data := maker.replay_bytes()
		print("BENCH ", mode, " (", ext, ") ", " ", pictures.size(), " pictures, ", (Time.get_ticks_usec() - start) / 1000.0, " ms, ", data.size(), " bytes; cache ", OS.get_cache_dir())
		var file := FileAccess.open("res://.export/recap-benchmark." + ext, FileAccess.WRITE)
		file.store_buffer(data)
		file.close()
		maker.queue_free()
		await process_frame
		if video and ext != "mp4":
			quit(1)
			return
	quit()
