extends SceneTree
## Run with Godot --fixed-fps 60 -s res://tests/rendering.gd (requires rendering).

func _initialize():
	preload("res://game/ui/game_over.gd")._high_score = preload("res://game/ui/high_score.gd").new("")
	await RenderingServer.frame_post_draw
	for platform in ["web_mobile", "web_desktop", "native_mobile", "native_desktop"]:
		var mobile: bool = platform.ends_with("mobile")
		var icons: bool = platform != "native_desktop"
		var game := (load("res://game/game.tscn") as PackedScene).instantiate()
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
		var recorder := game.get_node("RecapRecorder") as RecapRecorder
		recorder._web = platform.begins_with("web")
		if platform.begins_with("web"):
			# Exercise the shader normally substituted by the web export plugin.
			cursor._shadow_material.shader = preload("res://web/render/drop_shadow.gdshader")
			cursor._shadow_material.set_shader_parameter("profiles", preload("res://cursor/shadow_profiles.tres"))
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
		var slot = panel._slots[0]
		var start: Vector2 = slot.view.get_global_rect().get_center()
		var pixels: float = slot.fill * panel.slot_size
		var yaw: float = Fruit.ICON_TURN if icons else slot.model.rotation.y
		cursor.spawn_fruit(true)
		var ghost: MeshInstance3D = cursor._ghost
		_check_ghost(cursor)
		assert(camera.unproject_position(ghost.global_position).distance_to(start) < 0.01)
		var edge := ghost.global_position + camera.global_basis.x * ghost.scale.x
		assert(absf(camera.unproject_position(edge).distance_to(start) - pixels) < 0.01)
		var expected := Basis(Vector3.UP, camera.global_rotation.y + yaw) * Fruit.drop_basis_for(cursor.next_fruit)
		var actual := ghost.global_basis.orthonormalized()
		assert(actual.is_equal_approx(expected))
		if icons:
			assert(panel._slots[0].view.position == panel._slot_position(1))
		for i in 12:
			var before := ghost.global_transform
			await RenderingServer.frame_post_draw
			_check_ghost(cursor)
			assert(ghost.global_position != before.origin)
			assert(not ghost.global_basis.orthonormalized().is_equal_approx(before.basis.orthonormalized()))
		var replay: Camera3D = game.get_node("RecapRecorder")._camera
		var dropped: Fruit = cursor._falling.keys().front()
		assert((camera.cull_mask & ghost.layers) != 0)
		assert((game.get_node("FruitBounceLight").light_cull_mask & ghost.layers) != 0)
		assert((replay.cull_mask & ghost.layers) == 0)
		var stock_batches := 0
		for part in game.get_node("Supermarket").get_children():
			if part is MultiMeshInstance3D:
				stock_batches += 1
				assert((camera.cull_mask & part.layers) != 0)
				assert((replay.cull_mask & part.layers) == 0)
		assert(stock_batches > 0)
		for mesh in [dropped.mesh, cursor._line, cursor._shadow, cursor._falling[dropped]]:
			assert((replay.cull_mask & mesh.layers) != 0)
		assert(field._fading)
		for i in 14:
			await RenderingServer.frame_post_draw
		assert(ghost.position.is_equal_approx(cursor._ghost_rest_position))
		assert(is_equal_approx(ghost.scale.x, Fruit.diameter_for(cursor.next_fruit)))
		assert(not cursor.can_spawn())
		_check_ghost(cursor)
		for i in 56:
			await RenderingServer.frame_post_draw
		assert(cursor.can_spawn())
		_check_ghost(cursor)
		assert(not field._fading)
		if icons:
			_check_icons(panel, cursor)
			assert(not panel.is_processing())
		for side in field._sides:
			assert(side.fabric.get_shader_parameter("main_camera_position") == camera.global_position)
			assert(side.fabric.get_shader_parameter("main_alpha") == (0.0 if side.hiding else 1.0))
		# A sentinel checks that the idle path leaves existing uniforms alone.
		field._sides[0].fabric.set_shader_parameter("main_alpha", 0.5)
		await RenderingServer.frame_post_draw
		assert(field._sides[0].fabric.get_shader_parameter("main_alpha") == 0.5)
		await _check_custom_shadows(cursor)
		if recorder._web:
			recorder._on_event()
			await process_frame
			await RenderingServer.frame_post_draw
			assert(recorder._pending == 1)
			if mobile:
				recorder.discard()
				await RenderingServer.frame_post_draw
				assert(recorder.frames.is_empty())
			else:
				await recorder.finish()
				assert(recorder.frames[-2].event == recorder._events - 1)
				assert(recorder.frames[-1].event == recorder._events)
		game.get_node("OverflowDetector").force_overflow()
		await RenderingServer.frame_post_draw
		assert(not panel.is_processing())
		for item in panel._slots:
			assert(icons or item.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED)
		game.queue_free()
		await process_frame
		await RenderingServer.frame_post_draw
	# Give the audio driver time to release the game-over and music streams.
	await create_timer(0.5).timeout
	print("Preview and cart rendering checks passed")
	quit()

