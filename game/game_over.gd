extends CanvasLayer

const SPLAT_SHADER := preload("res://game/splat.gdshader")
## A disappointed crowd at game over, converted from game/sounds/source/ like
## the cheers.
const GROAN_SOUND := preload("res://game/sounds/crowd_disappointment.ogg")
const PHOTO_SIZE := Vector2(244, 292)
const PHOTO_OFFSET := Vector2(-360, -60)
## Room for the web build's row: Download replay, Share, X and Bluesky.
const SHARE_WIDTH := 320.0
const SHARE_GAP := 22.0
## Small enough for "999 fruits dropped!" to fit across the photo.
const PHOTO_CAPTION_SIZE := 20
const CARD_OFFSET_WITH_PHOTO := Vector2(120, 0)
## A fresh green, standing out on the pink splat.
const PLAY_AGAIN_COLOR := Color(0.3, 0.72, 0.25)

@export var detector: OverflowDetector
@export var cursor: Node3D
## Turning and zooming it stop once the game ends. Optional.
@export var camera: Camera3D
## Records the pictures for the recap. Without one, there is no recap photo.
@export var recorder: RecapRecorder
## Roughly how long one run through the recap takes, in seconds. Pictures
## change at most every 0.12 s and at least every 1/30 s, so short games play
## slower and very long ones longer.
@export_range(0.5, 20.0, 0.1) var recap_length := 4.0
## Seconds the last picture stays up before the recap starts again.
@export_range(0.0, 5.0, 0.1) var recap_hold := 1.5
## Seconds after game over that the Play again button stays disabled (and
## looks it), so a click that was already on its way (dropping a fruit)
## doesn't restart straight away.
@export_range(0.0, 3.0, 0.1) var restart_delay := 1.0
## Seconds the splat takes to pop out to full size.
@export_range(0.05, 2.0, 0.05) var pop_time := 0.55
## Volume of the disappointed crowd at game over.
@export_range(-40.0, 6.0, 0.5) var groan_volume_db := -6.0
## Size of the splat's area, in pixels; the splat itself fills about two thirds.
@export var card_size := Vector2(900, 560)

## Clicks elsewhere and other keys do nothing, so the player can look at the
## recap and share it without losing it.
var _play_again: Button
var _dim: ColorRect
var _card: Control
var _splat_material: ShaderMaterial
var _score_label: RichTextLabel

var _photo: Control
var _photo_image: TextureRect
var _photo_caption: RichTextLabel
var _recap: Array[Image] = []
var _recap_texture: ImageTexture
var _recap_index := 0
var _recap_wait := 0.0
var _recap_frame_time := 0.1
var _share: RecapShare
## Watermelons made by merging this game, for the share text.
var _watermelons := 0

func _ready():
	visible = false
	_build()
	# Fruits made after now (dropped or merged) report their merges.
	get_tree().node_added.connect(func(node: Node):
		if node is Fruit:
			node.merged.connect(_on_merged))
	if detector:
		detector.overflowed.connect(_on_overflowed)
	else:
		push_warning("GameOver: no OverflowDetector set; the game can't end.")

func _build():
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.55)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)

	# Anchored to the middle of the screen rather than put in a container, which
	# would reset the scale and rotation the pop-in animates.
	_card = Control.new()
	_card.size = card_size
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_card.pivot_offset = card_size * 0.5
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
	column.add_child(FruityText.make("Game over!", 68, "wave amp=40 freq=3"))
	_score_label = FruityText.make("", 38)
	column.add_child(_score_label)
	_play_again = FruityText.make_button("Play again", PLAY_AGAIN_COLOR, 34)
	_play_again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_play_again.custom_minimum_size.x = 260
	_play_again.disabled = true
	# The focus box is a copy of the button's own box, with the same corners and
	# border, so it lies exactly over the border.
	_play_again.focus_mode = Control.FOCUS_ALL
	var ring: StyleBoxFlat = _play_again.get_theme_stylebox("normal").duplicate()
	ring.draw_center = false
	ring.border_color = Color.WHITE
	_play_again.add_theme_stylebox_override("focus", ring)
	_play_again.pressed.connect(_restart)
	column.add_child(_play_again)

	if recorder:
		_shift(_card, CARD_OFFSET_WITH_PHOTO)
		_build_photo()

func _build_photo():
	_photo = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = GifMaker.PAPER_COLOR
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
	_photo_caption = FruityText.make("", PHOTO_CAPTION_SIZE)
	column.add_child(_photo_caption)

func _shift(control: Control, by: Vector2):
	control.offset_left += by.x
	control.offset_right += by.x
	control.offset_top += by.y
	control.offset_bottom += by.y

func _on_merged(result: Fruit):
	# The fruit keeps moving after the game ends; merges then don't count.
	if visible:
		return
	if result and result.data == Fruit.CATALOG.fruits[-1]:
		_watermelons += 1

func _on_overflowed():
	if cursor and cursor.has_method("stop"):
		cursor.stop()
	if camera and camera.has_method("lock_controls"):
		camera.lock_controls()
	var dropped: int = cursor.drop_count if cursor and "drop_count" in cursor else 0
	FruityText.set_text(_score_label, "Fruits dropped: %d" % dropped)
	if _photo_caption:
		FruityText.set_text(_photo_caption, GifMaker.caption(dropped))
	_splat_material.set_shader_parameter("seed", randf() * 100.0)
	var groan := AudioStreamPlayer.new()
	groan.stream = GROAN_SOUND
	groan.volume_db = groan_volume_db
	add_child(groan)
	groan.play()
	visible = true
	_pop_in()
	_start_recap()
	await get_tree().create_timer(restart_delay).timeout
	_play_again.disabled = false
	_play_again.grab_focus()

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

func _start_share():
	var dropped: int = cursor.drop_count if cursor and "drop_count" in cursor else 0
	var maker := GifMaker.new()
	add_child(maker)
	maker.make(_recap, recap_length, recap_hold, GifMaker.caption(dropped))

	_share = RecapShare.new()
	add_child(_share)
	var melons := "no watermelons" if _watermelons == 0 \
			else "%d watermelon%s 🍉" % [_watermelons, "" if _watermelons == 1 else "s"]
	_share.setup(maker, "I dropped %d fruits and made %s before one fell out of the cart! 🍓🍊🍋" % [dropped, melons])
	_share.set_anchors_preset(Control.PRESET_CENTER)
	var top := PHOTO_OFFSET.y + PHOTO_SIZE.y * 0.5 + SHARE_GAP
	_share.offset_top = top
	_share.offset_bottom = top
	_share.offset_left = PHOTO_OFFSET.x - SHARE_WIDTH * 0.5
	_share.offset_right = PHOTO_OFFSET.x + SHARE_WIDTH * 0.5
	_share.modulate.a = 0.0
	create_tween().tween_property(_share, "modulate:a", 1.0, 0.3).set_delay(pop_time)

func _process(delta):
	if _recap.is_empty():
		return
	_recap_wait -= delta
	if _recap_wait > 0.0:
		return
	_recap_index = (_recap_index + 1) % _recap.size()
	_recap_texture.update(_recap[_recap_index])
	_recap_wait = recap_hold if _recap_index == _recap.size() - 1 else _recap_frame_time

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

## Disabled until restart_delay has passed, so this can't come too early.
func _restart():
	get_tree().reload_current_scene()
