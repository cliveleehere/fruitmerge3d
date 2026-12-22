extends SceneTree
## Run with Godot --headless --fixed-fps 60 -s res://tests/pile_height.gd

func _initialize():
	await process_frame
	root.get_node("Music").stop()
	var view := SubViewport.new()
	view.size = Vector2i(844, 390)
	root.add_child(view)
	current_scene = view
	var field := preload("res://level/cart/level.tscn").instantiate() as PlayField
	view.add_child(field)
	var camera = preload("res://camera/orbit_camera.gd").new()
	camera.position = Vector3(2, 5.47, 2)
	view.add_child(camera)
	var cursor = preload("res://cursor/cursor.tscn").instantiate()
	view.add_child(cursor)
	var rim := field.world_floor_y() + field.height
	var start: Vector3 = camera.position
	var pivot: Vector3 = camera.target
	var start_distance: float = camera.position.distance_to(camera.target)
	var normal: float = cursor._top_y()
	# An airborne fruit should never drag the line up with it.
	cursor.spawn_fruit(true)
	for i in 18:
		await process_frame
	assert(cursor._top_y() == normal and camera.position == start)
	var falling := get_first_node_in_group(Fruit.GROUP) as Fruit
	falling.free()

	var top := preload("res://fruit/Fruit.tscn").instantiate() as Fruit
	top.data = preload("res://fruit/data/pineapple.tres")
	top.freeze = true
	top.position = Vector3(0, rim - 0.1, 0)
	top.basis = Fruit.drop_basis_for(top.data)
	view.add_child(top)
	var peak := top.position.y
	for point in top.data.hull.points:
		peak = maxf(peak, top.collision_shape.to_global(point).y)
	assert(peak > rim and is_equal_approx(top.world_top_y(), peak))
	# A rolling fruit above the rim cannot raise the cursor.
	top.position.y -= 1.0
	var rolling := preload("res://fruit/Fruit.tscn").instantiate() as Fruit
	rolling.data = Fruit.CATALOG.fruits[0]
	rolling.gravity_scale = 0.0
	rolling.landed = true
	rolling.position.y = rim + 1.5
	rolling.linear_velocity.x = 0.2
	view.add_child(rolling)
	for i in 42:
		await process_frame
	assert(cursor._top_y() == normal and camera.position == start)
	top.position.y += 1.0
	for i in 5:
		await process_frame
	assert(cursor._top_y() > normal and cursor._lift < cursor._target_lift * 0.3)
	assert(camera.position == start)
	rolling.free()
	top.position.y += 0.44
	peak += 0.44
	for i in 80:
		await process_frame
		assert(camera.target == pivot)
	assert(cursor._top_y() > normal)
	var wide: float = camera.position.distance_to(camera.target)
	assert(wide < start_distance * 1.1)
	cursor._move_line_to(Vector3(1, 0, 1))
	for i in 5:
		await process_frame
	assert(cursor._lift > (peak - rim) * 0.7 and cursor._lift < peak - rim)
	for i in 155:
		await process_frame
		assert(camera.target == pivot)
	assert(cursor._top_y() == normal)
	assert(camera.position.distance_to(camera.target) >= wide - 0.0001)
	cursor.place_flying_ghost(Vector2(50, 50), 60.0, 0.9)
	cursor._move_line_to(Vector3.ZERO)
	assert(cursor._target_lift == 0.0)
	cursor.place_flying_ghost(Vector2(50, 50), 60.0, 1.0)
	assert(is_equal_approx(cursor._target_lift, peak - rim))
	assert(cursor._top_y() == normal)
	assert(cursor._ghost.position.is_equal_approx(cursor._ghost_rest_position))
	for i in 80:
		await process_frame
	assert(is_equal_approx(cursor._top_y(), peak + cursor.drop_height))
	assert(cursor._line.visible and cursor._line.scale.y >= cursor.drop_height - 0.01)
	assert(camera.position.distance_to(camera.target) < start_distance * 1.1)
	var raised: float = cursor._top_y()
	camera._zoom(-100)
	for i in 65:
		await process_frame
	for size in [Vector2i(390, 844), Vector2i(844, 390), Vector2i(600, 600)]:
		view.size = size
		await process_frame
		var original_fov: float = camera.fov
		# The camera eases out of a close-up, even if the new fit hits the limit.
		camera._zoom(-100)
		camera._process(5.0)
		camera.frame_drop(1.8, Vector3(0, 6, 0), 0.4)
		camera._process(0.1)
		assert(camera.target == pivot)
		var distance: float = camera.position.distance_to(camera.target)
		assert(distance > camera._min_distance and distance < camera._fit_distance)
		camera._process(5.0)
		assert(camera.fov == original_fov)
		assert(camera.target == pivot)
		assert(is_equal_approx(camera.position.distance_to(camera.target), camera._max_distance))
		for pitch in [10, 50, 85]:
			camera._pitch = deg_to_rad(pitch)
			camera._update_transform()
			for corner in [Vector3(1, 0, 1), Vector3(-1, 0, -1), Vector3(-1, 0, 1), Vector3(1, 0, -1)]:
				cursor._move_line_to(corner)
				var center: Vector3 = cursor._ghost.global_position + Vector3.UP * (0.6 - cursor._lift)
				camera.frame_drop(0.6, center, cursor._ghost_radius)
				camera._process(5.0)
				assert(camera.target == pivot)
				assert(camera.unproject_position(pivot).distance_to(Vector2(size) * 0.5) < 0.01)
				for point in cursor.next_fruit.hull.points:
					var inner: Vector3 = center + cursor._ghost.global_basis * point * 0.5
					assert(camera.is_position_in_frustum(inner), "Raised preview clipped")
				# At extreme heights the zoom cap and fixed center take priority.
				camera.frame_drop(1.8, center + Vector3.UP * 1.2, cursor._ghost_radius)
				camera._process(5.0)
				assert(camera.target == pivot)
				assert(is_equal_approx(camera.position.distance_to(pivot), camera._max_distance))
		cursor._move_line_to(Vector3.ZERO)
		cursor._frame_drop(true)
		camera._process(5.0)
	var release: Vector3 = cursor._ghost.global_position
	cursor.spawn_fruit(true)
	var dropped: Fruit = cursor._falling.keys().back()
	assert(dropped.global_position.is_equal_approx(release))
	for i in 12:
		await process_frame
	assert(cursor._top_y() == raised)
	dropped.free()
	top.free()
	for i in 220:
		await process_frame
	assert(cursor._top_y() == normal)
	assert(camera.target.is_equal_approx(Vector3(0, 1.5, 0)))
	assert(is_equal_approx(camera.position.distance_to(camera.target), camera._max_distance))
	camera._zoom(-100)
	camera._process(5.0)
	assert(is_equal_approx(camera.position.distance_to(camera.target), camera._min_distance))
	# Only a nearby settled pile grants extra reach.
	var corner := Vector3(10, 0, -10)
	cursor._move_line_to(corner)
	var normal_corner: Vector3 = cursor.global_position
	var edge_fruit := preload("res://fruit/Fruit.tscn").instantiate() as Fruit
	edge_fruit.data = Fruit.CATALOG.fruits[0]
	edge_fruit.position = Vector3(normal_corner.x, rim + 0.5, normal_corner.z)
	view.add_child(edge_fruit)
	cursor._move_line_to(corner)
	assert(cursor.global_position.is_equal_approx(normal_corner))
	edge_fruit.freeze = true
	edge_fruit.position.y = rim - 0.02
	assert(edge_fruit.world_top_y() > rim)
	cursor._move_line_to(corner)
	for i in 15:
		await process_frame
	assert(cursor.global_position.x > normal_corner.x and cursor.global_position.x < field.half_width)
	assert(cursor.global_position.z < normal_corner.z and cursor.global_position.z > -field.half_width)
	var extended: Vector3 = cursor.global_position
	# Moving aim must not transfer the settling grace period to an empty corner.
	cursor._move_line_to(-corner)
	assert(is_equal_approx(cursor.global_position.x, -normal_corner.x))
	assert(is_equal_approx(cursor.global_position.z, -normal_corner.z))
	var span := Fruit.drop_half_width_for(cursor.next_fruit) + edge_fruit.get_radius()
	cursor._move_line_to(Vector3(normal_corner.x - span * 0.75, 0, corner.z))
	assert(cursor.global_position.z < normal_corner.z and cursor.global_position.z > extended.z)
	cursor._move_line_to(corner)
	assert(cursor.global_position.is_equal_approx(extended))
	# Briefly waking the pile must not pull the aim inward, even with fresh input.
	edge_fruit.freeze = false
	edge_fruit.gravity_scale = 0.0
	edge_fruit.landed = true
	edge_fruit.linear_velocity.x = 0.2
	for i in 6:
		await process_frame
		cursor._move_line_to(corner)
		assert(cursor.global_position.is_equal_approx(extended))
	edge_fruit.freeze = true
	for i in 6:
		await process_frame
	assert(cursor.global_position.is_equal_approx(extended))
	edge_fruit.free()
	for i in 19:
		await process_frame
	assert(cursor.global_position.x < extended.x and cursor.global_position.x > normal_corner.x)
	for i in 15:
		await process_frame
	assert(cursor.global_position.is_equal_approx(normal_corner))
	view.free()
	print("Cursor easing, held automatic zoom, release height and manual zoom passed")
	quit()
