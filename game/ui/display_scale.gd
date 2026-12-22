extends Node
## An autoload. In the web build, draws the UI at the screen's pixel density.
## The page's canvas has every device pixel (a phone has about three per
## point), and the UI is laid out in pixels, so without this it comes out a
## third of the size on a phone: too small to read or tap.
##
## On very dense screens it also draws the 3D world at fewer pixels than the
## screen has: on a phone that is about 3 million a frame, hard work for its
## GPU, and at that density the difference is hard to see. Adapt the 3D
## resolution further during play to maintain a smooth frame rate.

const MAX_3D_DENSITY := 2.0
## Keep the cart wires and fruit skins readable at 60 FPS, with additional
## room to reduce GPU load if even the 30 FPS target is too demanding.
const MIN_QUALITY := 0.65
const FALLBACK_MIN_QUALITY := 0.5
const TARGET_FPS := 60
const FALLBACK_FPS := 30
const SAMPLE_SECONDS := 1.0
## Tolerate occasional missed refreshes. Recovery needs longer at nearly
## full speed, since raising the resolution may make the next frame slower.
const SLOW_SAMPLES := 2
const FAST_SAMPLES := 8
## If even the lowest quality cannot sustain 60 FPS, give the device a
## larger frame budget. Retry sparingly to avoid repeated visible hitches.
const FALLBACK_SAMPLES := 4
const RETRY_SAMPLES := 60
const PROBE_SAMPLES := 3
## Reallocating render buffers can itself cause a hitch. Let them settle
## before taking fresh measurements, also after loading or resizing.
const SETTLE_SECONDS := 2.0

var _max_scale := 1.0
var _quality := 1.0
var _target_fps := TARGET_FPS
var _retry_left := 0
var _probing := false
var _last_frame_usec := 0
var _settle_left := SETTLE_SECONDS
var _sample_time := 0.0
var _sample_frames := 0
var _slow_samples := 0
var _fast_samples := 0
var _round: Node
var _detector: OverflowDetector
var debug_fps_cap := 0

func _ready():
	set_process(false)
	var window := get_tree().root
	if OS.has_feature("web") or OS.is_debug_build():
		window.size_changed.connect(_reset_samples)
		process_mode = Node.PROCESS_MODE_ALWAYS
	if not OS.has_feature("web"):
		_max_scale = window.scaling_3d_scale
		return
	var density := DisplayServer.screen_get_scale()
	if density > 0.0:
		window.content_scale_factor = density
		_max_scale = minf(1.0, MAX_3D_DENSITY / density)
	window.scaling_3d_scale = _max_scale
	set_process(true)

func set_debug_fps_cap(cap: int):
	debug_fps_cap = cap
	# Exercise the same controller in the desktop editor when testing a cap.
	if not OS.has_feature("web"):
		set_process(cap > 0)
		if cap == 0:
			_quality = 1.0
			get_tree().root.scaling_3d_scale = _max_scale
			_probing = false
			_set_target(TARGET_FPS)
			return
	# Raising or removing the simulated load makes another 60 FPS trial useful.
	if _target_fps == FALLBACK_FPS and (cap == 0 or cap >= TARGET_FPS):
		_retry_left = 0
	Engine.max_fps = _effective_fps_cap()
	_reset_samples()

func _effective_fps_cap() -> int:
	if _target_fps == FALLBACK_FPS:
		return mini(FALLBACK_FPS, debug_fps_cap) if debug_fps_cap > 0 else FALLBACK_FPS
	return debug_fps_cap

func get_target_fps() -> int:
	return _target_fps

func get_quality() -> float:
	return _quality

func _process(_delta: float):
	# Measure wall-clock time, since the engine's delta can be smoothed or
	# limited when it cannot keep up with physics.
	var now := Time.get_ticks_usec()
	var elapsed := (now - _last_frame_usec) / 1000000.0
	_last_frame_usec = now
	var scene := get_tree().current_scene
	if not is_instance_valid(_round) or scene != _round:
		_round = scene
		_detector = scene.get_node_or_null("OverflowDetector") as OverflowDetector if scene else null
		_reset_samples()
		return
	# Help, scene loading and game-over GIF encoding are temporary loads.
	# A long gap can also mean the browser suspended the tab.
	if not is_instance_valid(_detector) or _detector.has_overflowed() or get_tree().paused or elapsed > 0.5:
		_reset_samples()
		return
	# An external cap is separate from the deliberate debug load simulation.
	if Engine.max_fps != _effective_fps_cap():
		_reset_samples()
		return
	if _settle_left > 0.0:
		_settle_left -= elapsed
		return
	_sample_time += elapsed
	_sample_frames += 1
	if _sample_time < SAMPLE_SECONDS:
		return
	if OS.has_feature("web") and JavaScriptBridge.eval("document.hidden", true):
		_reset_samples()
		return
	var fps := _sample_frames / _sample_time
	_sample_time = 0.0
	_sample_frames = 0
	_update_resolution(fps)

func _update_resolution(fps: float):
	var slow_fps := _target_fps - (5.0 if _target_fps == TARGET_FPS else 3.0)
	var fast_fps := _target_fps - 2.0
	_slow_samples = _slow_samples + 1 if fps < slow_fps else 0
	_fast_samples = _fast_samples + 1 if fps >= fast_fps else 0
	if _probing:
		# Test the faster target at the existing quality. If it cannot hold,
		# return to 30 immediately without repeatedly lowering the resolution.
		if fps < fast_fps:
			_probing = false
			_set_target(FALLBACK_FPS)
		elif _fast_samples >= PROBE_SAMPLES:
			_probing = false
		return
	if _target_fps == FALLBACK_FPS:
		_retry_left = maxi(0, _retry_left - 1)
		# First recover enough resolution to meet the faster mode's floor.
		var meets_quality_floor := _quality >= MIN_QUALITY or is_equal_approx(_quality, MIN_QUALITY)
		if _retry_left == 0 and _fast_samples >= FAST_SAMPLES and meets_quality_floor:
			_probing = true
			_set_target(TARGET_FPS)
			return
	elif is_equal_approx(_quality, MIN_QUALITY) and _slow_samples >= FALLBACK_SAMPLES:
		_set_target(FALLBACK_FPS)
		return
	var quality := _quality
	if _slow_samples >= SLOW_SAMPLES:
		var minimum := FALLBACK_MIN_QUALITY if _target_fps == FALLBACK_FPS else MIN_QUALITY
		quality = maxf(minimum, _quality - 0.1)
	elif _fast_samples >= FAST_SAMPLES:
		quality = minf(1.0, _quality + 0.05)
	if is_equal_approx(quality, _quality):
		return
	_quality = quality
	get_tree().root.scaling_3d_scale = _max_scale * _quality
	_reset_samples()

func _set_target(fps: int):
	_target_fps = fps
	# Let high-refresh screens run naturally in the faster mode. At 30 FPS
	# actually cap the renderer so slower devices have time between frames.
	Engine.max_fps = _effective_fps_cap()
	_retry_left = RETRY_SAMPLES if fps == FALLBACK_FPS else 0
	_reset_samples()

func _reset_samples():
	_settle_left = SETTLE_SECONDS
	_sample_time = 0.0
	_sample_frames = 0
	_slow_samples = 0
	_fast_samples = 0
