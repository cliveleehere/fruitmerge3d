extends Node
## The cursor is paused while flying, so WASD and clicks don't move it or drop
## fruit.
##
## The keys are read as raw physical keys rather than input actions, so they
## stay out of the game's input map.

const FPS_CAPS := [0, 15, 20, 25, 30, 40, 45, 50, 55, 60, 90, 120]
const GameOver = preload("res://game/ui/game_over.gd")

## The orbit camera, taken over while flying.
@export var camera: Camera3D
## Paused while flying.
@export var cursor: Node3D
## Told to end the game by F2.
@export var detector: OverflowDetector
@export var recorder: RecapRecorder
@export var game_over: GameOver

@export_group("Drop burst")
## Seconds between the fruits F3 drops while held: a gap, so each has fallen
## clear of the drop height before the next appears there.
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
var _hud: Label
var _hud_toggle: Button

func _ready():
	if not OS.is_debug_build():
		queue_free()
		return
	set_process(false)
	_build_hud()

func _build_hud():
	var layer := CanvasLayer.new()
	layer.layer = 3
	layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(layer)
	_hud = Label.new()
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.custom_minimum_size.x = 165
	_hud.add_theme_font_size_override("font_size", 14)
	var background := StyleBoxFlat.new()
	background.bg_color = Color(0.03, 0.04, 0.07, 0.78)
	background.set_corner_radius_all(8)
	background.set_content_margin_all(10)
	_hud.add_theme_stylebox_override("normal", background)
	layer.add_child(_hud)
	if OS.has_feature("web"):
		_hud_toggle = Button.new()
		_hud_toggle.focus_mode = Control.FOCUS_NONE
		_hud_toggle.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_hud_toggle.add_theme_font_size_override("font_size", 14)
		for state in ["normal", "hover", "pressed"]:
			_hud_toggle.add_theme_stylebox_override(state, background)
		_hud_toggle.pressed.connect(_toggle_hud)
		layer.add_child(_hud_toggle)
	get_viewport().size_changed.connect(_fit_hud)
	_hud.hide()
	_fit_hud()
	var timer := Timer.new()
	timer.wait_time = 0.5
	timer.timeout.connect(_update_hud)
	layer.add_child(timer)
	timer.start()

func _update_hud():
	if not _hud.visible:
		return
	var cap := "uncapped" if Engine.max_fps == 0 else "cap %d" % Engine.max_fps
	var text := "%d FPS  ·  %s\n" % [Engine.get_frames_per_second(), cap]
	text += "3D render %.0f%%\n" % (get_tree().root.scaling_3d_scale * 100.0)
	if DisplayScale.is_processing():
		text += "Target %d FPS, quality %.0f%%\n" % [DisplayScale.get_target_fps(), DisplayScale.get_quality() * 100.0]
	if DisplayScale.debug_fps_cap > 0:
		text += "Test cap %d FPS\n" % DisplayScale.debug_fps_cap
	if recorder:
		var maker := recorder.gif_maker
		var count := recorder.frames.size()
		if maker == null:
			text += "Replay frames  %d\n" % count
		elif maker._video:
			text += "MP4 encoding  %d%%\n" % mini(99, roundi(maker.replay_progress() * 100.0))
		elif maker.replay_extension() == "mp4":
			text += "MP4 encoded  %d/%d\n" % [count, count]
		elif not maker._finishing and maker.prefer_video and GifMaker.VideoEncoder.available():
			# AVC encoding starts at game over, after the score and final picture are known.
			text += "MP4 queued  %d frames\n" % count
		else:
			text += "GIF encoded  %d/%d\n" % [maker.encoded_frame_count(), count]
	text += "\n~ / Tap   Toggle Debug UI" if _hud_toggle else "\n~   Toggle Debug UI"
	text += "\nF1   " + ("Exit fly mode" if _flying else "Fly camera")
	if _flying:
		text += "\nWASD   Move\nQ / E   Down / up\nShift   Faster\nArrows or RMB   Look"
	text += "\nF2   Game over\nF3   Hold to drop\nF4 / Shift+F4   FPS cap\nF5   New high score"
	text += "\n1–9, 0   Fruit 1–10\nShift+0   Fruit 11"
	if _hud.text != text:
		_hud.text = text
		_fit_hud()

func _fit_hud():
	# Leave space for the merge counter above and the help button below.
	var height := get_viewport().get_visible_rect().size.y
	_hud.reset_size()
	var zoom := clampf((height - 216.0) / _hud.size.y, 0.55, 1.0)
	_hud.scale = Vector2.ONE * zoom
	_hud.position = Vector2(16, roundf((height - _hud.size.y * zoom) * 0.5 + 28))
	if _hud_toggle:
		# Keep the reopen button at the same corner as the expanded panel.
		_hud_toggle.position = _hud.position
		_hud_toggle.text = "" if _hud.visible else "Debug +"
		_hud_toggle.self_modulate.a = 0.0 if _hud.visible else 1.0
		_hud_toggle.size = _hud.size * zoom if _hud.visible else Vector2(88, 44)

func _toggle_hud() -> void:
	_hud.visible = not _hud.visible
	_update_hud()
	_fit_hud()

## Caught before anything else, so no other key handling in the game (such as
## the drop key) also sees F1 through F5 or the number keys.
func _input(event: InputEvent):
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_QUOTELEFT:
				_toggle_hud()
				get_viewport().set_input_as_handled()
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
			KEY_F4:
				if not event.alt_pressed:
					_cycle_fps_cap(event.shift_pressed)
					get_viewport().set_input_as_handled()
			KEY_F5:
				_set_flying(false)
				if game_over:
					game_over.debug_new_high_score()
				get_viewport().set_input_as_handled()
			KEY_0, KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
				_drop_numbered(event.physical_keycode - KEY_0, event.shift_pressed)
				get_viewport().set_input_as_handled()
	elif _flying and event is InputEventMouseMotion \
			and event.button_mask & MOUSE_BUTTON_MASK_RIGHT:
		_look(-event.relative.x * mouse_sensitivity, -event.relative.y * mouse_sensitivity)
		get_viewport().set_input_as_handled()

func _cycle_fps_cap(backwards := false):
	var index := FPS_CAPS.find(DisplayScale.debug_fps_cap)
	index = posmod(index + (-1 if backwards else 1), FPS_CAPS.size())
	var cap: int = FPS_CAPS[index]
	DisplayScale.set_debug_fps_cap(cap)
	print("Debug FPS cap: ", str(cap) if cap else "automatic")
	_update_hud()

## Shift+0 selects the eleventh fruit because the keys after 0 control zoom.
func _drop_numbered(digit: int, shifted: bool):
	var index := 9 if digit == 0 else digit - 1
	if digit == 0 and shifted:
		index = 10
	var fruits := Fruit.CATALOG.fruits
	if cursor == null or index >= fruits.size() or (detector and detector.has_overflowed()):
		return
	cursor.drop(fruits[index])

## Routing debug drops through the cursor preserves sounds and recap events.
func _drop_burst():
	if _bursting or cursor == null:
		return
	_bursting = true
	while Input.is_physical_key_pressed(KEY_F3) and is_instance_valid(cursor):
		if detector and detector.has_overflowed():
			break
		cursor.spawn_fruit(true)
		await get_tree().create_timer(burst_interval).timeout
	_bursting = false

func _set_flying(on: bool):
	if on == _flying or camera == null:
		return
	_flying = on
	_update_hud()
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
