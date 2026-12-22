extends SceneTree
## Run with Godot --headless -s res://tests/orbit_zoom.gd

func _initialize():
	await process_frame
	var view := SubViewport.new()
	view.size = Vector2i(390, 844)
	root.add_child(view)
	view.add_child(preload("res://level/cart/level.tscn").instantiate())
	var camera = preload("res://camera/orbit_camera.gd").new()
	camera.position = Vector3(2, 5.47, 2)
	view.add_child(camera)
	camera.set_process(false)
	assert(camera.fov == 60.0)
	var cases := {
		Vector2i(844, 390): Vector2(75, 1.25),
		Vector2i(1250, 900): Vector2(71.25, 1.20),
		Vector2i(600, 600): Vector2(67.5, 1.15),
		Vector2i(900, 1250): Vector2(63.75, 1.105),
		Vector2i(360, 900): Vector2(60, 1.06),
	}
	for size: Vector2i in cases:
		view.size = size
		await process_frame
		assert(camera.keep_aspect == (Camera3D.KEEP_WIDTH if size.x < size.y else Camera3D.KEEP_HEIGHT))
		assert(is_equal_approx(camera.fov, cases[size].x))
		var fit := sqrt(2.0 * 0.8 ** 2 + 1.5 ** 2) * 1.1 / sin(deg_to_rad(camera.fov) * 0.5)
		assert(is_equal_approx(camera.global_position.distance_to(camera.target), fit))
		assert(is_equal_approx(camera._max_distance, fit * cases[size].y))
		# Keep the camera in front of the supermarket signs.
		assert(camera._max_distance < 4.4)
		var projected := camera.unproject_position(camera.target + camera.global_basis.x)
		var fraction := projected.distance_to(Vector2(size) * 0.5) / mini(size.x, size.y)
		assert(is_equal_approx(fraction, 0.5 / (fit * tan(deg_to_rad(camera.fov) * 0.5))))

	for direction in [1, -1]:
		camera._zoom(direction * 100)
		camera._process(2.0)
		for size in cases:
			view.size = size
			await process_frame
			var limit: float = camera._max_distance if direction > 0 else camera._min_distance
			assert(is_equal_approx(camera.global_position.distance_to(camera.target), limit))
			assert(is_equal_approx(camera._target_distance, limit))

	camera._zoom(100)
	camera._process(0.02)
	var progress := inverse_lerp(camera._min_distance, camera._fit_distance, camera._distance)
	assert(progress > 0.0 and progress < 1.0)
	view.size = Vector2i(844, 390)
	await process_frame
	assert(is_equal_approx(camera._distance, lerpf(camera._min_distance, camera._fit_distance, progress)))
	assert(is_equal_approx(camera._target_distance, camera._max_distance))
	for control in ["wheel", "key", "pinch"]:
		camera.frame_drop(0.0, Vector3.ZERO, 0.0)
		camera._process(5.0)
		camera._zoom(-100)
		camera._process(5.0)
		var ghost := Vector3(0, 5.2, 0)
		camera.frame_drop(1.8, ghost, 0.3)
		camera._process(0.25)
		var before: float = camera.position.distance_to(camera.target)
		var pivot: Vector3 = camera.target
		assert(before > camera._min_distance and before < camera._max_distance)
		match control:
			"wheel":
				var wheel := InputEventMouseButton.new()
				wheel.button_index = MOUSE_BUTTON_WHEEL_UP
				wheel.pressed = true
				camera._unhandled_input(wheel)
			"key":
				Input.action_press("camera_zoom_in")
				camera._process(0.05)
				Input.action_release("camera_zoom_in")
			"pinch":
				camera._touches = {0: Vector2.ZERO, 1: Vector2(100, 0)}
				var drag := InputEventScreenDrag.new()
				drag.index = 1
				drag.position = Vector2(110, 0)
				camera._on_touch_drag(drag)
				camera._touches.clear()
		camera.frame_drop(1.8, ghost, 0.3)
		camera._process(5.0)
		assert(camera.target.is_equal_approx(pivot))
		assert(camera.position.distance_to(camera.target) < before)
		assert(camera._target_extra == 0.0)
		camera.frame_drop(0.0, Vector3.ZERO, 0.0)
		camera.frame_drop(1.8, ghost, 0.3)
		assert(camera._target_extra > 0.0)
	for degrees in [20.0, 60.0, 80.0]:
		var player_pitch := deg_to_rad(degrees)
		camera._pitch = player_pitch
		camera._orbit_time = 0.0
		camera.start_game_over_orbit(3.5)
		camera._process(1.75)
		var halfway: Vector3 = camera.global_position - camera.target
		camera.stop_game_over_orbit()
		var final_offset: Vector3 = camera.global_position - camera.target
		assert(is_equal_approx(halfway.normalized().y, sin(deg_to_rad((degrees + 60.0) / 2.0))))
		assert(is_equal_approx(final_offset.normalized().y, sin(deg_to_rad(60.0))))
		assert(is_equal_approx(atan2(final_offset.x, final_offset.z), camera._yaw + deg_to_rad(42.0)))
		assert(final_offset.length() > halfway.length())
		assert(camera._pitch == player_pitch)
	view.free()
	print("Portrait, landscape and resize zoom checks passed")
	quit()
