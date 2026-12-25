class_name InputIcons

const KEY_SIZE := 46.0
const KEY_FONT_SIZE := 25
const FACE := Color(0.96, 0.94, 0.9)
const OUTLINE := FruityText.OUTLINE_COLOR
const HIGHLIGHT := Color(1.0, 0.6, 0.12)
const MOUSE_SIZE := Vector2(28, 42)
const MOTION_ROOM := 15.0

enum Mouse { MOVE, LEFT_CLICK, RIGHT_DRAG, WHEEL }

const ARROWS := {
	"left": Vector2.LEFT,
	"right": Vector2.RIGHT,
	"up": Vector2.UP,
	"down": Vector2.DOWN,
}

static func key(label: String) -> Control:
	var font := FruityText.font()
	var width := maxf(KEY_SIZE, font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_FONT_SIZE).x + 18.0)
	if label in ARROWS:
		width = KEY_SIZE
	var cap := _control(Vector2(width, KEY_SIZE))
	cap.draw.connect(func():
		var face := StyleBoxFlat.new()
		face.bg_color = FACE
		face.border_color = OUTLINE
		face.set_border_width_all(2)
		# A deeper bottom edge, so it reads as a key standing up.
		face.border_width_bottom = 5
		face.set_corner_radius_all(6)
		cap.draw_style_box(face, Rect2(Vector2.ZERO, cap.size))
		var middle := Vector2(cap.size.x * 0.5, (cap.size.y - 3.0) * 0.5)
		if label in ARROWS:
			_draw_triangle(cap, middle, ARROWS[label], 6.0, OUTLINE)
		else:
			var text_width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_FONT_SIZE).x
			var baseline := middle.y + (font.get_ascent(KEY_FONT_SIZE) - font.get_descent(KEY_FONT_SIZE)) * 0.5
			cap.draw_string(font, Vector2(middle.x - text_width * 0.5, baseline), label, HORIZONTAL_ALIGNMENT_LEFT, -1, KEY_FONT_SIZE, OUTLINE))
	return cap

static func keys(labels: Array) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 3)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for label: String in labels:
		row.add_child(key(label))
	return row

static func mouse(use: Mouse) -> Control:
	var moves := use == Mouse.MOVE or use == Mouse.RIGHT_DRAG
	var room := MOTION_ROOM if moves else 0.0
	var icon := _control(MOUSE_SIZE + Vector2.ONE * room * 2.0)
	icon.draw.connect(func():
		var body := Rect2(Vector2.ONE * room, MOUSE_SIZE)
		var split_y := MOUSE_SIZE.y * 0.42
		var radius := int(MOUSE_SIZE.x * 0.5)
		var shell := StyleBoxFlat.new()
		shell.bg_color = FACE
		shell.border_color = OUTLINE
		shell.set_border_width_all(2)
		shell.set_corner_radius_all(radius)
		icon.draw_style_box(shell, body)
		if use == Mouse.LEFT_CLICK or use == Mouse.RIGHT_DRAG:
			var button := StyleBoxFlat.new()
			button.bg_color = HIGHLIGHT
			button.border_color = OUTLINE
			button.set_border_width_all(2)
			var half := Vector2(MOUSE_SIZE.x * 0.5, split_y)
			if use == Mouse.LEFT_CLICK:
				button.corner_radius_top_left = radius
				icon.draw_style_box(button, Rect2(body.position, half + Vector2(1, 0)))
			else:
				button.corner_radius_top_right = radius
				icon.draw_style_box(button, Rect2(body.position + Vector2(half.x - 1, 0), half + Vector2(1, 0)))
		icon.draw_line(body.position + Vector2(1, split_y), body.position + Vector2(MOUSE_SIZE.x - 1, split_y), OUTLINE, 2.0)
		icon.draw_line(body.position + Vector2(MOUSE_SIZE.x * 0.5, 1), body.position + Vector2(MOUSE_SIZE.x * 0.5, split_y), OUTLINE, 2.0)
		var wheel := StyleBoxFlat.new()
		wheel.bg_color = HIGHLIGHT if use == Mouse.WHEEL else OUTLINE
		wheel.border_color = OUTLINE
		wheel.set_border_width_all(1)
		wheel.set_corner_radius_all(3)
		var wheel_size := Vector2(6, split_y * 0.6) if use == Mouse.WHEEL else Vector2(4, split_y * 0.45)
		icon.draw_style_box(wheel, Rect2(body.position + Vector2((MOUSE_SIZE.x - wheel_size.x) * 0.5, (split_y - wheel_size.y) * 0.5), wheel_size))
		if moves:
			var y := room + MOUSE_SIZE.y * 0.5
			_draw_triangle(icon, Vector2(room * 0.45, y), Vector2.LEFT, 6.0, Color.WHITE, true)
			_draw_triangle(icon, Vector2(icon.size.x - room * 0.45, y), Vector2.RIGHT, 6.0, Color.WHITE, true)
			var x := icon.size.x * 0.5
			_draw_triangle(icon, Vector2(x, room * 0.55), Vector2.UP, 6.0, Color.WHITE, true)
			_draw_triangle(icon, Vector2(x, icon.size.y - room * 0.55), Vector2.DOWN, 6.0, Color.WHITE, true))
	return icon

static func _control(size: Vector2) -> Control:
	var control := Control.new()
	control.custom_minimum_size = size
	control.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	control.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return control

static func _draw_triangle(canvas: Control, center: Vector2, direction: Vector2, radius: float, color: Color, outlined := false):
	var side := direction.orthogonal()
	var points := PackedVector2Array([
		center + direction * radius,
		center - direction * radius * 0.6 + side * radius,
		center - direction * radius * 0.6 - side * radius,
	])
	if outlined:
		var closed := points.duplicate()
		closed.append(points[0])
		canvas.draw_polyline(closed, OUTLINE, 3.0, true)
	canvas.draw_colored_polygon(points, color)

enum Gesture { MOVE, LIFT, TURN, PINCH }

## Google Material Symbols Rounded, Apache 2.0 (icons/material-LICENSE.txt).
const GESTURES := {
	Gesture.MOVE: preload("res://game/ui/icons/swipe.svg"),
	Gesture.LIFT: preload("res://game/ui/icons/touch_app.svg"),
	Gesture.TURN: preload("res://game/ui/icons/swipe_left_2.svg"),
	Gesture.PINCH: preload("res://game/ui/icons/pinch_zoom_in.svg"),
}

static func gesture(kind: Gesture) -> Control:
	var icon := TextureRect.new()
	icon.texture = GESTURES[kind]
	icon.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	icon.custom_minimum_size = Vector2(88, 88)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return icon
