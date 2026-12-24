class_name GifMaker
extends Node

signal finished

## Laid out like the recap photo on the game-over screen (GameOver), which
## shows the 240 px pictures at 220: its 12 px margin and captions scaled up
## to match. Leave room for the underline and the shared bottom margin.
const BORDER := 13
const PHOTO_RADIUS := 6
const PHOTO_BOTTOM_MARGIN := 6
const BAND := 73
const CAPTION_SIZE := 22
## The photo's paper: GameOver uses it too, so the two stay alike.
const PAPER_COLOR := Color(1.0, 0.98, 0.94)

## A small repeating tile keeps the paper texture still as the replay advances.
static func paper_grain(for_export := false) -> ImageTexture:
	var tile := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	for y in tile.get_height():
		for x in tile.get_width():
			var sample := rng.randf()
			var opacity := 0.075 * sample * sample if for_export else 0.03 * sample
			tile.set_pixel(x, y, Color(0.32, 0.16, 0.1, opacity))
	return ImageTexture.create_from_image(tile)

static func caption(merges: int) -> String:
	return "%d fruits merged!" % [merges]

## Keep the score and the small splash-style signature together in both views.
static func add_footer(parent: Control, text: String, font_size: int) -> RichTextLabel:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(column)
	var score := FruityText.make(text, font_size)
	score.text = "[center]%s[/center]" % text
	score.add_theme_color_override("default_color", FruityText.OUTLINE_COLOR)
	score.add_theme_constant_override("outline_size", 0)
	score.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	column.add_child(score)
	var name: String = ProjectSettings.get_setting("application/config/name")
	var title := FruityText.make(name, roundi(font_size * 0.8))
	title.text = "[center]%s[/center]" % name
	title.add_theme_color_override("default_color", Color("#064b37"))
	title.add_theme_constant_override("outline_size", 0)
	title.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	column.add_child(title)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(center)
	var stripe := HBoxContainer.new()
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stripe.add_theme_constant_override("separation", 0)
	center.add_child(stripe)
	for color in FruityText.COLORS:
		var segment := ColorRect.new()
		segment.color = color
		segment.mouse_filter = Control.MOUSE_FILTER_IGNORE
		segment.custom_minimum_size = Vector2(roundi(font_size * 0.5), roundi(font_size * 0.2))
		stripe.add_child(segment)
	return score

## On a single-threaded browser use short slices only after several smooth
## frames. At game over sharing can use a larger share of the frame.
const PLAY_USEC := 1000
const ORBIT_USEC := 20000
const FINISH_USEC := 30000
const REST_USEC := 150000

var use_thread := not OS.has_feature("web") or OS.has_feature("threads")
const VideoEncoder = preload("res://game/replay/video_encoder.gd")
var prefer_video := false
var mp4 := PackedByteArray()
var _video: VideoEncoder
var gif := PackedByteArray()
var progress := 0.0

var _pictures: Array[GifEncoder.Picture] = []
var _next := 1 # The first picture needs the final score.
var _active: GifEncoder.Picture
var _encoder: GifEncoder
var _task := -1
var _last_tick := 0
var _resume_at := 0
var _budget := 0
var _finishing := false
var _cancelled := false
var _full_size := Vector2i.ZERO
var _hold := 0.0
var _footer: Image
var _completed := 0
var _priority := false
var _group := -1
var _remaining: Array[GifEncoder.Picture] = []

func replay_bytes() -> PackedByteArray:
	return mp4 if not mp4.is_empty() else gif

func replay_extension() -> String:
	return "mp4" if not mp4.is_empty() else "gif"

func replay_progress() -> float:
	return _video.progress if _video else progress

func prioritize_finish():
	_priority = true

func _encode_picture(index: int):
	if _cancelled:
		return
	var picture := _remaining[index]
	var encoder := GifEncoder.new(picture.decode())
	encoder.advance()
	picture.blocks = encoder.blocks

## Avoid starting new work during a burst of drops or merges.
func rest():
	_resume_at = maxi(_resume_at, Time.get_ticks_usec() + REST_USEC)

func prepare(pictures: Array[GifEncoder.Picture], thinned: bool):
	if _cancelled:
		return
	_pictures = pictures
	if thinned:
		_next = 1
		if _active and not pictures.has(_active):
			_encoder.cancelled = true

func encoded_frame_count() -> int:
	if _group != -1:
		return _completed + WorkerThreadPool.get_group_processed_element_count(_group)
	if _finishing:
		return _completed # Assembly clears each picture's blocks.
	# During play the recorder may have dropped previously encoded pictures.
	var count := 0
	for picture in _pictures:
		if not picture.blocks.is_empty():
			count += 1
	return count

func make(pictures: Array[GifEncoder.Picture], hold: float, caption_text: String):
	if pictures.is_empty() or _finishing or _cancelled:
		return
	_hold = hold
	_pictures = pictures
	_completed = encoded_frame_count()
	_finishing = true
	progress = float(_completed) / pictures.size()
	if prefer_video and VideoEncoder.available():
		_video = VideoEncoder.new()
	var frame := await _draw_frame(pictures[0].size, caption_text, _video == null)
	if _cancelled:
		return
	if _video:
		var video := _video
		var video_frame := frame
		_round_corners(video_frame, Color.BLACK)
		var result := await video.encode(get_tree(), pictures, video_frame, hold)
		if _cancelled:
			return
		_video = null
		if not result.is_empty():
			mp4 = result
			progress = 1.0
			set_process(false)
			finished.emit()
			return
		## A failed video export still needs the textured GIF paper.
		frame = await _draw_frame(pictures[0].size, caption_text, true)
		if _cancelled:
			return
	frame.blit_rect(pictures[0].decode(), Rect2i(Vector2i.ZERO, pictures[0].size), Vector2i(BORDER, BORDER))
	_round_corners(frame)
	_full_size = frame.get_size()
	_footer = frame
	_next = 0

