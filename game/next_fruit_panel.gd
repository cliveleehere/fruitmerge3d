extends CanvasLayer
## Corner panel showing the queue of fruits after the one on the drop line
## (Cursor.upcoming), top to bottom, each model turning slowly at a fixed size.
## Readable whatever the camera angle, and during the cooldown after a drop.
##
## After a drop the top fruit becomes the one on the line: a copy of its view
## flies from the queue to the line and fades into the cursor's ghost there.
## The rest slide up, and the new last fruit slides in from the bottom.

## The cursor whose queue is shown.
@export var cursor: Node3D
## Width and height of each fruit's view, in pixels.
@export_range(32, 256) var slot_size := 90
## Space between the views, in pixels.
@export_range(0, 64) var slot_gap := 4
## Gap between the panel and the screen corner, in pixels.
@export_range(0, 200) var margin := 16
## How fast the fruits turn, in turns per second.
@export_range(0.0, 2.0, 0.01) var turn_speed := 0.1
## Seconds the queue takes to slide up after a drop.
@export_range(0.0, 1.0, 0.01) var slide_time := 0.3
## Seconds the top fruit takes to fly to the line after a drop.
@export_range(0.0, 2.0, 0.01) var fly_time := 0.4
## Share of the flight, at its end, spent fading into the cursor's ghost.
@export_range(0.0, 1.0, 0.01) var fly_fade := 0.4

## Where each view's camera sits, looking at the fruit at the origin, and its
## field of view: together they decide how much of the view a fruit fills.
const VIEW_CAMERA_POSITION := Vector3(0, 0.9, 2.4)
const VIEW_FOV := 30.0

## One fruit on show, in its own little 3D world.
class Slot:
	var view: SubViewportContainer
	var model: MeshInstance3D
	## For fruits without a model: a sphere in the fruit's colour.
	var sphere_material := StandardMaterial3D.new()

## In queue order: [0] is at the top. After a drop the top slot, whose fruit
## has gone to the line, is reused at the bottom for the new fruit.
var _slots: Array[Slot] = []
## Holds the views, which are placed by hand so they can slide.
var _queue_area: Control
var _sphere := SphereMesh.new()
var _tween: Tween

## The view that flies from the top of the queue to the line, above the panel.
var _flyer: Slot
## Seconds left of the flight.
var _fly_left := 0.0
## Screen rectangle of the top view, where the flight starts.
var _fly_from := Rect2()

func _ready():
	if cursor == null or not cursor.has_signal("upcoming_changed"):
		push_warning("NextFruitPanel: no cursor set; nothing to show.")
		visible = false
		set_process(false)
		return
	_build(cursor.upcoming_count)
	cursor.upcoming_changed.connect(_show)
	_show(cursor.upcoming, false)  # Already chosen if the cursor was ready first.

func _process(delta):
	for slot in _slots:
		slot.model.rotate_y(TAU * turn_speed * delta)
	_flyer.model.rotate_y(TAU * turn_speed * delta)
	if _fly_left > 0.0:
		_fly_left = maxf(_fly_left - delta, 0.0)
		_update_flight()

## Fly a copy of the top view, its fruit turned the same way as `turn`, to
## the cursor's ghost.
func _start_flight(turn: float):
	if fly_time <= 0.0:
		return
	_set_fruit(_flyer, cursor.next_fruit)
	_flyer.model.rotation.y = turn
	_fly_from = Rect2(_queue_area.get_global_rect().position + _slot_position(0), Vector2.ONE * slot_size)
	_fly_left = fly_time
	_flyer.view.visible = true
	_update_flight()

## Move the flying view along: from the top of the queue to where the ghost is
## on screen (worked out afresh each frame, so it follows the line and the
## camera), shrinking or growing so its fruit matches the ghost's size, and
## fading into the ghost at the end.
func _update_flight():
	var t := 1.0 - _fly_left / fly_time
	var e := 1.0 - pow(1.0 - t, 3.0)  # Fast start, gentle landing.
	var target: Rect2 = cursor.ghost_screen_rect()
	# A fruit 1 unit across fills this share of a view, seen from the view's camera.
	var fill := 1.0 / (2.0 * VIEW_CAMERA_POSITION.length() * tan(deg_to_rad(VIEW_FOV) * 0.5))
	var width := lerpf(slot_size, target.size.x / fill, e)
	var center := _fly_from.get_center().lerp(target.get_center(), e)
	var view := _flyer.view
	view.scale = Vector2.ONE * width / slot_size
	view.position = center - Vector2.ONE * width * 0.5
	var fade := smoothstep(1.0 - fly_fade, 1.0, t) if fly_fade > 0.0 else floorf(t)
	view.modulate.a = 1.0 - fade
	cursor.ghost_reveal = fade
	if _fly_left <= 0.0:
		view.visible = false
		cursor.ghost_reveal = 1.0

