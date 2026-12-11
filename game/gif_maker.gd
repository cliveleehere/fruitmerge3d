class_name GifMaker
extends Node
## Makes the recap GIF: the recap pictures in a juicy pink frame, the score
## written in fruity text in its bottom band. The frame is drawn once (it
## needs the renderer, so on the main thread); putting the pictures in it and
## encoding happen on a thread, so the game-over screen keeps running.

## The GIF is ready in `gif`.
signal finished

## Width of the frame around the pictures, and height of the band under them
## that holds the score, in pixels.
const BORDER := 14
const BAND := 58
const FRAME_COLOR := Color(0.93, 0.2, 0.4)
const RIM_COLOR := Color(0.6, 0.04, 0.22)

## Most pictures in the GIF: more are thinned out evenly. Keeps the file
## small and the encoding quick.
@export_range(2, 200) var max_frames := 48

## The finished GIF; empty until then.
var gif := PackedByteArray()
## 0 to 1, while working.
var progress := 0.0

var _thread: Thread
var _encoder: GifEncoder

## Start making the GIF of `pictures` (all the same size), lasting about
## `length` seconds and holding the last picture for `hold` seconds, with
## `score_text` under it.
func make(pictures: Array[Image], length: float, hold: float, score_text: String):
	if pictures.is_empty() or _thread:
		return
	var frame := await _draw_frame(pictures[0].get_size(), score_text)
	var count := mini(pictures.size(), max_frames)
	var chosen: Array[Image] = []
	for i in count:
		chosen.append(pictures[roundi(float(i) * (pictures.size() - 1) / maxf(count - 1, 1.0))])
	var delays := PackedInt32Array()
	delays.resize(count)
	delays.fill(clampi(roundi(length * 100.0 / count), 3, 12))
	delays[count - 1] = maxi(roundi(hold * 100.0), delays[0])
	_encoder = GifEncoder.new()
	_thread = Thread.new()
	_thread.start(_work.bind(frame, chosen, delays))

func _process(_delta):
	if _thread == null:
		return
	progress = _encoder.progress
	if not _thread.is_alive():
		gif = _thread.wait_to_finish()
		_thread = null
		progress = 1.0
		finished.emit()

func _exit_tree():
	# Leaving (a new game started): stop the thread rather than wait it out.
	if _thread:
		_encoder.cancelled = true
		_thread.wait_to_finish()
		_thread = null

## On the thread: each picture in a copy of the frame, then encoded.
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
	return _encoder.encode(frames, delays)

## The frame, drawn by rendering a few controls into an off-screen view: the
## pink border, a darker rim round the picture, and the score in the band.
func _draw_frame(picture_size: Vector2i, score_text: String) -> Image:
	var size := picture_size + Vector2i(BORDER * 2, BORDER + BAND)
	var view := SubViewport.new()
	view.size = size
	view.transparent_bg = false
	view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(view)

	var background := ColorRect.new()
	background.color = FRAME_COLOR
	background.size = Vector2(size)
	view.add_child(background)
	var rim := ColorRect.new()
	rim.color = RIM_COLOR
	rim.position = Vector2(BORDER - 3, BORDER - 3)
	rim.size = Vector2(picture_size + Vector2i(6, 6))
	view.add_child(rim)
	var band := CenterContainer.new()
	band.position = Vector2(0, BORDER + picture_size.y)
	band.size = Vector2(size.x, BAND)
	view.add_child(band)
	band.add_child(FruityText.make(score_text, 24))

	# Two frames: one for the text to lay itself out, one to draw it.
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	view.queue_free()
	image.convert(Image.FORMAT_RGB8)
	return image
