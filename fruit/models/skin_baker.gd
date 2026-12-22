extends RefCounted
## Offline only. Use the same angular coordinates for skin shading, printing
## and geometry, so the texture resolution is independent of the silhouette.
const PRINT_RADIUS := 0.043
const ART := "res://fruit/skins/cartful_sticker.png"

static func texture(key: String, paint: Callable, point: Callable, anchor: Vector2, width: int) -> Image:
	var image := Image.create(width, width / 2, false, Image.FORMAT_RGB8)
	var pores := RandomNumberGenerator.new()
	pores.seed = 17
	for y in image.get_height():
		var phi := PI * (y + 0.5) / image.get_height()
		for x in width:
			var theta := TAU * (x + 0.5) / width
			var color: Color = paint.call(phi, theta)
			if key == "orange" or key == "lemon":
				color = color.darkened(0.13 * pow(pores.randf(), 5.0))
			image.set_pixel(x, y, color)
	if anchor != Vector2.ZERO:
		_stamp(image, key, point, anchor)
	return image

static func _stamp(image: Image, key: String, point: Callable, anchor: Vector2):
	var data: FruitData = load("res://fruit/data/%s.tres" % key)
	var radius := PRINT_RADIUS / Fruit.diameter_for(data)
	var center: Vector3 = point.call(anchor.x, anchor.y)
	var u: Vector3 = point.call(anchor.x, anchor.y + 0.006) - point.call(anchor.x, anchor.y - 0.006)
	var v: Vector3 = point.call(anchor.x + 0.006, anchor.y) - point.call(anchor.x - 0.006, anchor.y)
	var normal := u.cross(v).normalized()
	var right := (Fruit.drop_basis_for(data).inverse() * Vector3.UP).cross(normal).normalized()
	var down := right.cross(normal)
	var art := (load(ART) as Texture2D).get_image()
	if art.is_compressed():
		art.decompress()
	var size := Vector2(image.get_size())
	var mid := Vector2(anchor.y / TAU, anchor.x / PI) * size
	var extent := ceili(radius * size.x * 0.85) + 2
	for y in range(maxi(0, mid.y - extent), mini(size.y, mid.y + extent)):
		for x in range(mid.x - extent, mid.x + extent):
			var base := image.get_pixel(posmod(x, size.x), y)
			var sum := Color(0, 0, 0, 0)
			for j in 3:
				for i in 3:
					var uv := (Vector2(x,y) + Vector2(i + 0.5, j + 0.5) / 3.0) / size
					var delta: Vector3 = point.call(PI * uv.y, TAU * uv.x) - center
					var xy := Vector2(delta.dot(right), delta.dot(down)) / radius
					var sample := base
					if xy.length_squared() < 1.0 and delta.length() < radius * 1.5:
						var pixel := Vector2i((xy + Vector2.ONE) * 0.5 * Vector2(art.get_size()))
						sample = base.blend(art.get_pixelv(pixel))
					sum += sample
			image.set_pixel(posmod(x, size.x), y, sum / 9.0)

static func body(key: String, image: Image, point: Callable, rings: int, segments: int, roughness: float,
		normal_map: Texture2D = null, region := Rect2(0, 0, 1, 1)) -> ArrayMesh:
	var path := "res://fruit/skins/%s.png" % key
	var err := image.save_png(path)
	if err != OK:
		push_error("Could not bake " + path)
		return null
	# The PNG is imported after the generator runs. Keep a path reference in
	# the mesh instead of serializing a second copy of the pixels.
	var skin := ImageTexture.create_from_image(image)
	skin.take_over_path(path)
	var mat := StandardMaterial3D.new()
	mat.roughness = roughness
	mat.albedo_texture = skin
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stride := segments + 1
	var axis := (Vector3(point.call(0.0, 0.0)) - Vector3(point.call(PI, 0.0))).normalized()
	for j in rings + 1:
		var phi := PI * j / rings
		for i in stride:
			var theta := TAU * i / segments
			var pos: Vector3 = point.call(phi, theta)
			var n := axis if j == 0 else -axis
			if j > 0 and j < rings:
				var du: Vector3 = point.call(phi, theta + 0.001) - point.call(phi, theta - 0.001)
				var dv: Vector3 = point.call(phi + 0.001, theta) - point.call(phi - 0.001, theta)
				n = du.cross(dv).normalized()
			st.set_normal(n)
			st.set_uv(region.position + region.size * Vector2(float(i) / segments, float(j) / rings))
			st.add_vertex(pos)
	for j in rings:
		for i in segments:
			var k := j * stride + i
			if j > 0:
				for idx in [k, k + stride, k + 1]:
					st.add_index(idx)
			if j < rings - 1:
				for idx in [k + 1, k + stride, k + stride + 1]:
					st.add_index(idx)
	if normal_map:
		st.generate_tangents()
		mat.normal_enabled = true
		mat.normal_texture = normal_map
	st.set_material(mat)
	return st.commit()