## GIF transparency is binary and H.264 uses opaque black in the corners.
## Test pixel centers against the same paper arc for both formats.
static func _round_corners(frame: Image, corner := Color.TRANSPARENT):
	if corner.a < 1.0:
		frame.convert(Image.FORMAT_RGBA8)
	var radius := PHOTO_RADIUS * BORDER / 12.0
	var last := frame.get_size() - Vector2i.ONE
	for y in ceili(radius):
		for x in ceili(radius):
			if Vector2(radius - x - 0.5, radius - y - 0.5).length() <= radius:
				break
			frame.set_pixel(x, y, corner)
			frame.set_pixel(last.x - x, y, corner)
			frame.set_pixel(x, last.y - y, corner)
			frame.set_pixel(last.x - x, last.y - y, corner)

## On slower devices still drain the queue in small slices between bursts.
func _play_budget(now: int, delta: float) -> int:
	var elapsed := maxi(now - _last_tick, roundi(delta * 1000000))
	_last_tick = now
	if elapsed > 20000:
		_budget = 0
		return 500 if now >= _resume_at and elapsed < 50000 else 0
	elif elapsed > 17500:
		_budget = maxi(0, _budget - 250)
	elif now >= _resume_at:
		_budget = mini(PLAY_USEC, _budget + 50)
	return _budget if now >= _resume_at else 0

func _process(delta: float):
	var now := Time.get_ticks_usec()
	var budget := ORBIT_USEC if _finishing else _play_budget(now, delta)
	if _finishing and _priority:
		budget = FINISH_USEC
	if _group != -1:
		if not WorkerThreadPool.is_group_task_completed(_group):
			progress = float(encoded_frame_count()) / _pictures.size()
			return
		WorkerThreadPool.wait_for_group_task_completion(_group)
		_group = -1
		_completed += _remaining.size()
		_remaining.clear()
	if _task != -1:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_complete_picture()
	if _video or (_finishing and _full_size == Vector2i.ZERO):
		return # Still drawing the footer.
	if _encoder and _encoder.cancelled:
		_complete_picture()
	if not budget:
		return
	# Once the footer is encoded, every remaining picture is independent.
	if _priority and _finishing and use_thread and not _encoder and not _footer:
		while _next < _pictures.size():
			if _pictures[_next].blocks.is_empty():
				_remaining.append(_pictures[_next])
			_next += 1
		if not _remaining.is_empty():
			_group = WorkerThreadPool.add_group_task(_encode_picture, _remaining.size(), -1, true)
			return
	var deadline := now + budget
	while true:
		while not _encoder and _next < _pictures.size():
			var picture := _pictures[_next]
			_next += 1
			if picture.blocks.is_empty():
				_active = picture
				_encoder = GifEncoder.new(_footer if _footer else picture.decode())
				_footer = null
		if not _encoder:
			break
		if use_thread:
			_task = WorkerThreadPool.add_task(_encoder.advance)
			break
		if not _encoder.advance(deadline):
			break
		_complete_picture()
		if not _finishing or Time.get_ticks_usec() >= deadline:
			break
	if _finishing:
		progress = float(_completed) / _pictures.size()
		if not _encoder and _next == _pictures.size():
			gif = GifEncoder.assemble(_pictures, _full_size, BORDER, _hold)
			set_process(false)
			finished.emit()

func _complete_picture():
	if not _encoder.cancelled:
		_active.blocks = _encoder.blocks
		if _finishing:
			_completed += 1
	_encoder = null
	_active = null

func _exit_tree():
	cancel()

## Stop both the browser's time-sliced work and any native worker before
## the next game starts allocating its scene and viewports.
func cancel():
	if _cancelled:
		return
	_cancelled = true
	if _video:
		_video.cancel()
		_video = null
	set_process(false)
	if _group != -1:
		WorkerThreadPool.wait_for_group_task_completion(_group)
		_group = -1
		_remaining.clear()
	if _encoder:
		_encoder.cancelled = true
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
	_encoder = null
	_active = null
	_footer = null
	_pictures = []
	gif = PackedByteArray()
	mp4 = PackedByteArray()

func _draw_frame(picture_size: Vector2i, caption_text: String, include_grain: bool) -> Image:
	var size := picture_size + Vector2i(BORDER * 2, BORDER + BAND)
	var view := SubViewport.new()
	view.size = size
	view.transparent_bg = false
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)

	var background := ColorRect.new()
	background.color = PAPER_COLOR
	background.size = Vector2(size)
	view.add_child(background)
	if include_grain:
		var grain := TextureRect.new()
		## The GIF palette and H.264 quantization erase the faintest variations on the mat.
		grain.texture = paper_grain(true)
		grain.stretch_mode = TextureRect.STRETCH_TILE
		grain.size = background.size
		background.add_child(grain)
	var band := VBoxContainer.new()
	band.alignment = BoxContainer.ALIGNMENT_END
	band.position = Vector2(0, BORDER + picture_size.y)
	band.size = Vector2(size.x, BAND - roundi(PHOTO_BOTTOM_MARGIN * BORDER / 12.0))
	view.add_child(band)
	add_footer(band, caption_text, CAPTION_SIZE)

	# Two frames: one for the text to lay itself out, one to draw it.
	for i in 2:
		await RenderingServer.frame_post_draw
		if _cancelled:
			return null
	var image := view.get_texture().get_image()
	view.queue_free()
	image.convert(Image.FORMAT_RGB8)
	return image
