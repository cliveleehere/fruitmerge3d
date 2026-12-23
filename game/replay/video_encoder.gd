extends RefCounted
## FFmpeg is optional on native builds. The web uses the browser's AVC encoder.
const WebVideo = preload("res://game/replay/web_video.gd")
var progress := 0.0
var _job: JavaScriptObject
var _api: JavaScriptObject
var _thread: Thread
var _cancelled := false
var _native_progress := 0.0
var _mutex := Mutex.new()

static func executable() -> String:
	var name := "ffmpeg.exe" if OS.get_name() == "Windows" else "ffmpeg"
	var separator := ";" if OS.get_name() == "Windows" else ":"
	for folder in OS.get_environment("PATH").split(separator, false):
		var path := folder.path_join(name)
		if FileAccess.file_exists(path):
			return path
	return ""

static func available() -> bool:
	return OS.has_feature("web") or not executable().is_empty()

func encode(tree: SceneTree, pictures: Array[GifEncoder.Picture], paper: Image, hold: float) -> PackedByteArray:
	if OS.has_feature("web"):
		return await _encode_web(tree, pictures, paper, hold)
	var ffmpeg := executable()
	if ffmpeg.is_empty():
		return PackedByteArray()
	_thread = Thread.new()
	if _thread.start(_encode_native.bind(ffmpeg, pictures, paper, hold)) != OK:
		_thread = null
		return PackedByteArray()
	while _thread and _thread.is_alive():
		_mutex.lock()
		progress = _native_progress
		_mutex.unlock()
		await tree.process_frame
	if not _thread:
		return PackedByteArray()
	var result: PackedByteArray = _thread.wait_to_finish()
	_thread = null
	return result

## H.264 4:2:0 needs even dimensions. Use an opaque paper frame for the video.
static func compose(paper: Image, picture: GifEncoder.Picture) -> Image:
	var frame := paper.duplicate() as Image
	frame.blit_rect(picture.decode(), Rect2i(Vector2i.ZERO, picture.size), Vector2i.ONE * ((paper.get_width() - picture.size.x) / 2))
	var size := frame.get_size()
	if size.x % 2 or size.y % 2:
		frame.resize(size.x + size.x % 2, size.y + size.y % 2)
	return frame

func _encode_web(tree: SceneTree, pictures: Array[GifEncoder.Picture], paper: Image, hold: float) -> PackedByteArray:
	JavaScriptBridge.eval(WebVideo.SCRIPT, true)
	_api = JavaScriptBridge.get_interface("window").cartfulVideo
	var size := paper.get_size()
	_job = _api.start(size.x + size.x % 2, size.y + size.y % 2)
	var deadline := Time.get_ticks_msec() + 10000
	while _job and _job.state == "starting" and Time.get_ticks_msec() < deadline:
		await tree.process_frame
	var slice_start := Time.get_ticks_usec()
	for i in pictures.size():
		if not _job or _job.state != "ready":
			break
		deadline = Time.get_ticks_msec() + 10000
		while _job and _job.state == "ready" and _job.encoder.encodeQueueSize > 4 and Time.get_ticks_msec() < deadline:
			await tree.process_frame
		if not _job or _job.state != "ready" or Time.get_ticks_msec() >= deadline:
			break
		var frame := compose(paper, pictures[i])
		frame.convert(Image.FORMAT_RGBA8)
		if not _api.submit(_job, Marshalls.raw_to_base64(frame.get_data()), GifEncoder.delay_cs(pictures, i, hold)):
			break
		progress = float(i + 1) / pictures.size() * 0.95
		if Time.get_ticks_usec() - slice_start >= 8000:
			await tree.process_frame
			slice_start = Time.get_ticks_usec()
	if _job and _job.state == "ready" and progress >= 0.95:
		_api.finish(_job)
		deadline = Time.get_ticks_msec() + 15000
		while _job and _job.state == "finishing" and Time.get_ticks_msec() < deadline:
			await tree.process_frame
	var result := PackedByteArray()
	if _job and _job.state == "done":
		result = Marshalls.base64_to_raw(_job.result)
	cancel()
	return result

func _encode_native(ffmpeg: String, pictures: Array[GifEncoder.Picture], paper: Image, hold: float) -> PackedByteArray:
	var base := OS.get_cache_dir().path_join("cartful-replay-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var raw_path := base + ".rgb"
	var output_path := base + ".mp4"
	var file := FileAccess.open(raw_path, FileAccess.WRITE)
	if not file:
		return PackedByteArray()
	var size := Vector2i.ZERO
	for i in pictures.size():
		if _is_cancelled():
			break
		var frame := compose(paper, pictures[i])
		frame.convert(Image.FORMAT_RGB8)
		size = frame.get_size()
		var data := frame.get_data()
		var repeats := pictures[i + 1].event - pictures[i].event if i + 1 < pictures.size() else maxi(1, roundi(hold * 12))
		for sample in repeats:
			if _is_cancelled():
				break
			file.store_buffer(data)
		_mutex.lock()
		_native_progress = float(i + 1) / pictures.size() * 0.4
		_mutex.unlock()
	file.close()
	var result := PackedByteArray()
	if not _is_cancelled():
		var args := PackedStringArray(["-v", "error", "-nostdin", "-f", "rawvideo", "-pixel_format", "rgb24", "-video_size",
			"%dx%d" % [size.x, size.y], "-framerate", "12", "-i", raw_path, "-c:v", "libx264", "-preset", "veryfast",
			"-crf", "18", "-pix_fmt", "yuv420p", "-movflags", "+faststart", output_path])
		var pid := OS.create_process(ffmpeg, args)
		var deadline := Time.get_ticks_msec() + 60000
		if pid > 0:
			while OS.is_process_running(pid):
				if _is_cancelled() or Time.get_ticks_msec() >= deadline:
					OS.kill(pid)
					break
				OS.delay_msec(10)
			if not _is_cancelled() and OS.get_process_exit_code(pid) == 0:
				result = FileAccess.get_file_as_bytes(output_path)
	DirAccess.remove_absolute(raw_path)
	if FileAccess.file_exists(output_path):
		DirAccess.remove_absolute(output_path)
	return result

func _is_cancelled() -> bool:
	_mutex.lock()
	var cancelled := _cancelled
	_mutex.unlock()
	return cancelled

func cancel():
	_mutex.lock()
	_cancelled = true
	_mutex.unlock()
	if _job:
		_api.cancel(_job)
		_job = null
	if _thread:
		_thread.wait_to_finish()
		_thread = null
