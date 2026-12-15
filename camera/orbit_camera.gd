extends Camera3D

## Point the camera orbits around and looks at. Replaced by the center of the
## PlayField when there is one; the starting angle is measured from this point.
@export var target := Vector3(0, 2, 0)
## How much room to leave around the box: 1 = the box just fits the view.
## Only used when there is a PlayField.
@export_range(0.5, 3.0, 0.01) var fit_margin := 1.1
## How far above the walls to keep in view too, for the fruit waiting on the
## drop line (Cursor.drop_height plus a mid-sized fruit).
## Only used when there is a PlayField.
@export_range(0.0, 3.0, 0.05) var fit_above := 1.0
## Radians of rotation per pixel of mouse movement.
@export var sensitivity := 0.005
## Radians of rotation per pixel two fingers move together on a touch screen.
@export var touch_sensitivity := 0.005
## Pitch limits in degrees (angle above the horizontal).
@export_range(-89.0, 89.0) var min_pitch_deg := 10.0
@export_range(-89.0, 89.0) var max_pitch_deg := 85.0

@export_group("Zoom")
## Closest zoom, as a fraction of the starting distance. The camera never goes
## inside a sphere around the box, whatever this is set to.
@export_range(0.1, 1.0, 0.01) var min_zoom := 0.5
## Furthest zoom, as a multiple of the starting distance.
@export_range(1.0, 5.0, 0.01) var max_zoom := 1.25
## How much one wheel notch changes the distance: 0.1 = 10% per notch.
@export_range(0.01, 0.5, 0.01) var zoom_step := 0.1
## How quickly the camera catches up with the zoom; higher is snappier.
@export_range(1.0, 30.0, 0.5) var zoom_smoothing := 12.0

@export_group("Keys")
## How fast the arrow keys orbit and tilt the camera, in degrees per second.
@export_range(10.0, 360.0, 5.0) var key_rotate_speed := 90.0
## How fast + and - zoom, in wheel notches per second.
@export_range(0.5, 20.0, 0.5) var key_zoom_speed := 6.0

var _yaw := 0.0
var _pitch := 0.0
var _distance := 1.0
var _target_distance := 1.0
var _min_distance := 0.0
var _max_distance := INF
## The view the last game ended with. Play again reloads the scene, and the
## player has usually turned and zoomed to a view they like by then; a new
## game carries on from it rather than snapping back to the start.
static var _kept_view := false
static var _kept_yaw := 0.0
static var _kept_pitch := 0.0
static var _kept_distance := 0.0
## Set by lock_controls().
var _locked := false
## Touch: two fingers dragging turn the camera and pinching zooms (one finger
## aims the drop line: Cursor). Where each finger down on the game (not on the
## UI) is, by touch index.
var _touches := {}

func _ready():
	var offset := global_position - target
	_distance = offset.length()
	_yaw = atan2(offset.x, offset.z)
	_pitch = asin(offset.y / _distance)

	var inside_radius := 0.0
	var field := PlayField.find(get_tree())
	if field:
		_update_aspect()
		get_viewport().size_changed.connect(_update_aspect)
		inside_radius = _fit_to(field)
	_target_distance = _distance
	# Stay outside the box's bounding sphere, plus the near plane, so walls
	# never clip through the camera.
	_min_distance = maxf(_distance * min_zoom, inside_radius + near)
	_max_distance = maxf(_distance * max_zoom, _min_distance)
	if _kept_view:
		_yaw = _kept_yaw
		_pitch = _kept_pitch
		_distance = clampf(_kept_distance, _min_distance, _max_distance)
		_target_distance = _distance
	_update_transform()

func _exit_tree():
	_kept_view = true
	_kept_yaw = _yaw
	_kept_pitch = _pitch
	_kept_distance = _target_distance

## Keep the same field of view across the shorter dimension. Portrait gets
## more vertical room without moving the camera behind the supermarket signs.
func _update_aspect():
	var size := get_viewport().get_visible_rect().size
	keep_aspect = KEEP_WIDTH if size.x < size.y else KEEP_HEIGHT

