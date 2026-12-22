extends SceneTree

func _initialize():
	call_deferred("_check")

func _check():
	var controller = root.get_node("DisplayScale")
	assert(not controller.is_processing(), "Native builds should keep their normal resolution")
	assert(is_equal_approx(root.scaling_3d_scale, 1.0))
	# Simulate the ceiling on a 3x phone and feed one-second FPS samples.
	controller._max_scale = 2.0 / 3.0
	root.scaling_3d_scale = controller._max_scale
	var ui_scale := root.content_scale_factor
	controller._update_resolution(30.0)
	controller._update_resolution(60.0)
	assert(is_equal_approx(controller._quality, 1.0))
	controller._update_resolution(50.0)
	controller._update_resolution(50.0)
	assert(is_equal_approx(controller._quality, 0.9))
	assert(is_equal_approx(root.scaling_3d_scale, 0.6))
	assert(controller._settle_left == controller.SETTLE_SECONDS)
	assert(controller._slow_samples == 0)
	for i in 6:
		controller._update_resolution(30.0)
	assert(is_equal_approx(controller._quality, 0.65))
	assert(is_equal_approx(root.scaling_3d_scale, 0.65 * 2.0 / 3.0))
	for i in controller.FAST_SAMPLES - 1:
		controller._update_resolution(60.0)
	assert(is_equal_approx(controller._quality, 0.65))
	controller._update_resolution(56.0)
	for i in controller.FAST_SAMPLES:
		controller._update_resolution(60.0)
	assert(is_equal_approx(controller._quality, 0.7))
	controller._update_resolution(50.0)
	controller._reset_samples()
	controller._update_resolution(50.0)
	assert(is_equal_approx(controller._quality, 0.7))
	for i in 100:
		controller._update_resolution(60.0)
	assert(is_equal_approx(root.scaling_3d_scale, 2.0 / 3.0))
	# Exhaust the resolution range before dropping the frame rate target.
	for i in 8:
		controller._update_resolution(40.0)
	assert(is_equal_approx(controller._quality, 0.65))
	for i in controller.FALLBACK_SAMPLES - 1:
		controller._update_resolution(40.0)
	assert(controller._target_fps == 60 and Engine.max_fps == 0)
	controller._update_resolution(40.0)
	assert(controller._target_fps == 30 and Engine.max_fps == 30)
	for i in controller.FAST_SAMPLES:
		controller._update_resolution(30.0)
	assert(is_equal_approx(controller._quality, 0.7))
	for i in 4:
		controller._update_resolution(26.0)
	assert(is_equal_approx(controller._quality, 0.5))
	assert(is_equal_approx(root.scaling_3d_scale, 1.0 / 3.0))
	# The retry can become due at the emergency floor, but must wait for the
	# resolution to recover to at least 65% before testing the 60 FPS target.
	for i in controller.RETRY_SAMPLES:
		controller._update_resolution(26.0)
	assert(controller._retry_left == 0 and not controller._probing)
	for i in controller.FAST_SAMPLES * 3:
		controller._update_resolution(30.0)
	assert(is_equal_approx(controller._quality, 0.65) and not controller._probing)
	for i in controller.RETRY_SAMPLES + controller.FAST_SAMPLES:
		controller._update_resolution(30.0)
		if controller._probing:
			break
	assert(controller._probing and Engine.max_fps == 0)
	var probe_quality: float = controller._quality
	controller._update_resolution(45.0)
	assert(not controller._probing and controller._target_fps == 30 and Engine.max_fps == 30)
	assert(is_equal_approx(controller._quality, probe_quality))
	assert(controller._retry_left == controller.RETRY_SAMPLES)
	for i in controller.RETRY_SAMPLES + controller.FAST_SAMPLES:
		controller._update_resolution(30.0)
		if controller._probing:
			break
	assert(controller._probing)
	for i in controller.PROBE_SAMPLES:
		controller._update_resolution(60.0)
	assert(not controller._probing and controller._target_fps == 60 and Engine.max_fps == 0)
	for i in 100:
		controller._update_resolution(60.0)
	assert(is_equal_approx(root.scaling_3d_scale, 2.0 / 3.0))
	assert(root.content_scale_factor == ui_scale)
	# F4 test caps should drive the controller even in a desktop debug build.
	controller._max_scale = 1.0
	root.scaling_3d_scale = 1.0
	var debug = load("res://game/debug_tools.gd").new()
	root.add_child(debug)
	for cap in debug.FPS_CAPS.slice(1):
		debug._cycle_fps_cap()
		assert(controller.debug_fps_cap == cap and Engine.max_fps == cap)
		assert(controller.is_processing())
	debug._cycle_fps_cap()
	assert(controller.debug_fps_cap == 0 and Engine.max_fps == 0)
	assert(not controller.is_processing())
	debug._cycle_fps_cap(true)
	assert(controller.debug_fps_cap == 120)
	debug._cycle_fps_cap()
	debug._cycle_fps_cap()
	assert(controller.debug_fps_cap == 15 and controller.is_processing())
	for i in 8 + controller.FALLBACK_SAMPLES:
		controller._update_resolution(15.0)
	assert(controller.get_target_fps() == 30 and Engine.max_fps == 15)
	debug._update_hud()
	assert("3D render 65%" in debug._hud.text and "Target 30 FPS" in debug._hud.text)
	assert("Test cap 15 FPS" in debug._hud.text)
	controller.set_debug_fps_cap(60)
	assert(Engine.max_fps == 30 and controller._retry_left == 0)
	controller.set_debug_fps_cap(0)
	assert(not controller.is_processing() and Engine.max_fps == 0)
	assert(is_equal_approx(root.scaling_3d_scale, 1.0))
	debug.free()
	print("Adaptive resolution checks passed")
	quit()
