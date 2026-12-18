extends SceneTree
## Run with Godot --headless --fixed-fps 60 -s res://tests/spill.gd

func _fruit(at: Vector3) -> Fruit:
	var fruit: Fruit = preload("res://fruit/Fruit.tscn").instantiate()
	fruit.data = Fruit.CATALOG.fruits[0]
	fruit.position = at
	current_scene.add_child(fruit)
	return fruit

func _initialize():
	await process_frame
	change_scene_to_file("res://game.tscn")
	await scene_changed
	var field := PlayField.find(self)
	var rim := field.world_floor_y() + field.height
	# Already moving over the rim when another fruit triggers game over.
	var top := _fruit(Vector3(0.64, rim + 0.45, 0))
	top.linear_velocity = Vector3.RIGHT * 2.0
	var bottom := _fruit(Vector3(0, field.world_floor_y() + 0.13, 0))
	bottom.sleeping = true
	var directions := [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]
	var spilled: Array[Fruit] = []
	for direction: Vector3 in directions:
		var fruit := _fruit(direction * 2.0 + Vector3.UP * 0.3)
		fruit.linear_velocity = direction * 6.0
		spilled.append(fruit)
	var shelf: float = current_scene.get_node("Supermarket").inner_ring
	var closest := PackedFloat32Array([0, 0, 0, 0])
	var start_y := bottom.position.y
	var bounced := false
	for frame in 150:
		await physics_frame
		if top.position.y < field.world_floor_y() and top.linear_velocity.y > 0.1:
			bounced = true
		assert(bottom.position.y <= start_y + 0.001)
		assert(top.position.y <= rim + 0.451)
		for i in spilled.size():
			var distance := spilled[i].position.dot(directions[i])
			closest[i] = maxf(closest[i], distance)
			assert(distance < shelf - 0.08)
	var game_over := current_scene.get_node("GameOver")
	assert(game_over.visible)
	var reasons := game_over.find_children("*", "Label", true, false)
	assert(reasons.any(func(label): return label.text == "The blueberry fell out!"))
	assert(top.position.x > field.half_width and top.position.y < field.world_floor_y())
	assert(bounced)
	for distance in closest:
		assert(distance > shelf - 0.25)
	assert(current_scene.get_node("MergeCounter").merges == 0)
	print("No game-over lift, moving fruit kept rolling, and all four shelf rows blocked fruit")
	quit()
