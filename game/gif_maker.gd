class_name GifMaker
extends Node
## Encode replay pictures during quiet frames and finish any backlog at game over.

signal finished

## Laid out like the recap photo on the game-over screen (GameOver), which
## shows the 240 px pictures at 220: its 12 px margin, 60 px caption band and
## caption (GameOver.PHOTO_CAPTION_SIZE), scaled up to match.
const BORDER := 13
const BAND := 65
const CAPTION_SIZE := 22
## The photo's paper: GameOver uses it too, so the two stay alike.
const PAPER_COLOR := Color(1.0, 0.98, 0.94)
## What the photo and the GIF say under the picture.
static func caption(dropped: int) -> String:
	return "%d fruit%s dropped!" % [dropped, "" if dropped == 1 else "s"]

## Keep the score and the small splash-style signature together in both views.
static func add_footer(parent: Control, text: String, font_size: int) -> RichTextLabel:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(column)
	var score := FruityText.make(text, font_size)
	column.add_child(score)
	var title := FruityText.make(ProjectSettings.get_setting("application/config/name"), roundi(font_size * 0.6))
	title.add_theme_constant_override("outline_size", 2)
	title.add_theme_constant_override("shadow_outline_size", 2)
	title.add_theme_constant_override("shadow_offset_y", 1)
	column.add_child(title)
	return score

## On a single-threaded browser use short slices only after several smooth
## frames. At game over sharing can use a larger share of the frame.
const PLAY_USEC := 1000
const FINISH_USEC := 8000
const REST_USEC := 150000

@export_range(2, 200) var max_frames := 48
var use_thread := not OS.has_feature("web") or OS.has_feature("threads")
var gif := PackedByteArray()
var progress := 0.0

var _cache: Dictionary[Image, PackedByteArray] = {}
var _pending: Array[Image] = []
var _active: Image
var _encoder: GifEncoder
var _task := -1
var _last_tick := 0
var _resume_at := 0
var _budget := 0
var _finishing := false
var _chosen: Array[Image] = []
var _length := 0.0
var _hold := 0.0

func _select(pictures: Array[Image]) -> Array[Image]:
	var count := mini(pictures.size(), max_frames)
	var chosen: Array[Image] = []
	for i in count:
		chosen.append(pictures[roundi(float(i) * (pictures.size() - 1) / maxf(count - 1, 1.0))])
	return chosen

## Avoid starting new work during a burst of drops or merges.
func rest():
	_resume_at = maxi(_resume_at, Time.get_ticks_usec() + REST_USEC)

## Called on capture. Prefer frames that would be shared if the game ended
## now. Keep compressed data for other possible selections until thinning.
func prepare(pictures: Array[Image], thinned: bool):
	if _finishing:
		return
	if thinned:
		for image in _cache.keys():
			if not pictures.has(image):
				_cache.erase(image)
		if _active and not pictures.has(_active):
			_encoder.cancelled = true
	_pending = _select(pictures)
	_pending.pop_front() # Needs the final score.
	_pending.reverse()

func make(pictures: Array[Image], length: float, hold: float, caption_text: String):
	if pictures.is_empty() or _finishing:
		return
	_finishing = true
	_length = length
	_hold = hold
	_pending.clear()
	var selected := _select(pictures)
	var frame := await _draw_frame(pictures[0].get_size(), caption_text)
	var first := pictures[0]
	if first.get_format() != frame.get_format():
		first = first.duplicate()
		first.convert(frame.get_format())
	frame.blit_rect(first, Rect2i(Vector2i.ZERO, first.get_size()), Vector2i(BORDER, BORDER))
	selected[0] = frame
	_chosen = selected
	for image in _cache.keys():
		if not _chosen.has(image):
			_cache.erase(image)
	if _active and not _chosen.has(_active):
		_encoder.cancelled = true
	for image in _chosen:
		if not _cache.has(image) and image != _active:
			_pending.append(image)
	_pending.reverse()

## Use the slower of engine time and wall time. Recover gradually near 60 fps
## and leave all work for game over on devices consistently below 50 fps.
func _play_budget(now: int, delta: float) -> int:
	var elapsed := maxi(now - _last_tick, roundi(delta * 1000000))
	_last_tick = now
	if elapsed > 20000:
		_budget = 0
		_resume_at = now + 250000
	elif elapsed > 17500:
		_budget = maxi(0, _budget - 250)
	elif now >= _resume_at:
		_budget = mini(PLAY_USEC, _budget + 50)
	return _budget if now >= _resume_at else 0

func _process(delta: float):
	var now := Time.get_ticks_usec()
	var budget := FINISH_USEC if _finishing else _play_budget(now, delta)
	if _task != -1:
		if not WorkerThreadPool.is_task_completed(_task):
			return
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_complete_picture()
	if _finishing and _chosen.is_empty():
		return # Still drawing the footer.
	if _encoder and _encoder.cancelled:
		_complete_picture()
	if not budget:
		return
	if not _encoder:
		while not _pending.is_empty():
			var image: Image = _pending.pop_back()
			if not _cache.has(image):
				_active = image
				_encoder = GifEncoder.new(image)
				break
	if _encoder and use_thread:
		_task = WorkerThreadPool.add_task(_encoder.advance)
	elif _encoder and _encoder.advance(now + budget):
		_complete_picture()
	if _finishing:
		progress = float(_cache.size()) / _chosen.size()
		if not _encoder and _pending.is_empty():
			gif = GifEncoder.assemble(_chosen, _cache, BORDER, _length, _hold)
			_cache.clear()
			_chosen.clear()
			set_process(false)
			finished.emit()

func _complete_picture():
	if not _encoder.cancelled:
		_cache[_active] = _encoder.blocks
	_encoder = null
	_active = null

func _exit_tree():
	if _encoder:
		_encoder.cancelled = true
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

func _draw_frame(picture_size: Vector2i, caption_text: String) -> Image:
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
	var band := CenterContainer.new()
	band.position = Vector2(0, BORDER + picture_size.y)
	band.size = Vector2(size.x, BAND)
	view.add_child(band)
	add_footer(band, caption_text, CAPTION_SIZE)

	# Two frames: one for the text to lay itself out, one to draw it.
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	view.queue_free()
	image.convert(Image.FORMAT_RGB8)
	return image
