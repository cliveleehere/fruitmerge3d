extends SceneTree
## Run with Godot --fixed-fps 60 -s res://tests/rendering.gd (requires rendering).

func _initialize():
	await RenderingServer.frame_post_draw
	for mobile in [true, false]:
		var game := preload("res://game.tscn").instantiate()
		var panel = game.get_node("NextFruitPanel")
		panel._horizontal = mobile
		root.add_child(game)
		current_scene = game
		var field := PlayField.find(self)
		var camera := game.get_node("Camera3D") as Camera3D
		await RenderingServer.frame_post_draw
		for side in field._sides:
			assert(side.alpha == 1.0)
		var viewport: SubViewport = panel._slots[0].viewport
		assert(viewport.msaa_3d == (Viewport.MSAA_2X if mobile else Viewport.MSAA_4X))
		var previous := viewport.get_texture().get_image().get_data()
		var changes := 0
		for i in 60:
			await RenderingServer.frame_post_draw
			var pixels := viewport.get_texture().get_image().get_data()
			if pixels != previous:
				changes += 1
			previous = pixels
		print("Mobile ", mobile, " preview changes per 60 frames ", changes)
		assert(changes == (30 if mobile else 60))
		assert(field._fading)
		for i in 60:
			await RenderingServer.frame_post_draw
		assert(not field._fading)
		var hidden := 0
		for side in field._sides:
			if side.alpha == 0.0:
				hidden += 1
		assert(hidden == 2)
		camera.global_position *= Vector3(-1, 1, -1)
		camera.look_at(camera.target)
		game.get_node("Cursor").spawn_fruit(true)
		for i in 12:
			var pos: Vector2 = panel._flyer.view.position
			await RenderingServer.frame_post_draw
			assert(panel._flyer.view.visible and pos != panel._flyer.view.position)
		assert(field._fading)
		for i in 70:
			await RenderingServer.frame_post_draw
		assert(not field._fading and not panel._flyer.view.visible)
		for side in field._sides:
			assert(side.fabric.get_shader_parameter("main_camera_position") == camera.global_position)
			assert(side.fabric.get_shader_parameter("main_alpha") == (0.0 if side.hiding else 1.0))
		# A sentinel checks that the idle path leaves existing uniforms alone.
		field._sides[0].fabric.set_shader_parameter("main_alpha", 0.5)
		await RenderingServer.frame_post_draw
		assert(field._sides[0].fabric.get_shader_parameter("main_alpha") == 0.5)
		game.get_node("OverflowDetector").force_overflow()
		await RenderingServer.frame_post_draw
		assert(not panel.is_processing())
		for slot in panel._slots:
			assert(slot.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
		game.queue_free()
		await process_frame
		await RenderingServer.frame_post_draw
	# Give the audio driver time to release the game-over and music streams.
	await create_timer(0.5).timeout
	print("Preview and cart rendering checks passed")
	quit()
