extends Camera3D
## Orbits the play field while the right mouse button is held, and zooms with
## the mouse wheel. Keys do the same while held: the Left and Right arrows
## orbit (camera_rotate_left/right), the Up and Down arrows tilt
## (camera_rotate_up/down), + and - zoom (camera_zoom_in/out).
## If the scene has a PlayField, the camera orbits the box's center and backs
## off far enough to keep the whole box in view, so it follows the box's size.
## The starting angle comes from where the camera is placed in the scene.

## Point the camera orbits around and looks at. Replaced by the center of the
## PlayField when there is one; the starting angle is measured from this point.
@export var target := Vector3(0, 2, 0)
## How much room to leave around the box: 1 = the box just fits the view.
## Only used when there is a PlayField.
@export_range(0.5, 3.0, 0.01) var fit_margin := 1.1
## Radians of rotation per pixel of mouse movement.
@export var sensitivity := 0.005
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
## Distance the zoom is heading to; _distance eases toward it.
var _target_distance := 1.0
var _min_distance := 0.0
var _max_distance := INF

func _ready():
	# Start the orbit from wherever the camera was placed in the scene.
	var offset := global_position - target
	_distance = offset.length()
	_yaw = atan2(offset.x, offset.z)
	_pitch = asin(offset.y / _distance)

	var inside_radius := 0.0
	var field := PlayField.find(get_tree())
	if field:
		inside_radius = _fit_to(field)
	_target_distance = _distance
	# Stay outside the box's bounding sphere, plus the near plane, so walls
	# never clip through the camera.
	_min_distance = maxf(_distance * min_zoom, inside_radius + near)
	_max_distance = maxf(_distance * max_zoom, _min_distance)
	_update_transform()

## Orbit the center of `field`, at a distance where the whole box fits the view.
## Returns the radius of a sphere around the box.
func _fit_to(field: PlayField) -> float:
	target = field.global_position + Vector3(0, field.floor_y + field.height * 0.5, 0)
	# Radius of a sphere around the box; it fits the view from every angle.
	var w := field.half_width
	var radius := sqrt(2.0 * w * w + pow(field.height * 0.5, 2.0))
	# The narrower of the two view angles decides how far back we must be.
	var vfov := deg_to_rad(fov)
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var hfov := 2.0 * atan(tan(vfov * 0.5) * aspect)
	_distance = radius / sin(minf(vfov, hfov) * 0.5) * fit_margin
	return radius

func _unhandled_input(event: InputEvent):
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

## Positive `notches` zoom out, negative zoom in.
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

## Orbit and zoom while the keys are held.
func _handle_keys(delta: float):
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
