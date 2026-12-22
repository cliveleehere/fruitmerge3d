extends SceneTree
## Run with Godot --headless -s res://tests/touch_aim.gd

var camera
var cursor

func _touch(index: int, at: Vector2, pressed: bool):
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = at
	event.pressed = pressed
	cursor._unhandled_input(event)
	camera._unhandled_input(event)

func _drag(index: int, at: Vector2):
	var event := InputEventScreenDrag.new()
	event.index = index
	event.position = at
	cursor._unhandled_input(event)
	camera._unhandled_input(event)

func _initialize():
	await process_frame
	var view := SubViewport.new()
	view.size = Vector2i(390, 844)
	root.add_child(view)
	view.add_child(preload("res://level/cart/level.tscn").instantiate())
	camera = preload("res://camera/orbit_camera.gd").new()
	camera.position = Vector3(2, 5.47, 2)
	view.add_child(camera)
	cursor = preload("res://cursor/cursor.tscn").instantiate()
	view.add_child(cursor)
	var start := Vector2(90, 300)
	for first in [0, 1]:
		var before: Vector3 = camera.position
		_touch(0, start, true)
		cursor._process(0.05)
		var pose: Basis = cursor._ghost.basis
		var time: float = cursor._dashes.get_shader_parameter("dash_time")
		_touch(1, start + Vector2(140, 0), true)
		_drag(1, start + Vector2(220, -50))
		cursor._process(0.05)
		assert(cursor._ghost.basis == pose and cursor._dashes.get_shader_parameter("dash_time") == time)
		_touch(first, start, false)
		_drag(1 - first, start + Vector2(5, 10))
		cursor._process(0.05)
		assert(cursor._ghost.basis == pose and cursor._dashes.get_shader_parameter("dash_time") == time)
		_touch(1 - first, start, false)
		cursor._process(0.05)
		assert(cursor._ghost.basis != pose and cursor._dashes.get_shader_parameter("dash_time") > time)
		assert(camera.position != before)
		assert(cursor.drop_count == 0 and cursor.position == Vector3.ZERO)
		_touch(0, start, true)
		_drag(0, start + Vector2(3, 0))
		assert(cursor.position.dot(camera.global_basis.x) > 0)
		_touch(1, start, true)
		_touch(1, start, false)
		_touch(0, start, false)
		cursor.position = Vector3.ZERO

	for size in [Vector2i(390, 844), Vector2i(844, 390)]:
		view.size = size
		await process_frame
		for pitch in [10, 20, 35, 50, 70, 85]:
			for yaw in range(0, 360, 45):
				var reference := Vector3.ZERO
				for distance in [3.4, camera._min_distance, camera._max_distance]:
					camera._distance = distance
					camera._pitch = deg_to_rad(pitch)
					camera._yaw = deg_to_rad(yaw)
					camera._update_transform()
					_check_axes()
					cursor._slide_by_touch(Vector2(12, -9))
					if distance == 3.4:
						reference = cursor.position
					assert(cursor.position.is_equal_approx(reference), "Zoom changed swipe sensitivity")
					cursor.position = Vector3.ZERO
	view.free()
	print("Touch gesture, direction and sensitivity checks passed")
	quit()

func _check_axes():
	var right: Vector3 = camera.global_basis.x
	var toward := right.cross(Vector3.UP)
	cursor._slide_by_touch(Vector2(5, 0))
	var side: float = cursor.position.dot(right)
	assert(absf(cursor.position.dot(toward)) < 0.00001)
	assert(side > 0)
	cursor.position = Vector3.ZERO
	var floor_at: Vector2 = camera.unproject_position(cursor.position)
	cursor._slide_by_touch(Vector2(0, 5))
	var near_step: float = cursor.position.dot(toward)
	assert(is_equal_approx(near_step, side))
	assert(absf(cursor.position.dot(right)) < 0.00001)
	assert(camera.unproject_position(cursor.position).y > floor_at.y)
	cursor.position = Vector3.ZERO
