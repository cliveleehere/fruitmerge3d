extends Node
## The cursor is paused while flying, so WASD and clicks don't move it or drop
## fruit.
##
## The keys are read as raw physical keys rather than input actions, so they
## stay out of the game's input map.

## The orbit camera, taken over while flying.
@export var camera: Camera3D
## Paused while flying.
@export var cursor: Node3D
## Told to end the game by F2.
@export var detector: OverflowDetector

@export_group("Drop burst")
## How many fruits F3 drops, and the seconds between them: a gap, so each has
## fallen clear of the drop height before the next appears there.
@export_range(1, 20) var burst_count := 5
@export_range(0.0, 1.0, 0.01) var burst_interval := 0.12

@export_group("Flying")
## Metres per second, and how much faster with Shift held.
@export_range(0.5, 20.0, 0.5) var fly_speed := 3.0
@export_range(1.0, 10.0, 0.5) var fast_multiplier := 4.0
## Radians per pixel of right-drag, and degrees per second with the arrows.
@export var mouse_sensitivity := 0.004
@export_range(10.0, 360.0, 5.0) var key_look_speed := 90.0

var _flying := false
var _bursting := false
var _yaw := 0.0
var _pitch := 0.0

func _ready():
	if not OS.is_debug_build():
		queue_free()
		return
	set_process(false)

## Caught before anything else, so no other key handling in the game (such as
## the drop key) also sees F1 / F2 / F3.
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
			KEY_F3:
				_drop_burst()
				get_viewport().set_input_as_handled()
	elif _flying and event is InputEventMouseMotion \
			and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_look(-event.relative.x * mouse_sensitivity, -event.relative.y * mouse_sensitivity)
		get_viewport().set_input_as_handled()

## Drops the next few fruits from the queue at random spots in the box,
## ignoring the drop cooldown, then puts the line back where it was. Goes
## through the cursor so the drops count like real ones (score, sounds, recap).
func _drop_burst():
	var field := PlayField.find(get_tree())
	if _bursting or cursor == null or field == null:
		return
	_bursting = true
	var home := cursor.global_position
	for i in burst_count:
		if detector and detector.has_overflowed():
			break
		var spot := field.global_position + Vector3(
				randf_range(-1.0, 1.0) * field.half_width, 0.0,
				randf_range(-1.0, 1.0) * field.half_width)
		cursor._move_line_to(spot)
		cursor.spawn_fruit(true)
		await get_tree().create_timer(burst_interval).timeout
	if is_instance_valid(cursor):
		cursor._move_line_to(home)
	_bursting = false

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
	# Not once the game is over: the cursor stays stopped then.
	if cursor and not (detector and detector.has_overflowed()):
		cursor.set_process(not on)
		cursor.set_process_unhandled_input(not on)
	if on:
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
	var basis := camera.global_basis
	var step := basis.x * move.x + basis.z * move.z + Vector3.UP * move.y
	camera.global_position += step.normalized() * speed * delta

func _look(yaw: float, pitch: float):
	_yaw += yaw
	_pitch = clampf(_pitch + pitch, deg_to_rad(-89.0), deg_to_rad(89.0))
	camera.global_basis = Basis.from_euler(Vector3(_pitch, _yaw, 0.0))
