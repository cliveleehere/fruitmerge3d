extends SceneTree
## Run with Godot --fixed-fps 60 -s res://tests/rendering.gd (requires rendering).

func _initialize():
	await RenderingServer.frame_post_draw
	for platform in ["web_mobile", "web_desktop", "native_mobile", "native_desktop"]:
		var mobile: bool = platform.ends_with("mobile")
		var icons: bool = platform != "native_desktop"
		var game := preload("res://game.tscn").instantiate()
		var panel = game.get_node("NextFruitPanel")
		panel._horizontal = mobile
		panel._web = platform.begins_with("web")
		root.add_child(game)
		current_scene = game
		var field := PlayField.find(self)
		var camera := game.get_node("Camera3D") as Camera3D
		await RenderingServer.frame_post_draw
		for side in field._sides:
			assert(side.alpha == 1.0)
		var cursor = game.get_node("Cursor")
		if icons:
			assert(panel.find_children("*", "SubViewport", true, false).is_empty())
			assert(not panel.is_processing())
			_check_icons(panel, cursor)
			for i in 60:
				await RenderingServer.frame_post_draw
		else:
			var viewport: SubViewport = panel._slots[0].viewport
			assert(viewport.msaa_3d == Viewport.MSAA_4X)
			var previous := viewport.get_texture().get_image().get_data()
			for i in 60:
				await RenderingServer.frame_post_draw
				var pixels := viewport.get_texture().get_image().get_data()
				assert(pixels != previous)
				previous = pixels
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
		cursor.spawn_fruit(true)
		if icons:
			assert(panel._flyer.icon.texture.resource_path.ends_with("/%s.png" % cursor.next_fruit.fruit_name))
			assert(panel._slots[0].view.position == panel._slot_position(1))
			assert(cursor.ghost_reveal == 0.0)
		for i in 12:
			var pos: Vector2 = panel._flyer.view.position
			await RenderingServer.frame_post_draw
			assert(panel._flyer.view.visible and pos != panel._flyer.view.position)
		assert(field._fading)
		for i in 8:
			await RenderingServer.frame_post_draw
		if icons:
			assert(cursor.ghost_reveal > 0 and cursor.ghost_reveal < 1)
			assert(is_equal_approx(panel._flyer.view.modulate.a + cursor.ghost_reveal, 1.0))
		for i in 62:
			await RenderingServer.frame_post_draw
		assert(not field._fading and not panel._flyer.view.visible)
		if icons:
			_check_icons(panel, cursor)
			assert(not panel.is_processing() and cursor.ghost_reveal == 1.0)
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
			assert(icons or slot.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
		game.queue_free()
		await process_frame
		await RenderingServer.frame_post_draw
	# Give the audio driver time to release the game-over and music streams.
	await create_timer(0.5).timeout
	print("Preview and cart rendering checks passed")
	quit()

func _check_icons(panel, cursor):
	for i in panel._slots.size():
		var slot = panel._slots[i]
		var fruit = cursor.upcoming[i]
		assert(slot.icon.texture.resource_path.ends_with("/%s.png" % fruit.fruit_name))
		assert(is_equal_approx(slot.icon.size.x, panel.slot_size * panel._scale_for(fruit)))
		assert(slot.view.position.is_equal_approx(panel._slot_position(i)))
