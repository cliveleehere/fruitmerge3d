extends RefCounted
## Trace the Cartful print onto the high-resolution fruit surface.
const RADIUS := 0.043
const ART := "res://fruit/cartful_sticker.png"

static func add(mesh: ArrayMesh, key: String, skin: Callable, anchor: Vector2):
	var data: FruitData = load("res://fruit/%s.tres" % key)
	var radius := RADIUS / Fruit.diameter_for(data)
	var center: Vector3 = skin.call(anchor.x, anchor.y)
	var u: Vector3 = (skin.call(anchor.x, anchor.y + 0.006) - skin.call(anchor.x, anchor.y - 0.006)) / 0.012
	var v: Vector3 = (skin.call(anchor.x + 0.006, anchor.y) - skin.call(anchor.x - 0.006, anchor.y)) / 0.012
	var normal := u.cross(v).normalized()
	var right := (Fruit.drop_basis_for(data).inverse() * Vector3.UP).cross(normal).normalized()
	var down := right.cross(normal)
	var lift := 0.0048 if key == "pineapple" else 0.0025
	var image := (load(ART) as Texture2D).get_image()
	if image.is_compressed():
		image.decompress()
	var points := _outline(image)
	var vertices := PackedVector3Array()
	for p in points:
		# Iterate in the tangent plane to keep a round, fixed-size print on curved skin.
		var target := center + (right * p.x + down * p.y) * radius
		var angles := anchor
		var pos := center
		for step in 4:
			var delta := target - pos
			angles.x += delta.dot(v) / v.length_squared()
			angles.y += delta.dot(u) / u.length_squared()
			pos = skin.call(angles.x, angles.y)
		vertices.append(pos + normal * lift)

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var triangles := Geometry2D.triangulate_delaunay(points)
	for i in range(0, triangles.size(), 3):
		var a := triangles[i]
		var b := triangles[i + 1]
		var c := triangles[i + 2]
		var mid := (points[a] + points[b] + points[c]) / 3.0
		var pixel := Vector2i((mid + Vector2.ONE) * 0.5 * Vector2(image.get_size()))
		st.set_color(image.get_pixelv(pixel))
		var order := [a,b,c] if (points[b]-points[a]).cross(points[c]-points[a]) > 0 else [a,c,b]
		for j in order:
			st.set_normal((normal + 1.8 * (vertices[j] - center)).normalized())
			st.add_vertex(vertices[j])
	st.index()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.68
	st.set_material(mat)
	st.commit(mesh)
	mesh.surface_set_name(mesh.get_surface_count() - 1, "Cartful")

static func _outline(image: Image) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in 40:
		var dir := Vector2.from_angle(TAU * i / 40)
		points.append(dir)
		points.append(dir * 0.92)
	# Trace both edges of the yellow basket, the wheels and leaf.
	var size := image.get_size()
	var mask := BitMap.new()
	mask.create(size)
	var inverse := BitMap.new()
	inverse.create(size)
	for y in size.y:
		for x in size.x:
			var color := image.get_pixel(x, y)
			var yellow := color.r > 0.6 and color.b < 0.4
			mask.set_bit(x, y, yellow)
			inverse.set_bit(x, y, not yellow)
	# BitMap only traces outer boundaries. Invert it to include the basket opening.
	var rect := Rect2i(Vector2i.ZERO, size)
	for bitmap in [mask, inverse]:
		for polygon in bitmap.opaque_to_polygons(rect, 2.5):
			if polygon.has(Vector2.ZERO):
				continue
			for i in polygon.size():
				var a: Vector2 = polygon[i]
				var b: Vector2 = polygon[i-1]
				var steps := ceili(a.distance_to(b) / 24.0)
				for j in steps:
					points.append(a.lerp(b, float(j) / steps) * 2.0 / Vector2(size) - Vector2.ONE)
	points.append(Vector2.ZERO)
	return points
