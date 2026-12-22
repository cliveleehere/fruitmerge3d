extends SceneTree
## Run against an exported index.pck with --main-pack and an absolute -s path.
## Instantiate offline so the desktop renderer doesn't run the Web scene.

func _initialize():
	assert(not DirAccess.dir_exists_absolute("res://fruit/high_poly"))
	for path in ["res://level/cart", "res://level/store", "res://cursor"]:
		for file in DirAccess.get_files_at(path):
			if file.get_extension() in ["gdshader", "gdshaderinc"]:
				assert(file in ["dashes.gdshaderinc", "store_room.gdshader", "store_floor.gdshader",
					"ceiling_lights.gdshaderinc", "shadow_profile.gdshaderinc"], "Unexpected desktop shader: " + file)
	for shader in ["solid", "ghost", "cart", "drop_shadow"]:
		assert(load("res://web/render/%s.gdshader" % shader) is Shader)
	assert(not FileAccess.file_exists("res://web/render/wire_mask.png"))
	var game := load("res://game/game.tscn") as PackedScene
	var state := game.get_state()
	for i in state.get_node_count():
		assert(state.get_node_type(i) != &"DirectionalLight3D")
	var scene := game.instantiate()
	assert(scene.get_node_or_null("AndroidWebProbe") == null)
	for file in DirAccess.get_files_at("res://addons/cartful_export"):
		assert(not file.begins_with("android_web_probe"))
	var line := scene.get_node("Cursor/MeshInstance3D") as MeshInstance3D
	var dashes := line.get_active_material(0) as ShaderMaterial
	assert(dashes.shader.resource_path == "res://web/render/cursor.gdshader")
	var field := scene.get_node("level-scene") as PlayField
	var parts := field.get_node("Cart").get_children()
	assert(parts.size() > 0 and parts.size() < 30)
	var materials := []
	for part in parts:
		assert(part.mesh is ArrayMesh and part.mesh.get_surface_count() == 1)
		materials.append(part.material_override)
	assert(field.baked_fades.sides.size() == 4)
	for side in field.baked_fades.sides:
		assert(side.fabric in materials and side.rim in materials and side.wires in materials)
		for metal in [side.rim, side.wires]:
			assert(metal.get_shader_parameter("roughness") < side.fabric.get_shader_parameter("roughness"))
			assert(metal.get_shader_parameter("specular") > side.fabric.get_shader_parameter("specular"))
		var mask: Texture2D = side.fabric.get_shader_parameter("wire_mask")
		assert(mask.get_image().has_mipmaps())
	assert(field.get_node("Rim").get_child_count() > 4)
	for entry in field._expected_layout():
		var value = field.get_node(entry[0]).get_indexed(entry[1])
		assert(is_equal_approx(value, entry[2]) if value is float else value.is_equal_approx(entry[2]))
	var products := 0
	var room_parts := {}
	var shelf_mask: Texture2D
	for child in scene.get_node("Supermarket").get_children():
		if child is MeshInstance3D and child.material_override is ShaderMaterial:
			var mat := child.material_override as ShaderMaterial
			if mat.shader.resource_path == "res://web/render/solid.gdshader":
				assert(child.layers == 1 << (RecapRecorder.SHELF_LAYER - 1))
				shelf_mask = mat.get_shader_parameter("wire_mask")
			elif mat.shader.resource_path == "res://level/store/store_floor.gdshader":
				room_parts.floor = mat
				assert(child.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR] != null)
			elif mat.shader.resource_path == "res://level/store/store_room.gdshader":
				room_parts[mat.get_shader_parameter("part")] = mat
		if child is MultiMeshInstance3D:
			assert(child.layers == 1 << (RecapRecorder.SHELF_LAYER - 1))
			var data: PackedFloat32Array = child.get_meta(&"stock")
			assert(data.size() == 16 * child.multimesh.instance_count)
			assert(child.multimesh.mesh is ArrayMesh)
			products += child.multimesh.instance_count
	assert(products > 100)
	assert(shelf_mask and shelf_mask.get_image().get_format() == Image.FORMAT_L8)
	assert(room_parts.has(0) and room_parts.has(1) and room_parts.has("floor"))
	for parameter in ["room_center", "room_half_size"]:
		assert(room_parts.floor.get_shader_parameter(parameter) == room_parts[1].get_shader_parameter(parameter))
	assert(room_parts.floor.get_shader_parameter("ceiling_y") > 0.0)
	assert(scene.get_node("Cursor").get_meta(&"shadow_volume") is ArrayMesh)
	assert(scene.get_node("Cursor").get_meta(&"shadow_material") is ShaderMaterial)
	assert(scene.get_node("Confetti").get_meta(&"particles").card is ArrayMesh)
	print("Baked cart batches: ", parts.size(), ", store instances: ", products)
	assert(scene.get_node("RecapRecorder").gif_maker == null)
	scene.free()
	var catalog = load("res://fruit/data/fruit_catalog.tres")
	assert(not catalog.fruits.is_empty())
	var total := 0
	for fruit in catalog.fruits:
		var triangles := 0
		for i in fruit.mesh.get_surface_count():
			var count: int = fruit.mesh.surface_get_array_index_len(i)
			triangles += (count if count else fruit.mesh.surface_get_array_len(i)) / 3
		print(fruit.fruit_name, " triangles: ", triangles)
		total += triangles
		var ghosts: Array = fruit.mesh.get_meta(&"ghost_materials")
		assert(ghosts.size() == fruit.mesh.get_surface_count())
		for surface in fruit.mesh.get_surface_count():
			var material = fruit.mesh.surface_get_material(surface)
			assert(material is ShaderMaterial)
			if surface == 0 or (fruit.fruit_name == "peach" and surface == 1):
				assert(material.shader.resource_path == "res://web/render/skin.gdshader")
				assert(ghosts[surface].shader.resource_path == "res://web/render/skin_ghost.gdshader")
				var skin: Texture2D = material.get_shader_parameter("skin")
				# Desktop can load the skin even when the mobile variant is missing.
				var remap := ConfigFile.new()
				assert(remap.load(skin.resource_path + ".import") == OK)
				for format in ["etc2", "s3tc"]:
					var path: String = remap.get_value("remap", "path." + format, "")
					assert(FileAccess.file_exists(path), skin.resource_path + " missing " + format)
				assert(skin.get_width() >= 256 and skin.get_image().has_mipmaps())
				assert(ghosts[surface].get_shader_parameter("skin") == skin)
				if surface == 1:
					assert(skin == fruit.mesh.surface_get_material(0).get_shader_parameter("skin"))
				continue
			assert(material.shader.resource_path == "res://web/render/solid.gdshader")
			assert(ghosts[surface].shader.resource_path == "res://web/render/ghost.gdshader")
			assert(ghosts[surface].get_shader_parameter("gloss") == material.get_shader_parameter("gloss"))
	assert(total == 23000)
	print("Web pack checks passed for %d fruit models" % catalog.fruits.size())
	quit()
