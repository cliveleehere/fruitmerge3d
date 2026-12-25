extends CanvasLayer

## Once the game ends, the ? button goes: the game-over screen has the stage.
@export var detector: OverflowDetector
@export var cursor: Node3D
## Gap between the ? button and the screen's bottom-left corner, in pixels.
@export_range(0, 200) var margin := 16
@export_range(24, 128) var button_size := 52
## Least room kept between the help panel and the screen's edges, in pixels;
## on a small window the panel shrinks to keep it.
@export_range(0, 200) var screen_margin := 40

const HELP := [
	"Drop fruits into the cart.",
	"Two of the same fruit merge into the next one up.",
	"Each merge scores one point.",
	"Don't let any fruit fall out!",
]
const CONTROLS := [
	[InputIcons.Mouse.MOVE, ["W", "A", "S", "D"], "Move the drop line"],
	[InputIcons.Mouse.LEFT_CLICK, ["Space"], "Drop"],
	[InputIcons.Mouse.RIGHT_DRAG, ["left", "up", "down", "right"], "Turn the camera"],
	[InputIcons.Mouse.WHEEL, ["+", "-"], "Zoom"],
]
const TOUCH_CONTROLS := [
	["Drag one finger", "Move the drop line"],
	["Lift your finger", "Drop"],
	["Drag two fingers", "Turn the camera"],
	["Pinch two fingers", "Zoom"],
]
const BUTTON_COLOR := Color(1.0, 0.6, 0.12)
const CLOSE_COLOR := Color(0.3, 0.72, 0.25)
const CAMERA_HINT := preload("res://game/ui/camera_gesture_hint.gd")

## Play again reloads the scene, but the hint is only shown once per launch.
static var _camera_hint_seen := false

var _button: Button
var _screen: Control
var _close_button: Button
var _panel: Control
var _camera_hint: Control

func _ready():
	# Keeps running while the help pauses the rest of the game, so it can close.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_button()
	if cursor and (RecapShare.is_phone() or OS.has_feature("mobile")) \
			and not _camera_hint_seen:
		cursor.first_fruit_landed.connect(_show_camera_hint, CONNECT_ONE_SHOT)
	if detector:
		detector.overflowed.connect(func():
			_dismiss_camera_hint()
			_close()
			_button.visible = false)

func _show_camera_hint():
	if _camera_hint_seen or not _button.visible:
		return
	_camera_hint_seen = true
	_camera_hint = CAMERA_HINT.new()
	add_child(_camera_hint)
	_camera_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_camera_hint.offset_left = margin
	_camera_hint.offset_right = margin + CAMERA_HINT.CARD_SIZE.x
	_camera_hint.offset_bottom = -margin - button_size - 8.0
	_camera_hint.offset_top = _camera_hint.offset_bottom - CAMERA_HINT.CARD_SIZE.y

func _dismiss_camera_hint():
	if is_instance_valid(_camera_hint):
		_camera_hint.hide()
		_camera_hint.queue_free()

func _build_button():
	_button = FruityText.make_button("?", BUTTON_COLOR, 34)
	_button.custom_minimum_size = Vector2.ONE * button_size
	var round_style: StyleBoxFlat
	for state in ["normal", "hover", "pressed"]:
		round_style = _button.get_theme_stylebox(state).duplicate()
		round_style.set_corner_radius_all(button_size)
		round_style.set_content_margin_all(0)
		round_style.set_border_width_all(3)
		_button.add_theme_stylebox_override(state, round_style)
	_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, margin)
	_button.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_button.pressed.connect(_toggle)
	add_child(_button)

