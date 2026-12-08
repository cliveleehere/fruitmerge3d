extends Camera3D
## Orbits the play field while the right mouse button is held.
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

var _yaw := 0.0
var _pitch := 0.0
var _distance := 1.0

func _ready():
	# Start the orbit from wherever the camera was placed in the scene.
	var offset := global_position - target
	_distance = offset.length()
	_yaw = atan2(offset.x, offset.z)
	_pitch = asin(offset.y / _distance)

	var field := PlayField.find(get_tree())
	if field:
		_fit_to(field)
	_update_transform()

## Orbit the center of `field`, at a distance where the whole box fits the view.
func _fit_to(field: PlayField):
	target = field.global_position + Vector3(0, field.floor_y + field.height * 0.5, 0)
	# Radius of a sphere around the box; it fits the view from every angle.
	var w := field.half_width
	var radius := sqrt(2.0 * w * w + pow(field.height * 0.5, 2.0))
	# The narrower of the two view angles decides how far back we must be.
	var vfov := deg_to_rad(fov)
	var aspect := get_viewport().get_visible_rect().size.aspect()
	var hfov := 2.0 * atan(tan(vfov * 0.5) * aspect)
	_distance = radius / sin(minf(vfov, hfov) * 0.5) * fit_margin

func _unhandled_input(event: InputEvent):
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_yaw -= event.relative.x * sensitivity
		_pitch += event.relative.y * sensitivity
		_pitch = clampf(_pitch, deg_to_rad(min_pitch_deg), deg_to_rad(max_pitch_deg))
		_update_transform()

func _update_transform():
	var offset := Vector3(
		cos(_pitch) * sin(_yaw),
		sin(_pitch),
		cos(_pitch) * cos(_yaw)) * _distance
	global_position = target + offset
	look_at(target)
