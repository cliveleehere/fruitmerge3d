extends SceneTree
## Run with --main-pack <Windows pack> -s <absolute path to this script>.

func _initialize():
	await process_frame
	root.get_node("Music").stop()
	var scene := (load("res://game.tscn") as PackedScene).instantiate()
	# Inspect before _ready so a runtime rebuild cannot mask missing baked data.
	var field := scene.get_node("level-scene") as PlayField
	var cart := field.get_node("Cart")
	var materials := []
	for part in cart.get_children():
		assert(part.mesh is ArrayMesh and part.mesh.get_surface_count() == 1)
		assert(part.material_override not in materials)
		materials.append(part.material_override)
	assert(materials.size() > 0 and materials.size() < 30)
	assert(field.baked_fades.sides.size() == 4)
	for side in field.baked_fades.sides:
		assert(side.fabric in materials and side.rim in materials and side.wires in materials)
		assert(side.fabric.shader.resource_path == "res://level/cart_side.gdshader")
		assert(side.rim.shader.resource_path == "res://level/cart_frame.gdshader")
		assert(side.fabric.get_shader_parameter("wire_shadow_strength") > 0.0)
	for entry in field._expected_layout():
		var value = field.get_node(entry[0]).get_indexed(entry[1])
		assert(is_equal_approx(value, entry[2]) if value is float else value.is_equal_approx(entry[2]))
	assert(field.get_node("Rim").get_child_count() > 4)
	assert(scene.find_children("*", "DirectionalLight3D").size() == 3)
	var store := scene.get_node("Supermarket")
	assert(store.baked)
	var instances := 0
	for batch in store.get_children():
		if batch is MultiMeshInstance3D:
			assert(batch.material_override is StandardMaterial3D)
			assert(batch.get_meta(&"stock").size() == batch.multimesh.instance_count * 16)
			instances += batch.multimesh.instance_count
	assert(instances > 100)
	for data in Fruit.CATALOG.fruits:
		var mesh: Mesh = data.mesh
		assert(mesh.has_meta(&"ghost_materials"))
		var prepared := Fruit.see_through_materials(mesh)
		var expected := Fruit.GhostMaterials.build(mesh)
		assert(prepared.size() == expected.size())
		for i in prepared.size():
			assert(prepared[i] is StandardMaterial3D)
			assert(prepared[i].transparency == BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS)
			assert(prepared[i].emission.is_equal_approx(expected[i].emission))
			assert(prepared[i].render_priority == i)
	root.add_child(scene)
	current_scene = scene
	assert(field.get_node("Cart") == cart)
	var help := scene.get_node("HelpScreen")
	assert(help._screen == null and scene.get_node("GameOver")._card == null)
	var recorder := scene.get_node("RecapRecorder") as RecapRecorder
	assert(recorder.gif_maker == null and recorder._view == null)
	help._button.pressed.emit()
	var screen: Control = help._screen
	assert(paused and screen.visible)
	help._close_button.pressed.emit()
	assert(not paused and not screen.visible)
	help._button.pressed.emit()
	assert(help._screen == screen)
	help._close_button.pressed.emit()
	print("PC pack checks passed for %d batches, %d store instances and %d fruit models" %
		[materials.size(), instances, Fruit.CATALOG.fruits.size()])
	quit()
