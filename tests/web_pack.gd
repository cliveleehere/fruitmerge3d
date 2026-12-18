extends SceneTree
## Run against an exported index.pck with --main-pack and an absolute -s path.
## Inspect packed resources without instantiating the Web scene on desktop.

func _initialize():
	for path in ["res://level", "res://cursor"]:
		for file in DirAccess.get_files_at(path):
			if file.get_extension() in ["gdshader", "gdshaderinc"]:
				assert(file == "cursor.gdshader", "Unexpected desktop shader: " + file)
	for shader in ["solid", "ghost", "cart", "store", "drop_shadow"]:
		assert(load("res://web/render/%s.gdshader" % shader) is Shader)
	var mask := Image.load_from_file("res://web/render/wire_mask.png")
	assert(not mask.is_empty())
	var game := load("res://game.tscn") as PackedScene
	var state := game.get_state()
	for i in state.get_node_count():
		assert(state.get_node_type(i) != &"DirectionalLight3D")
	var catalog = load("res://fruit/fruit_catalog.tres")
	assert(not catalog.fruits.is_empty())
	for fruit in catalog.fruits:
		for surface in fruit.mesh.get_surface_count():
			var material = fruit.mesh.surface_get_material(surface)
			assert(material is ShaderMaterial)
			assert(material.shader.resource_path == "res://web/render/solid.gdshader")
	print("Web pack checks passed for %d fruit models" % catalog.fruits.size())
	quit()
