class_name GifMaker
extends Node
## The frame is drawn once on the main thread (it needs the renderer); putting
## the pictures in it and encoding happen on a thread (or, without threads, in
## slices across frames), so the game-over screen keeps running.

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

## Encoding time per frame when there is no thread: keeps the page responsive
## (about half a 60 fps frame) while the GIF is made.
const SLICE_USEC := 8000

## Most pictures in the GIF: more are thinned out evenly. Keeps the file
## small and the encoding quick.
@export_range(2, 200) var max_frames := 48
## Off in builds without threads: web exports are usually made without them,
## as threads need the page served with special headers.
var use_thread := not OS.has_feature("web") or OS.has_feature("threads")

var gif := PackedByteArray()
var progress := 0.0

var _thread: Thread
var _encoder: GifEncoder

func make(pictures: Array[Image], length: float, hold: float, caption_text: String):
	if pictures.is_empty() or _thread:
		return
	var frame := await _draw_frame(pictures[0].get_size(), caption_text)
	var count := mini(pictures.size(), max_frames)
	var chosen: Array[Image] = []
	for i in count:
		chosen.append(pictures[roundi(float(i) * (pictures.size() - 1) / maxf(count - 1, 1.0))])
	var delays := PackedInt32Array()
	delays.resize(count)
	delays.fill(clampi(roundi(length * 100.0 / count), 3, 12))
	delays[count - 1] = maxi(roundi(hold * 100.0), delays[0])
	_encoder = GifEncoder.new()
	if use_thread:
		_thread = Thread.new()
		_thread.start(_work.bind(frame, chosen, delays))
		return
	_encoder.slice_usec = SLICE_USEC
	var result: PackedByteArray = await _work(frame, chosen, delays)
	if not _encoder.cancelled:
		_done(result)

func _process(_delta):
	if _encoder and gif.is_empty():
		progress = _encoder.progress
	if _thread and not _thread.is_alive():
		var result: PackedByteArray = _thread.wait_to_finish()
		_thread = null
		_done(result)

func _done(result: PackedByteArray):
	gif = result
	progress = 1.0
	finished.emit()

func _exit_tree():
	# Leaving (a new game started): stop the work rather than wait it out.
	if _encoder:
		_encoder.cancelled = true
	if _thread:
		_thread.wait_to_finish()
		_thread = null

## Awaited when encoding in slices; on a thread nothing in it waits, so it just
## returns.
func _work(frame: Image, pictures: Array[Image], delays: PackedInt32Array) -> PackedByteArray:
	var frames: Array[Image] = []
	for picture in pictures:
		var source := picture
		if source.get_format() != frame.get_format():
			source = picture.duplicate()
			source.convert(frame.get_format())
		var image := frame.duplicate() as Image
		image.blit_rect(source, Rect2i(Vector2i.ZERO, source.get_size()), Vector2i(BORDER, BORDER))
		frames.append(image)
	return await _encoder.encode(frames, delays)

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
