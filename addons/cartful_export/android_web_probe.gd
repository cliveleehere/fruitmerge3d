extends Node

var _window: JavaScriptObject
var _snapshot_callback: JavaScriptObject
var _fixture_callback: JavaScriptObject
var _scale_frames := PackedFloat64Array()
var _scale_trace_start := 0
var _scale_phase := 0

func _ready():
	set_process(false)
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
	_window.cartfulScaleTrace = null
	_window.cartfulReplayBenchmark = null

func _process(_delta: float):
	# Record after the controller has run, before the frame is rendered. Keep
	# samples in WASM memory so DevTools traffic cannot disturb frame pacing.
	_scale_frames.append(Time.get_ticks_usec() - _scale_trace_start)
	_scale_frames.append(DisplayScale.get_quality())
	_scale_frames.append(get_tree().root.scaling_3d_scale)
	_scale_frames.append(DisplayScale.get_target_fps())
	_scale_frames.append(Engine.max_fps)
	_scale_frames.append(_scale_phase)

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
	var replay_ready := maker != null and not maker.replay_bytes().is_empty()
	var fullscreen_clear := true
	if is_instance_valid(over._play_again) and is_instance_valid(over.fullscreen_button) and over.fullscreen_button._button.visible:
		fullscreen_clear = not over._play_again.get_global_rect().intersects(over.fullscreen_button._button.get_global_rect())
	var record_text := ""
	if is_instance_valid(over._record_label):
		record_text = over._record_label.get_parsed_text() if over._record_label is RichTextLabel else over._record_label.text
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
		"replay_ready": replay_ready,
		"replay_format": maker.replay_extension() if replay_ready else "",
		"replay_bytes": maker.replay_bytes().size() if replay_ready else 0,
		"download_ready": is_instance_valid(over._share) and over._share._available,
		"game_over_ready": is_instance_valid(over._photo) and over._photo.is_visible_in_tree()
			and over._photo.scale.is_equal_approx(Vector2.ONE) and is_zero_approx(over._card.rotation)
			and not over._play_again.disabled,
		"score_caption": over._photo_caption.get_parsed_text() if is_instance_valid(over._photo_caption) else "",
		"record_text": record_text,
		"record_detail": over._record_label.get_parent().get_child(1).get("text") if record_text != "" else "",
		"card_center": over._card.get_global_rect().get_center().y if over._card else 0,
		"available_center": _available_center(over) if over._intro_title else 0,
		"share_ready": is_instance_valid(over._share) and not over._share._buttons[0].disabled,
		"saved_high_score": preload("res://game/ui/high_score.gd").new().best if not record_text.is_empty() else 0,
		"restart_button": _button_point(over._play_again, viewport_size),
		"share_button": _button_point(over._share._buttons[0], viewport_size) if is_instance_valid(over._share) else null,
		"encoding_status": _button_point(over._share._feedback_slot, viewport_size) if is_instance_valid(over._share) else null,
		"share_width": over._share._buttons[0].get_parent().size.x * over._card.scale.x if is_instance_valid(over._share) else 0.0,
		"restart_width": over._play_again.size.x * over._card.scale.x if is_instance_valid(over._play_again) else 0.0,
		"download_button": _button_point(over._download, viewport_size),
		"share_height": over._share._buttons[0].size.y * over._card.scale.y if is_instance_valid(over._share) else 0.0,
		"restart_height": over._play_again.size.y * over._card.scale.y if is_instance_valid(over._play_again) else 0.0,
		"download_height": over._download.size.y * over._card.scale.y if is_instance_valid(over._download) else 0.0,
		"fullscreen_clear": fullscreen_clear,
	})

func _fixture(args: Array):
	if args.size() != 1:
		return
	match args[0]:
		"merge":
			_spawn_pair.call_deferred()
		"spill":
			_spawn_spill.call_deferred()
		"benchmark_replay":
			_benchmark_replay.call_deferred()
		"scale_trace_start":
			_scale_frames.clear()
			_scale_phase = 0
			_scale_trace_start = Time.get_ticks_usec()
			_reset_scale_test(0)
			set_process(true)
		"scale_trace_cap_25":
			_scale_phase = 1
			_reset_scale_test(25)
		"scale_trace_release":
			_scale_phase = 2
			DisplayScale.set_debug_fps_cap(0)
		"scale_trace_stop":
			set_process(false)
			_window.cartfulScaleTrace = JSON.stringify({
				"columns": ["time_usec", "quality", "scale", "target_fps", "cap_fps", "phase"],
				"frames": Array(_scale_frames),
			})

func _reset_scale_test(cap: int):
	# Start both measurement periods at the same density-adjusted resolution.
	DisplayScale._quality = 1.0
	get_tree().root.scaling_3d_scale = DisplayScale._max_scale
	DisplayScale._probing = false
	DisplayScale._set_target(DisplayScale.TARGET_FPS)
	DisplayScale.set_debug_fps_cap(cap)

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

func _benchmark_replay():
	var recorder := get_parent().get_node("RecapRecorder") as RecapRecorder
	var results: Array[Dictionary] = []
	for video: bool in [false, true]:
		var pictures: Array[GifEncoder.Picture] = []
		for picture in recorder.frames:
			pictures.append(GifEncoder.Picture.new(picture.decode(), picture.event))
		var maker := GifMaker.new()
		maker.prefer_video = video
		add_child(maker)
		maker.prioritize_finish()
		var start := Time.get_ticks_usec()
		maker.make(pictures, 1.5, "Replay benchmark")
		await maker.finished
		results.append({"requested": "mp4" if video else "gif", "format": maker.replay_extension(),
			"frames": pictures.size(), "bytes": maker.replay_bytes().size(),
			"milliseconds": (Time.get_ticks_usec() - start) / 1000.0})
		maker.queue_free()
		await get_tree().process_frame
	_window.cartfulReplayBenchmark = JSON.stringify(results)


## On short phones the fullscreen button reserves extra space below Play again.
func _available_center(over) -> float:
	var screen := get_viewport().get_visible_rect().size
	var center: float = (over._intro_title.get_global_rect().end.y + screen.y) * 0.5
	return minf(center, screen.y - over._bottom_margin(screen) - over._card.get_global_rect().size.y * 0.5)