func _build_panel():
	_screen = ColorRect.new()
	_screen.color = Color(0, 0, 0, 0.55)
	_screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_screen.visible = false
	_screen.gui_input.connect(func(event: InputEvent):
		# Only a click: the wheel sends button presses too, and scrolling
		# shouldn't close it.
		if event is InputEventMouseButton and event.pressed \
				and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			_close())
	add_child(_screen)

	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.06, 0.1, 0.9)
	style.set_corner_radius_all(24)
	style.set_content_margin_all(28)
	style.border_color = FruityText.OUTLINE_COLOR
	style.set_border_width_all(3)
	panel.add_theme_stylebox_override("panel", style)
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_screen.add_child(panel)
	_panel = panel
	panel.resized.connect(_fit_panel)
	get_viewport().size_changed.connect(_fit_panel)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	panel.add_child(column)
	column.add_child(FruityText.make("How to play", 68, "wave amp=30 freq=3"))
	var instructions := "\n".join(HELP)
	if RecapShare.is_phone():
		instructions = instructions.replace("merge into", "merge\ninto")
	column.add_child(_body(instructions, 34))
	column.add_child(MergeChain.new())
	column.add_child(_controls())
	_close_button = FruityText.make_button("Got it!", CLOSE_COLOR, 40)
	# Focused while open, so Space or Enter closes the help. The focus box is a
	# copy of the button's own box, so it lies exactly over the border.
	_close_button.focus_mode = Control.FOCUS_ALL
	var ring: StyleBoxFlat = _close_button.get_theme_stylebox("normal").duplicate()
	ring.draw_center = false
	ring.border_color = Color.WHITE
	_close_button.add_theme_stylebox_override("focus", ring)
	_close_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_close_button.custom_minimum_size.x = 200
	_close_button.pressed.connect(_close)
	column.add_child(_close_button)

func _controls() -> Control:
	var touch := DisplayServer.is_touchscreen_available()
	if RecapShare.is_phone():
		return _touch_controls()
	if not touch:
		return _mouse_and_key_controls()
	var both := VBoxContainer.new()
	both.add_theme_constant_override("separation", 14)
	both.add_child(_mouse_and_key_controls())
	both.add_child(_touch_controls())
	return both

func _touch_controls() -> Control:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 8)
	for kind in InputIcons.Gesture.values():
		var control: Array = TOUCH_CONTROLS[kind]
		var gesture := _body(control[0], 34)
		gesture.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		gesture.add_theme_color_override("font_color", BUTTON_COLOR)
		grid.add_child(InputIcons.gesture(kind))
		var labels := VBoxContainer.new()
		labels.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		labels.add_child(gesture)
		var action := _body(control[1], 34)
		action.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		labels.add_child(action)
		grid.add_child(labels)
	return grid

func _mouse_and_key_controls() -> Control:
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	for control: Array in CONTROLS:
		var mouse := InputIcons.mouse(control[0])
		mouse.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		grid.add_child(mouse)
		grid.add_child(_body("or", 24))
		grid.add_child(InputIcons.keys(control[1]))
		var action := _body(control[2], 34)
		action.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		action.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		grid.add_child(action)
	return grid

## Plain white text in the UI's font, outlined like the fruity letters:
## rainbow letters are hard to read in whole sentences.
func _body(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", FruityText.font())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_constant_override("outline_size", maxi(4, font_size / 4))
	label.add_theme_color_override("font_outline_color", FruityText.OUTLINE_COLOR)
	label.add_theme_constant_override("line_spacing", 4)
	return label

func _toggle():
	if _screen and _screen.visible:
		_close()
	else:
		_open()

func _open():
	_dismiss_camera_hint()
	if not _screen:
		_build_panel()
	_screen.visible = true
	get_tree().paused = true
	_close_button.grab_focus()

func _close():
	if _screen and _screen.visible:
		_screen.visible = false
		get_tree().paused = false

func _unhandled_input(event: InputEvent):
	if _screen and _screen.visible and event.is_action_pressed(&"ui_cancel"):
		_close()
		get_viewport().set_input_as_handled()

## Scaled rather than squeezed: the panel's contents don't wrap or shrink.
## It sits on a ColorRect, not in a container, so the scale stays put.
func _fit_panel():
	var room := get_viewport().get_visible_rect().size - Vector2.ONE * screen_margin * 2.0
	if RecapShare.is_phone():
		room = get_viewport().get_visible_rect().size - Vector2.ONE * 24.0
	var fit := minf(1.0, minf(room.x / _panel.size.x, room.y / _panel.size.y))
	_panel.pivot_offset = _panel.size * 0.5
	_panel.scale = Vector2.ONE * fit
