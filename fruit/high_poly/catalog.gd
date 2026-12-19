extends RefCounted
## Offline meshes for make_icons.gd and make_splash.gd only. Builders return
## fresh meshes without writing to fruit/models or mutating the live catalog.
static func build() -> Dictionary:
	var meshes := {}
	var textures: Array[NoiseTexture2D] = []
	for data: FruitData in Fruit.CATALOG.fruits:
		var key := data.fruit_name
		var builder: Script = load("res://fruit/high_poly/%s.gd" % key)
		var mesh: ArrayMesh = builder.new().build()
		meshes[key] = mesh
		for i in mesh.get_surface_count():
			var material := mesh.surface_get_material(i) as StandardMaterial3D
			if material and material.normal_texture is NoiseTexture2D:
				textures.append(material.normal_texture)
	# Procedural peel and shell maps finish on worker threads. Capture only
	# after they are available, regardless of the render machine's speed.
	for texture in textures:
		if texture.get_image() == null:
			await texture.changed
	return meshes
