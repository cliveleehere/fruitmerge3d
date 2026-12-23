extends SceneTree
## Run with Godot --headless --fixed-fps 60 -s res://tests/spill.gd

func _fruit(at: Vector3) -> Fruit:
	var fruit: Fruit = preload("res://fruit/Fruit.tscn").instantiate()
	fruit.data = Fruit.CATALOG.fruits[0]
	fruit.position = at
	current_scene.add_child(fruit)
	return fruit

func _initialize():
	preload("res://game/ui/game_over.gd")._high_score = preload("res://game/ui/high_score.gd").new("")
	await process_frame
	change_scene_to_file("res://game/game.tscn")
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
	var game_over = current_scene.get_node("GameOver")
	var camera = current_scene.get_node("Camera3D")
	var initial: Vector3 = camera.position - camera.target
	var title_position: Vector2
	for frame in ceili(game_over.REVEAL_DELAY * 60.0) + 15:
		await physics_frame
		if frame == 5:
			assert(game_over._intro_title.position.y < 0)
		if frame == 145:
			assert(not top.freeze and not bottom.freeze)
			title_position = game_over._intro_title.position
			assert(title_position.y > 0)
			assert(game_over._intro_title.is_visible_in_tree())
			assert(game_over._intro_title.size.x > 0)
			assert(not game_over._dim.visible and not game_over._card.visible)
			assert(not current_scene.get_node("NextFruitPanel").visible)
			assert(not current_scene.get_node("MergeCounter").visible)
			var offset: Vector3 = camera.position - camera.target
			assert(offset.length() > initial.length() and offset.angle_to(initial) > 0.05)
		if top.position.y < field.world_floor_y() and top.linear_velocity.y > 0.1:
			bounced = true
		assert(bottom.position.y <= start_y + 0.001)
		assert(top.position.y <= rim + 0.451)
		for i in spilled.size():
			var distance := spilled[i].position.dot(directions[i])
			closest[i] = maxf(closest[i], distance)
			assert(distance < shelf - 0.08)
	assert(game_over._intro_title.is_visible_in_tree())
	assert(game_over._intro_title.position == title_position)
	assert(game_over._card.is_visible_in_tree() and not game_over._play_again.disabled)
	assert(not paused)
	for fruit: Fruit in get_nodes_in_group(Fruit.GROUP):
		assert(fruit.freeze)
	var reasons := game_over.find_children("*", "Label", true, false)
	assert(reasons.any(func(label): return label.is_visible_in_tree() and label.text == "A blueberry fell out!"))
	assert(top.position.x > field.half_width and top.position.y < field.world_floor_y())
	assert(bounced)
	for distance in closest:
		assert(distance > shelf - 0.25)
	assert(current_scene.get_node("MergeCounter").merges == 0)
	print("No game-over lift, moving fruit kept rolling, and all four shelf rows blocked fruit")
	quit()
