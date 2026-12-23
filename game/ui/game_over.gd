extends CanvasLayer

const GROAN_SOUND := "res://game/sounds/crowd_disappointment.ogg"
const PHOTO_SIZE := Vector2(244, 304)
## Extra room above and below the photo, on top of the column's spacing, so
## it stands apart from the title and the button.
const PHOTO_MARGIN_TOP := 8.0
const PHOTO_MARGIN_BOTTOM := 14.0
## Room for the primary Share button and desktop site shortcuts.
const SHARE_WIDTH := 320.0
const MIN_SCREEN_MARGIN := 16.0
const PHOTO_CAPTION_SIZE := 20
const PLAY_AGAIN_COLOR := Color(0.3, 0.72, 0.25)

const MergeCounter = preload("res://game/ui/merge_counter.gd")
const HighScore = preload("res://game/ui/high_score.gd")
static var _high_score: HighScore

@export var detector: OverflowDetector
@export var counter: MergeCounter
@export var cursor: Node3D
## Orbits the cart once the game ends. Optional.
@export var camera: Camera3D
@export var fullscreen_button: CanvasLayer
## Records the pictures for the recap. Without one, there is no recap photo.
@export var recorder: RecapRecorder
## Seconds the last picture stays up before the recap starts again.
@export_range(0.0, 5.0, 0.1) var recap_hold := 1.5
const REVEAL_DELAY := 3.5
## Seconds the title and button take to pop out to full size.
@export_range(0.05, 2.0, 0.05) var pop_time := 0.55
## Volume of the disappointed crowd at game over.
@export_range(-40.0, 6.0, 0.5) var groan_volume_db := -6.0

## Clicks elsewhere and other keys do nothing, so the player can look at the
## recap and share it without losing it.
var _play_again: Button
var _restarting := false
var _dim: ColorRect
var _intro_title: VBoxContainer
var _card: Control
var _column: VBoxContainer
var _score_label: RichTextLabel
var _record_label: Control

## Placeholder in the column for the photo: a plain Control rather than a
## container, so the photo can pop in with scale and rotation.
var _photo_slot: Control
var _photo: Control
var _photo_image: TextureRect
var _photo_caption: RichTextLabel
var _recap: Array[GifEncoder.Picture] = []
var _recap_texture: ImageTexture
var _recap_index := 0
var _recap_wait := 0.0
var _share: RecapShare

func _ready():
	visible = false
	set_process(false)
	if detector:
		detector.overflowed.connect(_on_overflowed)
	else:
		push_warning("GameOver: no OverflowDetector set; the game can't end.")

func _build(new_high_score: bool):
	_dim = ColorRect.new()
	_dim.hide()
	_dim.color = Color(0, 0, 0, 0.6)
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)

	_intro_title = VBoxContainer.new()
	_intro_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_intro_title.add_theme_constant_override("separation", 8)
	add_child(_intro_title)
	_intro_title.add_child(FruityText.make("Game Over!", 68))
	_fit_title()
	get_viewport().size_changed.connect(_fit_title)

	# Not in a container, which would reset the scale and rotation the pop-in
	# animates. Sized to the column when it pops in (_fit_card).
	_card = Control.new()
	_card.hide()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_card)
	get_viewport().size_changed.connect(_fit_card)

	_column = VBoxContainer.new()
	var column := _column
	column.add_theme_constant_override("separation", 14)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(column)
	if detector and detector.spilled_fruit:
		# The pile can hide a small fruit falling over the far wall.
		var fruit_name := detector.spilled_fruit.fruit_name
		var a_or_an := "An" if fruit_name[0].to_lower() in ["a", "e", "i", "o", "u"] else "A"
		column.add_child(FruityText.make_plain_label("%s %s fell out!" % [a_or_an, fruit_name]))
	_score_label = FruityText.make("", 38)
	_score_label.visible = recorder == null
	column.add_child(_score_label)
	if new_high_score:
		_record_label = FruityText.make("New High score!", 30)
	else:
		_record_label = FruityText.make_plain_label("High score: %d" % _high_score.best)
	_record_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_record_label)
	if recorder:
		_photo_slot = _slot(PHOTO_SIZE + Vector2(0, PHOTO_MARGIN_TOP + PHOTO_MARGIN_BOTTOM))
		column.add_child(_photo_slot)
		_build_photo()
		# In place from the start, so the column
		# doesn't move when it fades in.
		_share = RecapShare.new()
		_share.custom_minimum_size.x = SHARE_WIDTH
		_share.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		_share.modulate.a = 0.0
		column.add_child(_share)
	_play_again = FruityText.make_button("Play again", PLAY_AGAIN_COLOR, 26)
	_play_again.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_play_again.custom_minimum_size.x = 190
	_play_again.disabled = true
	_play_again.pressed.connect(_restart)

	column.add_child(_play_again)

func _slot(slot_size: Vector2) -> Control:
	var slot := Control.new()
	slot.custom_minimum_size = slot_size
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return slot

func _build_photo():
	_photo = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = GifMaker.PAPER_COLOR
	style.set_corner_radius_all(GifMaker.PHOTO_RADIUS)
	style.set_content_margin_all(12)
	style.content_margin_bottom = 6
	style.shadow_color = Color(0, 0, 0, 0.4)
	style.shadow_size = 10
	style.shadow_offset = Vector2(4, 6)
	_photo.add_theme_stylebox_override("panel", style)
	_photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo.size = PHOTO_SIZE
	_photo.position.y = PHOTO_MARGIN_TOP
	_photo.pivot_offset = PHOTO_SIZE * 0.5
	_photo.visible = false
	_photo_slot.add_child(_photo)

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
	_photo_caption = GifMaker.add_footer(column, "", PHOTO_CAPTION_SIZE)

