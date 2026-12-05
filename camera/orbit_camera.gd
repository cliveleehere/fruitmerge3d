extends Camera3D

## Point the camera orbits around and looks at (center of the playing field).
@export var target := Vector3(0, 2, 0)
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
	_update_transform()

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
