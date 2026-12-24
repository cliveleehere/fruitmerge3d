extends Control

const CARD_SIZE := Vector2(144, 108)
const GESTURE_TIME := 1.5
const LOOP_TIME := GESTURE_TIME * 4.0
const LOOPS := 2
const FADE_TIME := 0.3
const INK := FruityText.OUTLINE_COLOR
const DOT := Color("ff5695")
const DROP_LINE := Color("369bc2")
const CART_TOP := Color("fff0b0")
const CART_SIDE := Color("ffbe57")
const CORNERS := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
const FRUITS := [Vector3(0.42, 0.54, -0.38), Vector3(-0.48, 0.52, -0.25), Vector3(0.33, 0.46, 0.47)]
const FRUIT_COLORS := [Color("8ab84e"), Color("ed5c58"), Color("f89739")]

var _elapsed := 0.0
var _card := StyleBoxFlat.new()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_card.bg_color = Color("fff5e9")
	_card.border_color = INK
	_card.set_border_width_all(3)
	_card.set_corner_radius_all(19)
	_card.shadow_color = Color(0.17, 0.07, 0.16, 0.3)
	_card.shadow_size = 3
	_card.shadow_offset = Vector2(0, 2)

func _process(delta: float) -> void:
	_elapsed += delta
	var remaining := LOOP_TIME * LOOPS + FADE_TIME - _elapsed
	if remaining <= 0.0:
		queue_free()
		return
	modulate.a = minf(smoothstep(0.0, FADE_TIME, _elapsed), smoothstep(0.0, FADE_TIME, remaining))
	queue_redraw()

func _draw() -> void:
	draw_style_box(_card, Rect2(Vector2.ZERO, CARD_SIZE))
	var time := fmod(minf(_elapsed, LOOP_TIME * LOOPS - 0.001), LOOP_TIME)
	var moving_cursor := time < GESTURE_TIME
	var turning := not moving_cursor and time < GESTURE_TIME * 2.0
	var beat := fmod(time, GESTURE_TIME)
	var motion := smoothstep(0.28, 1.08, beat)
	var angle := 0.18 if moving_cursor else 1.12
	if turning:
		angle = lerpf(0.18, 1.12, motion)
	var zoom_motion := 0.0
	if time >= GESTURE_TIME * 2.0:
		zoom_motion = motion if time < GESTURE_TIME * 3.0 else 1.0 - motion
	var zoom := lerpf(0.88, 1.26, zoom_motion)
	_draw_cart(angle, zoom)

	## Briefly lift the touch dots before the next gesture so the reset never reads
	## as part of the touch movement.
	var contact := smoothstep(0.05, 0.23, beat) * (1.0 - smoothstep(1.18, 1.43, beat))
	var center_x := lerpf(48.0, 96.0, motion) if moving_cursor or turning else 72.0
	if moving_cursor:
		var line_x := lerpf(-0.62, 0.62, motion)
		_draw_drop_line(line_x, angle, zoom)
		_draw_touch(Vector2(center_x, 84.0), contact)
		return
	var spacing := 12.0 if turning else lerpf(10.0, 38.0, zoom_motion)
	for direction in [-1.0, 1.0]:
		_draw_touch(Vector2(center_x + direction * spacing, 84.0), contact)

func _draw_touch(point: Vector2, contact: float) -> void:
	draw_circle(point, 9.0, Color(DOT, contact * 0.24), true, -1.0, true)
	draw_circle(point, 6.3, Color(INK, contact), true, -1.0, true)
	draw_circle(point, 4.4, Color(DOT, contact), true, -1.0, true)

func _draw_drop_line(line_x: float, angle: float, zoom: float) -> void:
	var top := _project(Vector3(line_x, 1.22, 0.0), angle, zoom)
	var bottom := _project(Vector3(line_x, -0.42, 0.0), angle, zoom)
	draw_dashed_line(top, bottom, DROP_LINE, 2.5, 3.5, true, true)
	draw_circle(top, 5.5, INK, true, -1.0, true)
	draw_circle(top, 4.0, DROP_LINE, true, -1.0, true)

func _draw_cart(angle: float, zoom: float) -> void:
	var rim := PackedVector2Array()
	var base := PackedVector2Array()
	for corner: Vector2 in CORNERS:
		rim.append(_project(Vector3(corner.x, 0.38, corner.y), angle, zoom))
		base.append(_project(Vector3(corner.x * 0.83, -0.48, corner.y * 0.83), angle, zoom))
	for corner: Vector2 in base:
		draw_circle(corner + Vector2(0, 4) * zoom, 3.5 * zoom, INK, true, -1.0, true)
	var handle := PackedVector2Array([rim[1], _project(Vector3(1.35, 0.72, -1), angle, zoom),
		_project(Vector3(1.35, 0.72, 1), angle, zoom), rim[2]])
	draw_polyline(handle, INK, 2.5, true)
	draw_colored_polygon(rim, CART_TOP)
	draw_polyline(PackedVector2Array([rim[3], rim[0], rim[1], rim[2]]), INK, 2.2, true)
	for index in FRUITS.size():
		var point := _project(FRUITS[index], angle, zoom)
		draw_circle(point, 6.3 * zoom, INK, true, -1.0, true)
		draw_circle(point, 4.8 * zoom, FRUIT_COLORS[index], true, -1.0, true)
	for edge: Vector2i in [Vector2i(0, 3), Vector2i(3, 2)]:
		var a := edge.x
		var b := edge.y
		var panel := PackedVector2Array([rim[a], rim[b], base[b], base[a]])
		draw_colored_polygon(panel, CART_SIDE)
		panel.append(rim[a])
		draw_polyline(panel, INK, 2.2, true)
		for split in [0.33, 0.67]:
			draw_line(rim[a].lerp(rim[b], split), base[a].lerp(base[b], split), INK, 1.2, true)
		draw_line(rim[a].lerp(base[a], 0.5), rim[b].lerp(base[b], 0.5), INK, 1.2, true)

func _project(point: Vector3, angle: float, zoom: float) -> Vector2:
	var turned := point.rotated(Vector3.UP, angle)
	return Vector2(72, 45) + Vector2(turned.x, turned.z * 0.42 - turned.y) * (22.0 * zoom)
