extends CanvasLayer

const GROAN_SOUND := "res://game/sounds/crowd_disappointment.ogg"
const PHOTO_SIZE := Vector2(244, 304)
## Extra room above and below the photo, on top of the column's spacing, so
## it stands apart from the title and the button.
const PHOTO_MARGIN := 22.0
## Room for the primary Share button and desktop site shortcuts.
const SHARE_WIDTH := 320.0
const MIN_SCREEN_MARGIN := 16.0
const PORTRAIT_BOTTOM_MARGIN := 24.0
const MIN_PHOTO_SCALE := 0.45
const PHOTO_CAPTION_SIZE := 20
const PLAY_AGAIN_COLOR := Color("#70d33b")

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
var _dim: TextureRect
var _intro_title: VBoxContainer
var _card: Control
var _column: BoxContainer
var _result_column: VBoxContainer
var _actions: VBoxContainer
var _download: Button
var _record_label: Control

## Placeholder in the column for the photo: a plain Control rather than a
## container, so the photo can pop in with scale and rotation.
var _photo_slot: Control
var _photo_fit: Control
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
	_dim = TextureRect.new()
	_dim.hide()
	var scrim := GradientTexture2D.new()
	scrim.fill = GradientTexture2D.FILL_RADIAL
	scrim.fill_from = Vector2(0.5, 0.4)
	scrim.fill_to = Vector2(0.5, 1.0)
	scrim.gradient = Gradient.new()
	scrim.gradient.colors = PackedColorArray([Color("#1c1028b0"), Color("#10091b70")])
	_dim.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_dim.texture = scrim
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

	_column = BoxContainer.new()
	_column.vertical = true
	_column.alignment = BoxContainer.ALIGNMENT_CENTER
	var column := _column
	column.add_theme_constant_override("separation", 14)
	column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card.add_child(column)
	_result_column = VBoxContainer.new()
	_result_column.add_theme_constant_override("separation", 14)
	_result_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_result_column.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	column.add_child(_result_column)
	var panel := PanelContainer.new()
	var background := StyleBoxFlat.new()
	background.bg_color = Color("#30162cb8")
	background.set_corner_radius_all(18)
	background.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", background)
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_result_column.add_child(panel)
	var header := VBoxContainer.new()
	header.add_theme_constant_override("separation", 2)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(header)
	if detector and detector.spilled_fruit:
		# The pile can hide a small fruit falling over the far wall.
		var fruit_name := detector.spilled_fruit.fruit_name
		var a_or_an := "An" if fruit_name[0].to_lower() in ["a", "e", "i", "o", "u"] else "A"
		var cause := FruityText.make_plain_label("%s %s fell out!" % [a_or_an, fruit_name])
		cause.add_theme_font_size_override("font_size", 18)
		header.add_child(cause)
	_record_label = FruityText.make_plain_label("%d merged" % counter.merges)
	_record_label.add_theme_font_size_override("font_size", 24)
	_record_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var record_row := HBoxContainer.new()
	record_row.alignment = BoxContainer.ALIGNMENT_CENTER
	record_row.add_theme_constant_override("separation", 10)
	record_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_child(record_row)
	record_row.add_child(_record_label)
	if new_high_score:
		_record_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		record_row.add_child(RecordBadge.new())
	else:
		var gap := _high_score.best - counter.merges
		var detail := "Tied best" if gap == 0 else "%d away from best" % gap
		var delta := FruityText.make_plain_label("· " + detail)
		delta.add_theme_font_size_override("font_size", 18)
		delta.add_theme_color_override("font_color", Color("#ffdf91"))
		record_row.add_child(delta)
	if recorder:
		_photo_slot = _slot(PHOTO_SIZE + Vector2(0, PHOTO_MARGIN * 2))
		_result_column.add_child(_photo_slot)
		_build_photo()

	_actions = VBoxContainer.new()
	_actions.add_theme_constant_override("separation", 8)
	_actions.custom_minimum_size.x = SHARE_WIDTH
	_actions.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_actions.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_actions.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_actions)
	if recorder:
		# Reserve the action row before the last capture so it never jumps as encoding finishes.
		_share = RecapShare.new()
		_share.size_flags_horizontal = Control.SIZE_FILL
		_share.modulate.a = 0.0
		_actions.add_child(_share)
	_play_again = FruityText.make_button("Play again", PLAY_AGAIN_COLOR, 24)
	_play_again.size_flags_horizontal = Control.SIZE_FILL
	_play_again.custom_minimum_size.y = RecapShare.SHARE_HEIGHT
	_play_again.add_theme_constant_override("outline_size", 0)
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		_play_again.add_theme_color_override(state, FruityText.OUTLINE_COLOR)
	_play_again.add_theme_color_override("font_disabled_color", FruityText.OUTLINE_COLOR * Color(1, 1, 1, 0.55))
	_play_again.disabled = true
	_play_again.pressed.connect(_restart)
	_actions.add_child(_play_again)
	if _share:
		_download = _share.download_button()

