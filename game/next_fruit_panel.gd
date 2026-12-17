extends CanvasLayer
## In its own panel, so the queue is readable whatever the camera angle, and
## during the cooldown after a drop.

## The cursor whose queue is shown.
@export var cursor: Node3D
@export var detector: OverflowDetector
## Width and height of each fruit's view, in pixels.
@export_range(32, 256) var slot_size := 90
## Phones show the queue in a row across the top, not a column down the
## side, where it covered the cart on their small screens; smaller, so the row
## fits beside the score in portrait.
@export_range(32, 256) var phone_slot_size := 60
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
## Size of the smallest fruit's model next to the largest's, which fills its
## view. Fruits in between grow evenly (by the same factor each step), so the
## queue hints at how big each fruit is without the small ones getting lost.
@export_range(0.2, 1.0, 0.01) var smallest_scale := 0.7

const VIEW_CAMERA_POSITION := Vector3(0, 0.9, 2.4)
const VIEW_FOV := 30.0
# Match the framing used by fruit/icons/make_icons.gd.
const ICON_FOV := 25.0
const UPRIGHT_ICON_SCALE := 0.72

class Slot:
	var view: Control
	var icon: TextureRect
	var fill: float
	var viewport: SubViewport
	var model: MeshInstance3D
	var sphere_material: StandardMaterial3D

var _slots: Array[Slot] = []
## Placed by hand rather than by a container, so they can slide.
var _queue_area: Control
var _sphere := SphereMesh.new()
var _tween: Tween

## Left to right (phones) rather than top to bottom.
var _horizontal := RecapShare.is_phone() or OS.has_feature("mobile")

var _web := RecapShare.is_web()
var _use_icons: bool

var _flyer: Slot
var _fly_left := 0.0
var _fly_from := Rect2()

func _ready():
	if cursor == null or not cursor.has_signal("upcoming_changed"):
		push_warning("NextFruitPanel: no cursor set; nothing to show.")
		visible = false
		set_process(false)
		return
	if _horizontal:
		slot_size = phone_slot_size
	_use_icons = _web or _horizontal
	_build(cursor.upcoming_count)
	if detector:
		detector.overflowed.connect(_stop)
	cursor.upcoming_changed.connect(_show)
	_show(cursor.upcoming, false)  # Already chosen if the cursor was ready first.
	set_process(not _use_icons)

func _process(delta: float):
	if not _use_icons:
		for slot in _slots:
			slot.model.rotate_y(TAU * turn_speed * delta)
	if _fly_left > 0.0:
		if _flyer.model:
			_flyer.model.rotate_y(TAU * turn_speed * delta)
		_fly_left = maxf(_fly_left - delta, 0.0)
		_update_flight()

func _stop():
	set_process(false)
	_flyer.view.visible = false
	cursor.ghost_reveal = 1.0
	for slot in _slots:
		if slot.viewport:
			slot.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED

func _start_flight():
	if fly_time <= 0.0:
		return
	_set_fruit(_flyer, cursor.next_fruit)
	if _flyer.model:
		_flyer.model.rotation.y = _slots[0].model.rotation.y
	_fly_from = Rect2(_queue_area.get_global_rect().position + _slot_position(0), Vector2.ONE * slot_size)
	_fly_left = fly_time
	_flyer.view.visible = true
	set_process(true)
	_update_flight()

## The ghost's place on screen is worked out afresh each frame, so the flight
## follows the line and the camera.
func _update_flight():
	var t := 1.0 - _fly_left / fly_time
	var e := 1.0 - pow(1.0 - t, 3.0)
	var target: Rect2 = cursor.ghost_screen_rect()
	# Account for padding around the fruit in the icon or viewport.
	var width := lerpf(slot_size, target.size.x / _flyer.fill, e)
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
		set_process(not _use_icons)

func _slot_position(i: int) -> Vector2:
	var along := i * (slot_size + slot_gap)
	return Vector2(along, 0) if _horizontal else Vector2(0, along)

