extends SceneTree
## Run headless after changing the three non-circular drop silhouettes.
## Each row stores the outer radius in model units at successive angles.
const SAMPLES := 256
const FRUITS := ["lemon", "peach", "dragonfruit"]

func _initialize():
	var image := Image.create(SAMPLES, FRUITS.size(), false, Image.FORMAT_L8)
	for row in FRUITS.size():
		var data: FruitData = load("res://fruit/%s.tres" % FRUITS[row])
		var pose := Fruit.drop_basis_for(data)
		var profile := PackedFloat32Array()
		profile.resize(SAMPLES)
		for s in data.mesh.get_surface_count():
			# Include dragonfruit bracts, omit stickers and small stem details.
			if data.mesh.surface_get_name(s) == "Cartful" or (row != 2 and s > 0):
				continue
			var arrays := data.mesh.surface_get_arrays(s)
			var points := PackedVector2Array()
			for vertex: Vector3 in arrays[Mesh.ARRAY_VERTEX]:
				var p := pose * vertex
				points.append(Vector2(p.x, p.z))
			var indices = arrays[Mesh.ARRAY_INDEX]
			if indices == null:
				indices = range(points.size())
			for i in range(0, indices.size(), 3):
				for j in 3:
					_edge(profile, points[indices[i+j]], points[indices[i+(j+1)%3]])
		print(FRUITS[row], " radii ", Array(profile).min(), " to ", Array(profile).max())
		assert(Array(profile).min() > 0.0 and Array(profile).max() < 1.0)
		for i in SAMPLES:
			var r := profile[i]
			image.set_pixel(i, row, Color(r,r,r))
	var result := ResourceSaver.save(ImageTexture.create_from_image(image), "res://cursor/shadow_profiles.tres")
	quit(result)

## Intersect only rays within this edge's angular span.
func _edge(profile: PackedFloat32Array, a: Vector2, b: Vector2):
	var start := a.angle() * SAMPLES / TAU
	var end := start + a.angle_to(b) * SAMPLES / TAU
	for i in range(ceili(minf(start,end)), floori(maxf(start,end))+1):
		var ray := Vector2.from_angle(TAU * i / SAMPLES)
		var divisor := ray.cross(b-a)
		if absf(divisor) > 0.000001:
			var k := posmod(i, SAMPLES)
			profile[k] = maxf(profile[k], a.cross(b) / divisor)
