extends Node
## Shortcuts for testing, only in debug builds (running from the editor or a
## debug export); in a release build this node removes itself.
##
##   F1  Fly the camera freely, and F1 again to go back to the orbit camera.
##       WASD fly (relative to where the camera looks), E / Q up / down, hold
##       Shift to go faster. Look around with right-drag or the arrow keys.
##       The cursor is paused meanwhile, so WASD and clicks don't move it or
##       drop fruit.
##   F2  Show the game-over screen now (as if the box had overflowed).
##
## The keys are read as raw physical keys rather than input actions, so they
## stay out of the game's input map.

## The orbit camera, taken over while flying.
@export var camera: Camera3D
## Paused while flying.
@export var cursor: Node3D
## Told to end the game by F2.
@export var detector: OverflowDetector

@export_group("Flying")
## Metres per second, and how much faster with Shift held.
@export_range(0.5, 20.0, 0.5) var fly_speed := 3.0
@export_range(1.0, 10.0, 0.5) var fast_multiplier := 4.0
## Radians per pixel of right-drag, and degrees per second with the arrows.
@export var mouse_sensitivity := 0.004
@export_range(10.0, 360.0, 5.0) var key_look_speed := 90.0

var _flying := false
var _yaw := 0.0
var _pitch := 0.0

func _ready():
	if not OS.is_debug_build():
		queue_free()
		return
	set_process(false)

## Caught before anything else, so no other key handling in the game (such as
## the drop key) also sees F1 / F2.
func _input(event: InputEvent):
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_F1:
				_set_flying(not _flying)
				get_viewport().set_input_as_handled()
			KEY_F2:
				_set_flying(false)
				if detector:
					detector.force_overflow()
				get_viewport().set_input_as_handled()
	elif _flying and event is InputEventMouseMotion \
			and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_look(-event.relative.x * mouse_sensitivity, -event.relative.y * mouse_sensitivity)
		get_viewport().set_input_as_handled()

func _set_flying(on: bool):
	if on == _flying or camera == null:
		return
	_flying = on
	set_process(on)
	# The orbit camera stops steering while we fly; turned back on, it puts
	# the camera back where it was orbiting.
	camera.set_process(not on)
	camera.set_process_unhandled_input(not on)
	if not on and camera.has_method("_update_transform"):
		camera._update_transform()
	# The cursor rests too, unless the game is over (it stays stopped then).
	if cursor and not (detector and detector.has_overflowed()):
		cursor.set_process(not on)
		cursor.set_process_unhandled_input(not on)
	if on:
		# Start looking the way the camera already looks.
		var forward := -camera.global_basis.z
		_yaw = atan2(-forward.x, -forward.z)
		_pitch = asin(clampf(forward.y, -1.0, 1.0))
	print("Debug fly camera: ", "on" if on else "off")

func _process(delta: float):
	var look := Vector2(
		float(Input.is_physical_key_pressed(KEY_LEFT)) - float(Input.is_physical_key_pressed(KEY_RIGHT)),
		float(Input.is_physical_key_pressed(KEY_UP)) - float(Input.is_physical_key_pressed(KEY_DOWN)))
	if look != Vector2.ZERO:
		_look(look.x * deg_to_rad(key_look_speed) * delta, look.y * deg_to_rad(key_look_speed) * delta)
	var move := Vector3(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_E)) - float(Input.is_physical_key_pressed(KEY_Q)),
		float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W)))
	if move == Vector3.ZERO:
		return
	var speed := fly_speed * (fast_multiplier if Input.is_physical_key_pressed(KEY_SHIFT) else 1.0)
	# Forward and sideways follow the view; up and down stay straight up and down.
	var basis := camera.global_basis
	var step := basis.x * move.x + basis.z * move.z + Vector3.UP * move.y
	camera.global_position += step.normalized() * speed * delta

## Turn the view by `yaw` (left is positive) and `pitch` (up is positive).
func _look(yaw: float, pitch: float):
	_yaw += yaw
	_pitch = clampf(_pitch + pitch, deg_to_rad(-89.0), deg_to_rad(89.0))
	camera.global_basis = Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
