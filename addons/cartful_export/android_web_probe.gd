extends Node

var _window: JavaScriptObject
var _snapshot_callback: JavaScriptObject
var _fixture_callback: JavaScriptObject

func _ready():
	_window = JavaScriptBridge.get_interface("window")
	# Retain the callbacks for the lifetime of this round, including while help pauses the game.
	_snapshot_callback = JavaScriptBridge.create_callback(_snapshot)
	_fixture_callback = JavaScriptBridge.create_callback(_fixture)
	_window.cartfulTestSnapshot = _snapshot_callback
	_window.cartfulTestFixture = _fixture_callback

func _exit_tree():
	_window.cartfulTestSnapshot = null
	_window.cartfulTestFixture = null
	_window.cartfulTestState = null

func _button_point(button: Control, viewport_size: Vector2) -> Variant:
	if not is_instance_valid(button) or not button.is_visible_in_tree():
		return null
	# The browser uses CSS pixels and Godot may scale the UI by device density.
	var point := button.get_global_transform_with_canvas() * (button.size * 0.5) / viewport_size
	return [point.x, point.y]

func _snapshot(_args: Array):
	var game := get_parent()
	var cursor = game.get_node("Cursor")
	var camera := game.get_node("Camera3D") as Camera3D
	var queue = game.get_node("NextFruitPanel")
	var help = game.get_node("HelpScreen")
	var over = game.get_node("GameOver")
	var recorder := game.get_node("RecapRecorder") as RecapRecorder
	var viewport_size := get_viewport().get_visible_rect().size
	var camera_offset: Vector3 = camera.position - camera.get("target")
	var aim: Vector3 = cursor.global_position
	var maker := recorder.gif_maker
	var gif_ready := maker != null and maker.gif.size() > 6 and maker.gif.slice(0, 6).get_string_from_ascii() == "GIF89a"
	_window.cartfulTestState = JSON.stringify({
		"round": str(game.get_instance_id()),
		"android": OS.has_feature("web_android"),
		"touch": DisplayServer.is_touchscreen_available(),
		"viewport": [viewport_size.x, viewport_size.y],
		"horizontal_queue": queue._horizontal,
		"icon_queue": queue._use_icons,
		"upcoming": cursor.upcoming.size(),
		"drops": cursor.drop_count,
		"can_drop": cursor.can_spawn(),
		"aiming": cursor._aim_touch != -1,
		"aim": [aim.x, aim.z],
		"heading": atan2(camera_offset.z, camera_offset.x),
		"zoom": camera_offset.length(),
		"min_zoom": camera.get("_min_distance"),
		"fruit_count": get_tree().get_nodes_in_group(Fruit.GROUP).size(),
		"score": game.get_node("MergeCounter").get("merges"),
		"paused": get_tree().paused,
		"help_open": is_instance_valid(help._screen) and help._screen.is_visible_in_tree(),
		"help_button": _button_point(help._button, viewport_size),
		"close_help_button": _button_point(help._close_button, viewport_size),
		"overflowed": game.get_node("OverflowDetector").has_overflowed(),
		"replay_frames": recorder.frames.size(),
		"gif_ready": gif_ready,
		"download_ready": is_instance_valid(over._share) and not over._share._save_button.disabled,
		"game_over_ready": is_instance_valid(over._photo) and over._photo.is_visible_in_tree()
			and over._photo.scale.is_equal_approx(Vector2.ONE) and is_zero_approx(over._card.rotation)
			and not over._play_again.disabled,
		"score_caption": over._photo_caption.get_parsed_text() if is_instance_valid(over._photo_caption) else "",
		"restart_button": _button_point(over._play_again, viewport_size),
	})

func _fixture(args: Array):
	if args.size() != 1:
		return
	match args[0]:
		"merge":
			_spawn_pair.call_deferred()
		"spill":
			_spawn_spill.call_deferred()

func _spawn_pair():
	var field := PlayField.find(get_tree())
	# Overlapping berries exercise real physics and scoring independently of the random drop order.
	for side: float in [-1.0, 1.0]:
		_spawn_berry(field.position + Vector3(-0.35 + side * 0.07, field.floor_y + 0.8, 0.35))

func _spawn_spill():
	var field := PlayField.find(get_tree())
	# Place a physical fruit beyond the rim so the normal overflow and replay path runs.
	_spawn_berry(field.position + Vector3(field.half_width + 0.6, field.floor_y + field.height * 0.5, 0))

func _spawn_berry(at: Vector3):
	var fruit := preload("res://fruit/Fruit.tscn").instantiate() as Fruit
	fruit.data = Fruit.CATALOG.fruits[0]
	fruit.position = at
	get_parent().add_child(fruit)