func _fit_to(field: PlayField) -> float:
	var tall := field.height + fit_above
	target = field.global_position + Vector3(0, field.floor_y + tall * 0.5, 0)
	# A sphere, so the box fits the view from every angle.
	var w := field.half_width
	var radius := sqrt(2.0 * w * w + pow(tall * 0.5, 2.0))
	_distance = radius / sin(deg_to_rad(fov) * 0.5) * fit_margin
	return radius

func _unhandled_input(event: InputEvent):
	if _locked:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
		return
	if event is InputEventScreenDrag:
		if _touches.has(event.index):
			_on_touch_drag(event)
		return
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_yaw -= event.relative.x * sensitivity
		_pitch += event.relative.y * sensitivity
		_pitch = clampf(_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
		_update_transform()
	elif event is InputEventMouseButton and event.pressed:
		# Some mice and touchpads report a fractional factor per event.
		var notches: float = event.factor if event.factor > 0.0 else 1.0
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_zoom(-notches)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_zoom(notches)

## The two fingers' midpoint moving turns the camera like a right-drag; the
## change in the gap between them zooms. Further fingers are ignored.
func _on_touch_drag(event: InputEventScreenDrag):
	var fingers := _touches.keys()
	if _touches.size() < 2 or event.index not in fingers.slice(0, 2):
		_touches[event.index] = event.position
		return
	var a: Vector2 = _touches[fingers[0]]
	var b: Vector2 = _touches[fingers[1]]
	var mid_before := (a + b) * 0.5
	var gap_before := a.distance_to(b)
	_touches[event.index] = event.position
	a = _touches[fingers[0]]
	b = _touches[fingers[1]]
	var moved := (a + b) * 0.5 - mid_before
	_yaw -= moved.x * touch_sensitivity
	_pitch = clampf(_pitch + moved.y * touch_sensitivity,
		deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
	var gap := a.distance_to(b)
	if gap_before > 1.0 and gap > 1.0:
		# Fingers apart zooms in, as on a photo; straight to the new distance,
		# so it stays under the fingers.
		_target_distance = clampf(_target_distance * gap_before / gap, _min_distance, _max_distance)
		_distance = _target_distance
	_update_transform()

func _notification(what: int):
	# Fingers lifted while the game was paused (the help screen) were never
	# seen lifting.
	if what == NOTIFICATION_UNPAUSED:
		_touches.clear()

## Holds the view where it is, for good: no more turning or zooming. The
## game-over screen sits over the game, and a drag or a wheel turned while
## reading it shouldn't move the view behind.
func lock_controls():
	_locked = true
	_target_distance = _distance

func _zoom(notches: float):
	_target_distance = clampf(_target_distance * pow(1.0 + zoom_step, notches),
		_min_distance, _max_distance)

func _process(delta: float):
	_handle_keys(delta)
	if is_equal_approx(_distance, _target_distance):
		return
	_distance = lerpf(_distance, _target_distance, 1.0 - exp(-zoom_smoothing * delta))
	if absf(_distance - _target_distance) < 0.0005:
		_distance = _target_distance
	_update_transform()

func _handle_keys(delta: float):
	if _locked:
		return
	var turn := Input.get_axis(&"camera_rotate_left", &"camera_rotate_right")
	if turn != 0.0:
		# The same way round as dragging the mouse left or right.
		_yaw -= turn * deg_to_rad(key_rotate_speed) * delta
		_update_transform()
	var tilt := Input.get_axis(&"camera_rotate_down", &"camera_rotate_up")
	if tilt != 0.0:
		# Up raises the camera towards looking straight down, like dragging the
		# mouse down.
		_pitch = clampf(_pitch + tilt * deg_to_rad(key_rotate_speed) * delta,
			deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
		_update_transform()
	var zoom := Input.get_axis(&"camera_zoom_in", &"camera_zoom_out")
	if zoom != 0.0:
		_zoom(zoom * key_zoom_speed * delta)

func _update_transform():
	var offset := Vector3(
		cos(_pitch) * sin(_yaw),
		sin(_pitch),
		cos(_pitch) * cos(_yaw)) * _distance
	global_position = target + offset
	look_at(target)