func _on_overflowed():
	if not _card:
		if _high_score == null:
			_high_score = HighScore.new()
		_build(_high_score.record(counter.merges))
	if cursor and cursor.has_method("stop"):
		cursor.stop()
	counter.hide()
	if is_instance_valid(fullscreen_button):
		fullscreen_button.hide()
	if camera and camera.has_method("start_game_over_orbit"):
		camera.start_game_over_orbit(REVEAL_DELAY)
	var caption := GifMaker.caption(counter.merges)
	FruityText.set_text(_score_label, caption)
	if _photo_caption:
		FruityText.set_text(_photo_caption, caption)
	var groan := AudioStreamPlayer.new()
	groan.stream = load(GROAN_SOUND)
	groan.volume_db = groan_volume_db
	add_child(groan)
	groan.play()
	visible = true
	_intro_title.position.y = -_intro_title.size.y - MIN_SCREEN_MARGIN
	create_tween().tween_property(_intro_title, "position:y", MIN_SCREEN_MARGIN, pop_time) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_start_recap()
	await get_tree().create_timer(REVEAL_DELAY).timeout
	# Leave the scene tree running for replay, encoding and UI input.
	get_tree().set_group(Fruit.GROUP, &"freeze", true)
	if camera and camera.has_method("stop_game_over_orbit"):
		camera.stop_game_over_orbit()
	if recorder and recorder.gif_maker:
		recorder.gif_maker.prioritize_finish()
	if is_instance_valid(fullscreen_button):
		fullscreen_button.show()
	_dim.show()
	_card.show()
	_pop_in()
	_play_again.disabled = false

func _fit_title():
	var screen := get_viewport().get_visible_rect().size
	_intro_title.reset_size()
	_intro_title.pivot_offset = Vector2(_intro_title.size.x * 0.5, 0)
	_intro_title.position.x = (screen.x - _intro_title.size.x) * 0.5
	var room := Vector2(screen.x - MIN_SCREEN_MARGIN * 2, screen.y * 0.18)
	var fit := room / _intro_title.size
	_intro_title.scale = Vector2.ONE * clampf(minf(fit.x, fit.y), 0.0, 1.0)

func _title_space() -> float:
	return _intro_title.size.y * _intro_title.scale.y + MIN_SCREEN_MARGIN

func _start_recap():
	if recorder == null:
		return
	await recorder.finish()
	if _restarting:
		return
	_recap = recorder.frames
	if _recap.is_empty():
		_score_label.visible = true
		_photo_slot.visible = false
		_share.visible = false
		_fit_card()
		return
	_start_share()
	if not _card.visible:
		await _card.visibility_changed
	_recap_index = 0
	set_process(true)
	_recap_texture = ImageTexture.create_from_image(_recap[0].decode())
	_photo_image.texture = _recap_texture
	_recap_wait = GifEncoder.delay_cs(_recap, 0, recap_hold) * 0.01
	_photo.visible = true
	create_tween().tween_property(_share, "modulate:a", 1.0, 0.3)
	_photo.scale = Vector2.ONE * 0.05
	_photo.rotation = 0.4
	var tween := create_tween().set_parallel().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_photo, "scale", Vector2.ONE, pop_time).set_delay(pop_time * 0.3)
	tween.tween_property(_photo, "rotation", -0.1, pop_time).set_delay(pop_time * 0.3)

func _start_share():
	var maker := recorder.gif_maker
	if _card.visible: # The final capture took longer than the orbit.
		maker.prioritize_finish()
	maker.make(_recap, recap_hold, GifMaker.caption(counter.merges))

	var message :=  "I merged %d fruits in Cartful! " % [counter.merges]
	for i in range(counter.watermelons):
		message += "🍉"
	
	_share.setup(maker, message)

func _process(delta):
	if _recap.is_empty():
		return
	_recap_wait -= delta
	if _recap_wait > 0.0:
		return
	_recap_index = (_recap_index + 1) % _recap.size()
	_recap_texture.update(_recap[_recap_index].decode())
	_recap_wait += GifEncoder.delay_cs(_recap, _recap_index, recap_hold) * 0.01

func _pop_in():
	_dim.modulate.a = 0.0
	_fit_card()
	_card.scale = Vector2.ONE * 0.05
	_card.rotation = -0.25
	var tween := create_tween().set_parallel()
	tween.tween_property(_dim, "modulate:a", 1.0, pop_time * 0.6)
	tween.tween_property(_card, "scale", Vector2.ONE * _fit_scale(), pop_time) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_card, "rotation", 0.0, pop_time) \
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _fit_card():
	var card_size := _column.get_combined_minimum_size()
	_card.size = card_size
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_card.position.y += _title_space() * 0.5
	_card.pivot_offset = card_size * 0.5
	if visible:
		_card.scale = Vector2.ONE * _fit_scale()

func _fit_scale() -> float:
	var room := get_viewport().get_visible_rect().size - Vector2.ONE * MIN_SCREEN_MARGIN * 2.0
	room.y -= _title_space()
	var card_size := _column.get_combined_minimum_size()
	return minf(1.0, minf(room.x / card_size.x, room.y / card_size.y))

func _restart():
	if _restarting:
		return
	_restarting = true
	_play_again.disabled = true
	set_process(false)
	if recorder:
		recorder.discard()
	# Let the button signal and any other callbacks this frame finish first.
	get_tree().reload_current_scene.call_deferred()