func _slot(slot_size: Vector2) -> Control:
	var slot := Control.new()
	slot.custom_minimum_size = slot_size
	slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return slot

func _build_photo():
	# Fit the photo independently from the buttons while leaving its pop-in animation intact.
	_photo_fit = Control.new()
	_photo_fit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo_slot.add_child(_photo_fit)
	_photo = PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = GifMaker.PAPER_COLOR
	style.set_corner_radius_all(GifMaker.PHOTO_RADIUS)
	style.set_content_margin_all(12)
	style.content_margin_bottom = GifMaker.PHOTO_BOTTOM_MARGIN
	style.set_border_width_all(1)
	style.border_color = Color("#e9d9c5")
	style.shadow_color = Color("#190d20a6")
	style.shadow_size = 16
	style.shadow_offset = Vector2(1, 7)
	_photo.add_theme_stylebox_override("panel", style)
	_photo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_photo.size = PHOTO_SIZE
	_photo.position.y = PHOTO_MARGIN
	_photo.pivot_offset = PHOTO_SIZE * 0.5
	_photo.visible = false
	_photo_fit.add_child(_photo)
	var grain := GifMaker.paper_grain()
	_photo.draw.connect(func():
		_photo.draw_texture_rect(grain, Rect2(Vector2(2, 2), _photo.size - Vector2(4, 4)), true)
	)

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

func debug_new_high_score():
	if not OS.is_debug_build() or detector == null or detector.has_overflowed():
		return
	if _high_score == null:
		_high_score = HighScore.new()
	_high_score._load()
	counter.merges = maxi(counter.merges, _high_score.best + 1)
	detector.force_overflow()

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
	if _photo_caption:
		_photo_caption.text = "[center]%s[/center]" % caption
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
		message += "\U01F349"
	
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

func _thumb_layout(screen: Vector2) -> bool:
	# The narrow portrait layout also helps a resized desktop browser emulate a phone.
	return screen.y > screen.x and (screen.x <= 560.0 or RecapShare.is_phone() or OS.has_feature("mobile"))

func _fit_card():
	var screen := get_viewport().get_visible_rect().size
	var room := _card_room()
	var side_by_side := _photo_slot != null and _photo_slot.visible and screen.x > screen.y \
		and room.y < 460.0 and room.x >= 460.0
	_column.vertical = not side_by_side
	_column.add_theme_constant_override("separation", 22 if side_by_side else 14)
	var action_width := minf(SHARE_WIDTH, room.x * 0.53 if side_by_side else room.x)
	_actions.custom_minimum_size.x = action_width
	_result_column.custom_minimum_size.x = minf(270.0, room.x - action_width - 22.0) if side_by_side else 0.0
	_result_column.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if side_by_side else Control.SIZE_FILL
	if _photo_slot and _photo_slot.visible:
		var base_size := PHOTO_SIZE + Vector2(0, PHOTO_MARGIN * 2)
		var header_height := _result_column.get_combined_minimum_size().y - _photo_slot.custom_minimum_size.y
		var photo_scale := 1.0
		if side_by_side:
			# A short landscape screen puts the actions beside the photo, within reach of the right thumb.
			var photo_room := Vector2(room.x - _actions.get_combined_minimum_size().x - 22.0, room.y - header_height)
			photo_scale = clampf(minf(photo_room.x / base_size.x, photo_room.y / base_size.y), MIN_PHOTO_SCALE, 1.0)
		elif _thumb_layout(screen):
			# Spend tight vertical space on usable touch targets before scaling the entire card.
			var other_height := header_height + _actions.get_combined_minimum_size().y + 14.0
			photo_scale = clampf((room.y - other_height) / base_size.y, MIN_PHOTO_SCALE, 1.0)
		_photo_slot.custom_minimum_size = base_size * photo_scale
		_photo_fit.scale = Vector2.ONE * photo_scale
	var card_size := _column.get_combined_minimum_size()
	_card.size = card_size
	_card.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_KEEP_SIZE)
	_card.position.x -= (_right_margin(screen) - MIN_SCREEN_MARGIN) * 0.5
	_card.pivot_offset = card_size * 0.5
	var fit := _fit_scale()
	## Only shift up when the centered buttons would overlap the fullscreen control.
	var center_y := (_title_space() + screen.y) * 0.5
	var lowest_center := screen.y - _bottom_margin(screen) - card_size.y * fit * 0.5
	_card.position.y = minf(center_y, lowest_center) - _card.pivot_offset.y
	if visible:
		_card.scale = Vector2.ONE * fit

