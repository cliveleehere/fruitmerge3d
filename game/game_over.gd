extends CanvasLayer
## When the box overflows: stops the cursor and shows a game-over message with
## the score (fruits dropped) on a splat of juice, which pops out from the
## middle of the screen. Beside it, a photo plays the game's recap (pictures
## from the RecapRecorder) over and over. A click or key press then starts a
## new game.

const SPLAT_SHADER := preload("res://game/splat.gdshader")
## Size of the recap photo, white border and caption included, in pixels.
const PHOTO_SIZE := Vector2(244, 292)
## Where the photo and the splat sit, from the middle of the screen, when there
## is a recap; the splat moves over to make room.
const PHOTO_OFFSET := Vector2(-360, -60)
## Width of the share buttons under the photo, and the gap above them.
const SHARE_WIDTH := 250.0
const SHARE_GAP := 22.0
const CARD_OFFSET_WITH_PHOTO := Vector2(120, 0)

@export var detector: OverflowDetector
@export var cursor: Node3D
## Records the pictures for the recap. Without one, there is no recap photo.
@export var recorder: RecapRecorder
## Roughly how long one run through the recap takes, in seconds. Pictures
## change at most every 0.12 s and at least every 1/30 s, so short games play
## slower and very long ones longer.
@export_range(0.5, 20.0, 0.1) var recap_length := 4.0
## Seconds the last picture stays up before the recap starts again.
@export_range(0.0, 5.0, 0.1) var recap_hold := 1.5
## Clicks this close to the share buttons (or between them) are ignored
## instead of starting a new game, so a near miss doesn't lose the recap.
@export_range(0, 200) var share_safe_margin := 32
## Seconds after game over before input restarts, so a click that was already
## on its way (dropping a fruit) doesn't restart straight away.
@export_range(0.0, 3.0, 0.1) var restart_delay := 0.75
## Seconds the splat takes to pop out to full size.
@export_range(0.05, 2.0, 0.05) var pop_time := 0.55
## Size of the splat's area, in pixels; the splat itself fills about two thirds.
@export var card_size := Vector2(900, 560)

var _restart_allowed := false
var _dim: ColorRect
## The splat and the text on it, scaled together from its middle.
var _card: Control
var _splat_material: ShaderMaterial
var _score_label: RichTextLabel

## The recap: a photo (white-bordered, tilted) showing one picture at a time.
var _photo: Control
var _photo_image: TextureRect
var _recap: Array[Image] = []
var _recap_texture: ImageTexture
var _recap_index := 0
## Seconds until the next picture, and how long each picture stays up.
var _recap_wait := 0.0
var _recap_frame_time := 0.1
## Save and share buttons for the recap as a GIF, under the photo.
var _share: RecapShare

func _ready():
	visible = false
	_build()
	if detector:
		detector.overflowed.connect(_on_overflowed)
	else:
		push_warning("GameOver: no OverflowDetector set; the game can't end.")

func _build():
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.45)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)

	# Anchored to the middle of the screen rather than put in a container, which
	# would reset the scale and rotation the pop-in animates.
	_card = Control.new()
	_card.size = card_size
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_card.pivot_offset = card_size * 0.5  # Grows from its middle.
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)

	var splat := ColorRect.new()
	_splat_material = ShaderMaterial.new()
	_splat_material.shader = SPLAT_SHADER
	_splat_material.set_shader_parameter("aspect", card_size.x / card_size.y)
	splat.material = _splat_material
	splat.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	splat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(splat)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 10)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(column)
	column.add_child(FruityText.make("Game over!", 76, "wave amp=40 freq=3"))
	_score_label = FruityText.make("", 38)
	column.add_child(_score_label)
	column.add_child(FruityText.make("Click or press any key to play again", 22))

	if recorder:
		_shift(_card, CARD_OFFSET_WITH_PHOTO)
		_build_photo()

## A tilted photo with a white border and a caption, like an instant camera's.
func _build_photo():
	_photo = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(1.0, 0.98, 0.94)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(12)
	style.content_margin_bottom = 6
	style.shadow_color = Color(0, 0, 0, 0.4)
	style.shadow_size = 10
	style.shadow_offset = Vector2(4, 6)
	_photo.add_theme_stylebox_override("panel", style)
	_photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo.size = PHOTO_SIZE
	_photo.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_shift(_photo, PHOTO_OFFSET)
	_photo.pivot_offset = PHOTO_SIZE * 0.5
	_photo.visible = false
	add_child(_photo)  # After the card, so it is drawn on top of the splat's droplets.

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo.add_child(column)
	_photo_image = TextureRect.new()
	_photo_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_photo_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_photo_image.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_photo_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_photo_image)
	column.add_child(FruityText.make("Replay", 24))

