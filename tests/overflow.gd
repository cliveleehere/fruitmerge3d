extends SceneTree
## Run with --headless --fixed-fps 60 -s res://tests/overflow.gd

func _initialize():
	await process_frame
	root.get_node("Music").stop()
	var field := preload("res://level.tscn").instantiate() as PlayField
	root.add_child(field)
	var detector := OverflowDetector.new()
	root.add_child(detector)
	var rim := field.world_floor_y() + field.height
	var berry := preload("res://fruit/Fruit.tscn").instantiate() as Fruit
	berry.data = Fruit.CATALOG.fruits[0]
	# A contact just inside the rounded rim. Jolt pushes it back into the cart.
	var y := rim - 0.025
	berry.position = Vector3(field.half_width_at(y) + 0.003, y, 0.0)
	root.add_child(berry)
	assert(not detector._fell_out(berry, rim), "The berry is still touching the inside of the rim")
	for i in 30:
		await physics_frame
	assert(not detector.has_overflowed())
	assert(berry.position.x < field.half_width_at(berry.position.y))

	# Exercise all four walls without letting physics move the test body.
	detector.set_physics_process(false)
	berry.freeze = true
	for side in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
		var outside: Vector3 = side * (field.half_width + PlayField.WALL_THICKNESS + 0.3)
		berry.position = outside + Vector3.UP * (rim + 0.5)
		assert(not detector._fell_out(berry, rim))
		berry.position.y = rim - 0.01
		assert(not detector._fell_out(berry, rim), "Part of the berry is still above the rim")
		berry.position.y = rim - 0.5
		assert(detector._fell_out(berry, rim))
		detector._physics_process(1.0 / 60.0)
		assert(not detector.has_overflowed(), "One transient step ended the game")
		berry.position = Vector3.UP
		detector._physics_process(1.0 / 60.0)
	# Check both sides of the clamp threshold without rounding the exact
	# boundary through a single-precision Vector3.
	berry.position.y = field.world_floor_y() - Fruit.MAX_IMPACT_DIP + 0.01
	assert(not detector._fell_out(berry, rim))
	berry.position.y -= 0.02
	assert(detector._fell_out(berry, rim))
	berry.position = Vector3(1.5, rim - 0.6, 0.0)
	berry.merging = true
	for i in 3:
		detector._physics_process(1.0 / 60.0)
	assert(not detector.has_overflowed())
	berry.free()

	# Let a real drop travel over the far rim, with the detector running.
	detector.set_physics_process(true)
	var spill := preload("res://fruit/Fruit.tscn").instantiate() as Fruit
	spill.data = Fruit.CATALOG.fruits[0]
	spill.position = Vector3(0.0, rim + 0.45, -field.half_width + 0.16)
	spill.linear_velocity = Vector3.FORWARD * 2.0
	root.add_child(spill)
	for i in 60:
		await physics_frame
		if detector.has_overflowed():
			break
	assert(detector.has_overflowed() and not spill.can_merge)
	assert(detector.spilled_fruit == spill.data)
	assert(spill.position.y + spill.get_radius() < rim)
	assert(-spill.position.z > field.half_width + PlayField.WALL_THICKNESS)
	print("Rim recovery, wall clearance, floor tolerance and confirmed spill checks passed")
	quit()