func _fullscreen_clearance() -> float:
	if is_instance_valid(fullscreen_button) and fullscreen_button is FullscreenButton:
		return fullscreen_button.margin + fullscreen_button.button_size + 8.0
	return MIN_SCREEN_MARGIN

func _bottom_margin(screen: Vector2) -> float:
	if not _thumb_layout(screen):
		return MIN_SCREEN_MARGIN
	# The full-width Play again button must clear the independent fullscreen control.
	var action_width := minf(SHARE_WIDTH, screen.x - 2.0 * MIN_SCREEN_MARGIN)
	if (screen.x - action_width) * 0.5 < _fullscreen_clearance():
		return maxf(PORTRAIT_BOTTOM_MARGIN, _fullscreen_clearance())
	return PORTRAIT_BOTTOM_MARGIN

func _right_margin(screen: Vector2) -> float:
	if screen.x > screen.y and screen.y < 460.0:
		return _fullscreen_clearance()
	return MIN_SCREEN_MARGIN

func _card_room() -> Vector2:
	var screen := get_viewport().get_visible_rect().size
	var room := screen - Vector2(MIN_SCREEN_MARGIN + _right_margin(screen), MIN_SCREEN_MARGIN + _bottom_margin(screen))
	room.y -= _title_space()
	return room.max(Vector2.ONE)

func _fit_scale() -> float:
	var room := _card_room()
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

class RecordBadge extends Control:
	const INK := FruityText.OUTLINE_COLOR

	func _init() -> void:
		custom_minimum_size = Vector2(100, 84)
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var center := Vector2(50, 34)
		_shape(_burst(center, 16, 33, 29), Color("#ffda39"))
		draw_circle(center, 25, Color("#ff941c"), true, -1, true)
		draw_circle(center, 23, Color("#fff29a"), false, 2, true)
		draw_texture_rect(preload("res://fruit/icons/watermelon.png"), Rect2(35, 11, 32, 32), false)
		draw_texture_rect(preload("res://fruit/icons/strawberry.png"), Rect2(28, 26, 25, 25), false)
		draw_texture_rect(preload("res://fruit/icons/blueberry.png"), Rect2(50, 31, 18, 18), false)

		for side in [-1, 1]:
			var tail := PackedVector2Array()
			for point in [Vector2(30, 56), Vector2(49, 59), Vector2(43, 69),
					Vector2(47, 81), Vector2(24, 76)]:
				tail.append(Vector2(50 + side * point.x, point.y))
			_shape(tail, Color("#cf2451"))
		_shape(PackedVector2Array([Vector2(8, 50), Vector2(50, 46), Vector2(92, 50),
				Vector2(90, 71), Vector2(50, 68), Vector2(10, 71)]), Color("#ff4160"))
		var font := FruityText.font()
		var title := "High Score!"
		var pos := Vector2(50 - font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x / 2, 63)
		draw_string_outline(font, pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, INK)
		draw_string(font, pos, title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)

	func _burst(center: Vector2, tips: int, outer: float, inner: float) -> PackedVector2Array:
		var points := PackedVector2Array()
		for i in tips * 2:
			var radius := outer if i % 2 == 0 else inner
			points.append(center + Vector2.UP.rotated(i * PI / tips) * radius)
		return points

	func _shape(points: PackedVector2Array, color: Color) -> void:
		draw_colored_polygon(points, color)
		points.append(points[0])
		draw_polyline(points, INK, 2.5, true)