func _check_custom_shadows(cursor):
	var material: ShaderMaterial = cursor._shadow.material_override
	var fruits := [preload("res://fruit/data/lemon.tres"), preload("res://fruit/data/peach.tres"),
		preload("res://fruit/data/dragonfruit.tres"), preload("res://fruit/data/blueberry.tres")]
	for fruit: FruitData in fruits:
		cursor.next_fruit = fruit
		cursor._update_ghost()
		await RenderingServer.frame_post_draw
		var shadow_scale: float = material.get_shader_parameter("scale")
		var shape: int = material.get_shader_parameter("shape")
		if fruit.fruit_name == "blueberry":
			assert(shape == cursor.ShadowShape.ROUND)
			assert(is_equal_approx(shadow_scale, Fruit.drop_half_width_for(fruit)))
			continue
		assert(shape == cursor.ShadowShape[fruit.fruit_name.to_upper()])
		assert(is_equal_approx(shadow_scale, Fruit.diameter_for(fruit)))
		var profiles: Texture2D = material.get_shader_parameter("profiles")
		var image := profiles.get_image()
		var widest := 0.0
		var narrowest := 1.0
		for x in image.get_width():
			var radius := image.get_pixel(x, shape-1).r
			widest = maxf(widest, radius)
			narrowest = minf(narrowest, radius)
		assert(widest - narrowest > 0.08)
		if fruit.fruit_name == "peach":
			# The deeper crease faces +X. Check its radius to within two L8 steps.
			assert(absf(narrowest - 0.388) < 2.0 / 255.0)
			assert(absf(image.get_pixel(0, shape-1).r - narrowest) < 2.0 / 255.0)
			var body := ArrayMesh.new()
			body.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fruit.mesh.surface_get_arrays(0))
			assert(fruit.hull.points == Fruit.make_hull(body).points)
		else:
			assert(narrowest > 0.4)
		assert((widest > 0.7) == (fruit.fruit_name == "lemon"))
		var start: Vector2 = material.get_shader_parameter("heading")
		for i in 12:
			await RenderingServer.frame_post_draw
		var axis: Vector2 = material.get_shader_parameter("heading")
		var basis: Basis = cursor._ghost.global_basis
		var along := -basis.y if fruit.drop_upright else basis.x
		assert(not axis.is_equal_approx(start))
		assert(axis.is_equal_approx(Vector2(along.x, along.z).normalized()))
		cursor.spawn_fruit(true)
		var dropped: Fruit = cursor._falling.keys().back()
		var falling: ShaderMaterial = cursor._falling[dropped].material_override
		assert(falling.get_shader_parameter("shape") == shape)
		assert(is_equal_approx(shadow_scale, falling.get_shader_parameter("scale")))
		assert(falling.get_shader_parameter("profiles") == profiles)
		assert(axis.is_equal_approx(falling.get_shader_parameter("heading")))
		dropped.rotate_y(PI / 4)
		cursor._update_falling_shadows()
		assert(axis.rotated(-PI / 4).is_equal_approx(falling.get_shader_parameter("heading")))
		dropped.queue_free()
		for i in 26:
			await RenderingServer.frame_post_draw

func _check_ghost(cursor):
	assert(cursor._ghost.visible)
	var pose: Basis = cursor._ghost.global_basis.orthonormalized()
	var up := pose * Fruit.drop_basis_for(cursor.next_fruit).inverse() * Vector3.UP
	assert(up.is_equal_approx(Vector3.UP))
	for material in cursor._ghost_current:
		assert(is_equal_approx(material.albedo_color.a, cursor.ghost_alpha))

func _check_icons(panel, cursor):
	for i in panel._slots.size():
		var slot = panel._slots[i]
		var fruit = cursor.upcoming[i]
		assert(slot.icon.texture.resource_path.ends_with("/%s.png" % fruit.fruit_name))
		assert(is_equal_approx(slot.icon.size.x, panel.slot_size * panel._scale_for(fruit)))
		assert(slot.view.position.is_equal_approx(panel._slot_position(i)))