## Move `control` by `by` pixels, keeping its anchors.
func _shift(control: Control, by: Vector2):
	control.offset_left += by.x
	control.offset_right += by.x
	control.offset_top += by.y
	control.offset_bottom += by.y

func _on_overflowed():
	if cursor and cursor.has_method("stop"):
		cursor.stop()
	var dropped: int = cursor.drop_count if cursor and "drop_count" in cursor else 0
	FruityText.set_text(_score_label, "Fruits dropped: %d" % dropped)
	# A differently shaped splat each game.
	_splat_material.set_shader_parameter("seed", randf() * 100.0)
	visible = true
	_pop_in()
	_start_recap()
	await get_tree().create_timer(restart_delay).timeout
	_restart_allowed = true

## Take the last picture (the box as the game ended), then pop the photo in
## and start playing the recap.
func _start_recap():
	if recorder == null:
		return
	await recorder.finish()
	_recap = recorder.frames
	if _recap.is_empty():
		return
	_recap_frame_time = clampf(recap_length / _recap.size(), 1.0 / 30.0, 0.12)
	_recap_index = 0
	_recap_texture = ImageTexture.create_from_image(_recap[0])
	_photo_image.texture = _recap_texture
	_recap_wait = _recap_frame_time
	_photo.visible = true
	_start_share()
	_photo.scale = Vector2.ONE * 0.05
	_photo.rotation = 0.4
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_photo, "scale", Vector2.ONE, pop_time).set_delay(pop_time * 0.3)
	tween.tween_property(_photo, "rotation", -0.1, pop_time).set_delay(pop_time * 0.3)

## Start making the recap GIF and show the save and share buttons under the
## photo.
func _start_share():
	var dropped: int = cursor.drop_count if cursor and "drop_count" in cursor else 0
	var maker := GifMaker.new()
	add_child(maker)
	maker.make(_recap, recap_length, recap_hold,
			"%d fruit%s dropped!" % [dropped, "" if dropped == 1 else "s"])

	_share = RecapShare.new()
	add_child(_share)
	_share.setup(maker, "I dropped %d fruits before the box overflowed! 🍓🍊🍋" % dropped)
	# Anchored to the middle of the screen, like the photo, just under it; it
	# grows downwards to fit its buttons.
	_share.set_anchors_preset(Control.PRESET_CENTER)
	var top := PHOTO_OFFSET.y + PHOTO_SIZE.y * 0.5 + SHARE_GAP
	_share.offset_top = top
	_share.offset_bottom = top
	_share.offset_left = PHOTO_OFFSET.x - SHARE_WIDTH * 0.5
	_share.offset_right = PHOTO_OFFSET.x + SHARE_WIDTH * 0.5
	_share.modulate.a = 0.0
	create_tween().tween_property(_share, "modulate:a", 1.0, 0.3).set_delay(pop_time)

## Whether `point` (in screen pixels) is on or near the share buttons.
func _near_share_buttons(point: Vector2) -> bool:
	return _share != null and _share.visible \
			and _share.get_global_rect().grow(share_safe_margin).has_point(point)

## Step through the recap, holding the last picture before starting again.
func _process(delta):
	if _recap.is_empty():
		return
	_recap_wait -= delta
	if _recap_wait > 0.0:
		return
	_recap_index = (_recap_index + 1) % _recap.size()
	_recap_texture.update(_recap[_recap_index])
	_recap_wait = recap_hold if _recap_index == _recap.size() - 1 else _recap_frame_time

## Dim the game and pop the card out from a speck in the middle, overshooting
## a little and settling, with a small twist.
func _pop_in():
	_dim.modulate.a = 0.0
	_card.scale = Vector2.ONE * 0.05
	_card.rotation = -0.25
	var tween := create_tween().set_parallel()
	tween.tween_property(_dim, "modulate:a", 1.0, pop_time * 0.6)
	tween.tween_property(_card, "scale", Vector2.ONE, pop_time) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_card, "rotation", 0.0, pop_time) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _unhandled_input(event: InputEvent):
	if not _restart_allowed:
		return
	if event is InputEventMouseButton and _near_share_buttons(event.position):
		# A click that just missed a button: do nothing, rather than restart.
		get_viewport().set_input_as_handled()
		return
	var pressed := (event is InputEventMouseButton or event is InputEventKey) and event.is_pressed()
	if pressed and not event.is_echo():
		get_viewport().set_input_as_handled()
		get_tree().reload_current_scene()