func _show(fruits: Array, advanced: bool):
	if advanced:
		_start_flight()
		_slots.push_back(_slots.pop_front())
	for i in _slots.size():
		_set_fruit(_slots[i], fruits[i] if i < fruits.size() else null)

	if _tween:
		_tween.kill()
	var slide := advanced and slide_time > 0.0
	for i in _slots.size():
		var view := _slots[i].view
		view.position = _slot_position(i + 1 if slide else i)
		view.modulate.a = 1.0
	if not slide:
		return
	_tween = create_tween().set_parallel().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	for i in _slots.size():
		_tween.tween_property(_slots[i].view, "position", _slot_position(i), slide_time)
	var newcomer: Control = _slots.back().view
	newcomer.modulate.a = 0.0
	_tween.tween_property(newcomer, "modulate:a", 1.0, slide_time)

func _set_fruit(slot: Slot, fruit: FruitData):
	if slot.icon:
		slot.icon.visible = fruit != null
	else:
		slot.model.visible = fruit != null
	if fruit == null:
		return
	var fruit_scale := _scale_for(fruit)
	var fov := ICON_FOV if slot.icon else VIEW_FOV
	slot.fill = fruit_scale / (2.0 * VIEW_CAMERA_POSITION.length() * tan(deg_to_rad(fov) * 0.5))
	if slot.icon:
		slot.icon.texture = load("res://fruit/icons/%s.png" % fruit.fruit_name)
		slot.icon.size = Vector2.ONE * slot_size * fruit_scale
		slot.icon.position = (slot.view.size - slot.icon.size) * 0.5
		if fruit.drop_upright:
			slot.fill *= UPRIGHT_ICON_SCALE
		return
	if fruit.mesh:
		slot.model.mesh = fruit.mesh
		slot.model.material_override = null
	else:
		slot.model.mesh = _sphere
		slot.sphere_material.albedo_color = fruit.color
		slot.model.material_override = slot.sphere_material
	# Turned as it will drop, so it matches the ghost it flies into.
	slot.model.rotation.z = Fruit.drop_tilt_for(fruit)
	slot.model.scale = Vector3.ONE * fruit_scale

func _build(count: int):
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.45)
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
	column.add_child(FruityText.make("Next", 20))

	_queue_area = Control.new()
	var length := count * (slot_size + slot_gap) - slot_gap
	_queue_area.custom_minimum_size = Vector2(length, slot_size) if _horizontal else Vector2(slot_size, length)
	# Hides the new last fruit until it slides in from below (or the right).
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

func _build_slot() -> Slot:
	var slot := Slot.new()
	if _use_icons:
		slot.view = Control.new()
		slot.icon = TextureRect.new()
		slot.icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		slot.icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.view.add_child(slot.icon)
	else:
		var container := SubViewportContainer.new()
		container.stretch = true
		slot.view = container
		slot.sphere_material = StandardMaterial3D.new()
		slot.viewport = _build_view(slot)
		container.add_child(slot.viewport)
	slot.view.size = Vector2.ONE * slot_size
	slot.view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return slot

## Lights placed like the game's key and fill lights, so fruits look as they do
## in play.
func _build_view(slot: Slot) -> SubViewport:
	var view := SubViewport.new()
	view.own_world_3d = true
	view.transparent_bg = true
	view.msaa_3d = Viewport.MSAA_4X

	var camera := Camera3D.new()
	camera.fov = VIEW_FOV
	# Far enough for a 1-unit fruit to fill most of the view.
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

func _scale_for(fruit: FruitData) -> float:
	var fruits := Fruit.CATALOG.fruits
	var smallest := Fruit.diameter_for(fruits[0])
	var largest := Fruit.diameter_for(fruits[fruits.size() - 1])
	if largest <= smallest:
		return 1.0
	# Scale = (diameter / largest) ^ k, with k putting the smallest at smallest_scale.
	var k := log(smallest_scale) / log(smallest / largest)
	return pow(Fruit.diameter_for(fruit) / largest, k)