## Top-left corner of the view at queue position `i`, in the queue area.
func _slot_position(i: int) -> Vector2:
	return Vector2(0, i * (slot_size + slot_gap))

## `fruits` and `advanced` as in Cursor.upcoming_changed.
func _show(fruits: Array, advanced: bool):
	if advanced:
		_start_flight(_slots[0].model.rotation.y)
		_slots.push_back(_slots.pop_front())
	for i in _slots.size():
		_set_fruit(_slots[i], fruits[i] if i < fruits.size() else null)

	if _tween:
		_tween.kill()
	var slide := advanced and slide_time > 0.0
	for i in _slots.size():
		var view := _slots[i].view
		# Each fruit slides up from the position below; the new last one from
		# just below the queue, where it is hidden.
		view.position = _slot_position(i + 1 if slide else i)
		view.modulate.a = 1.0
	if not slide:
		return
	_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	for i in _slots.size():
		_tween.tween_property(_slots[i].view, "position", _slot_position(i), slide_time)
	var newcomer: SubViewportContainer = _slots.back().view
	newcomer.modulate.a = 0.0
	_tween.tween_property(newcomer, "modulate:a", 1.0, slide_time)

func _set_fruit(slot: Slot, fruit: FruitData):
	slot.model.visible = fruit != null
	if fruit == null:
		return
	if fruit.mesh:
		slot.model.mesh = fruit.mesh
		slot.model.material_override = null
	else:
		slot.model.mesh = _sphere
		slot.sphere_material.albedo_color = fruit.color
		slot.model.material_override = slot.sphere_material

func _build(count: int):
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.35)
	style.set_corner_radius_all(12)
	style.set_content_margin_all(8)
	panel.add_theme_stylebox_override("panel", style)
	# Clicks go through to the game: dropping a fruit over the panel still works.
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, margin)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	add_child(panel)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(column)
	column.add_child(_make_label("Next", 18))

	_queue_area = Control.new()
	_queue_area.custom_minimum_size = Vector2(slot_size, _slot_position(count).y - slot_gap)
	# Hides the new last fruit until it slides in from below.
	_queue_area.clip_contents = true
	_queue_area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(_queue_area)
	for i in count:
		var slot := _build_slot()
		slot.view.position = _slot_position(i)
		_queue_area.add_child(slot.view)
		_slots.append(slot)

	# Added last, so it is drawn over the panel.
	_flyer = _build_slot()
	_flyer.view.visible = false
	add_child(_flyer.view)

## A fruit view slot_size pixels square, not yet placed anywhere.
func _build_slot() -> Slot:
	var slot := Slot.new()
	slot.view = SubViewportContainer.new()
	slot.view.stretch = true
	slot.view.size = Vector2.ONE * slot_size
	slot.view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.view.add_child(_build_view(slot))
	return slot

## A small 3D world of its own: the fruit, a camera and two lights placed like
## the game's key and fill lights.
func _build_view(slot: Slot) -> SubViewport:
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X

	var camera := Camera3D.new()
	camera.fov = VIEW_FOV
	# Slightly from above, far enough for a 1-unit fruit to fill most of the view.
	camera.transform = Transform3D.IDENTITY.translated(VIEW_CAMERA_POSITION).looking_at(Vector3.ZERO)
	view.add_child(camera)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-45, -35, 0)
	view.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-30, 145, 0)
	fill.light_energy = 0.35
	view.add_child(fill)

	slot.model = MeshInstance3D.new()
	# Start each fruit at a different turn, so they don't spin in step.
	slot.model.rotation.y = randf() * TAU
	view.add_child(slot.model)
	return view

func _make_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label
