extends SceneTree
## Run with Godot --headless -s res://tests/orbit_zoom.gd

func _initialize():
	await process_frame
	var view := SubViewport.new()
	view.size = Vector2i(390, 844)
	root.add_child(view)
	view.add_child(preload("res://level.tscn").instantiate())
	var camera = preload("res://camera/orbit_camera.gd").new()
	camera.position = Vector3(2, 5.47, 2)
	view.add_child(camera)
	var closest: float = camera._min_distance
	var furthest: float = camera._max_distance
	# Signs are centred 4.5 units from the cart, with lettering on both faces.
	assert(furthest < 4.4)
	camera._zoom(100)
	camera._process(2.0)
	for size in [Vector2i(390, 844), Vector2i(844, 390), Vector2i(600, 600), Vector2i(360, 900)]:
		view.size = size
		await process_frame
		assert(camera.keep_aspect == (Camera3D.KEEP_WIDTH if size.x < size.y else Camera3D.KEEP_HEIGHT))
		assert(is_equal_approx(camera.global_position.distance_to(camera.target), furthest))
		assert(camera._min_distance == closest and camera._max_distance == furthest)
		# One world unit at the focus should take the same fraction of the short edge.
		var projected := camera.unproject_position(camera.target + camera.global_basis.x)
		var fraction := projected.distance_to(Vector2(size) * 0.5) / mini(size.x, size.y)
		assert(is_equal_approx(fraction, 0.5 / (furthest * tan(deg_to_rad(camera.fov) * 0.5))))
	view.free()
	print("Portrait, landscape and resize zoom checks passed")
	quit()
