extends SceneTree
## Shelf-only meshes. Run after regenerating the full models:
## Godot_console.exe --headless --path . -s res://fruit/models/make_lowpoly.gd
## Sample the original latitude rings directly to keep the silhouette and
## smooth normals. All details share one vertex-colored surface per fruit.

const RINGS := 6
const GREEN := Color(0.29, 0.58, 0.10)
const BROWN := Color(0.40, 0.23, 0.12)

func _initialize():
	for data: FruitData in Fruit.CATALOG.fruits:
		var key := data.fruit_name
		var mesh := _build(data)
		var path := "res://fruit/models/%s_lowpoly.tres" % key
		var error := ResourceSaver.save(mesh, path)
		if error != OK:
			push_error("Could not save %s: %s" % [path, error_string(error)])
			quit(1)
			return
		print(key, ": ", mesh.surface_get_array_index_len(0) / 3, " triangles")
	quit()

func _build(data: FruitData) -> ArrayMesh:
	var key := data.fruit_name
	var model := data.mesh
	var source := model.surface_get_arrays(0)
	var positions: PackedVector3Array = source[Mesh.ARRAY_VERTEX]
	var colors: PackedColorArray = source[Mesh.ARRAY_COLOR]
	var normals: PackedVector3Array = source[Mesh.ARRAY_NORMAL]
	var generator: Script = load("res://fruit/models/make_%s.gd" % key)
	var constants := generator.get_script_constant_map()
	var rows: int = constants.RINGS
	var cols: int = constants.SEGMENTS
	assert(positions.size() == 2 + (rows - 1) * cols)
	var segments := 16 if key == "watermelon" else 10
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Each pole is a single vertex. Reuse the source winding at the seam.
	for j in RINGS + 1:
		var row := roundi(float(rows * j) / RINGS)
		var pole := j == 0 or j == RINGS
		for i in (1 if pole else segments):
			var col := roundi(float(cols * i) / segments)
			var index := 1 + (row - 1) * cols + col
			if pole:
				index = 0 if j == 0 else positions.size() - 1
			var color := colors[index]
			var normal := normals[index]
			# Narrow markings alias at this resolution. Use broad alternating bands.
			if key == "watermelon" and not pole:
				color = constants.LIGHT if i % 2 == 0 else constants.DARK
			if key == "pineapple":
				color = constants.GOLD.darkened(0.23 * ((i + j) % 2))
				normal = (positions[index] - (positions[0] + positions[-1]) * 0.5).normalized()
			st.set_color(color)
			st.set_normal(normal)
			st.add_vertex(positions[index])
	var bottom := 1 + (RINGS - 1) * segments
	for i in segments:
		var n := (i + 1) % segments
		for j in RINGS - 1:
			var a := 1 + j * segments + i
			var b := 1 + j * segments + n
			if j == 0:
				_indices(st, 0, a, b)
			if j == RINGS - 2:
				_indices(st, a, bottom, b)
			else:
				_indices(st, a, a + segments, b)
				_indices(st, b, a + segments, b + segments)

	# Expand indexed body before appending the small, flat-colored details.
	st.deindex()
	_details(st, key, positions[0])
	var last := model.get_surface_count() - 1
	if model.surface_get_name(last) == "Cartful":
		_badge(st, model.surface_get_arrays(last))
	st.index()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.7
	st.set_material(mat)
	var mesh := st.commit()
	if key == "peach":
		# Rest on a cheek. Bake the turn so shelf sizing and bottom alignment
		# use the actual contact point even after the random turn about Y.
		var tilted := SurfaceTool.new()
		tilted.begin(Mesh.PRIMITIVE_TRIANGLES)
		tilted.append_from(mesh, 0, Transform3D(Basis(Vector3.BACK, deg_to_rad(-76)), Vector3.ZERO))
		tilted.set_material(mat)
		return tilted.commit()
	return mesh

func _indices(st: SurfaceTool, a: int, b: int, c: int):
	st.add_index(a)
	st.add_index(b)
	st.add_index(c)

func _triangle(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, color: Color, two_sided := false):
	var normal := (c - a).cross(b - a).normalized()
	st.set_color(color)
	st.set_normal(normal)
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)
	if two_sided:
		st.set_normal(-normal)
		st.add_vertex(c)
		st.add_vertex(b)
		st.add_vertex(a)

func _details(st: SurfaceTool, key: String, top: Vector3):
	if key in ["apple", "peach"]:
		var tip := top + Vector3(0.06, 0.20 if key == "apple" else 0.09, 0)
		for i in 4:
			var a := Vector3.RIGHT.rotated(Vector3.UP, i * PI / 2) * 0.047
			var b := a.rotated(Vector3.UP, PI / 2)
			_triangle(st, top + a, tip, top + b, BROWN)
		if key == "peach":
			var mid := top + Vector3(-0.16, 0.10, 0.12)
			var end := top + Vector3(-0.28, 0.04, 0.22)
			var side := Vector3(0.065, 0, 0.085)
			_triangle(st, tip, mid + side, mid - side, GREEN, true)
			_triangle(st, end, mid - side, mid + side, GREEN, true)
	if key == "strawberry":
		for i in 6:
			var dir := Vector3.RIGHT.rotated(Vector3.UP, i * TAU / 6)
			var side := dir.cross(Vector3.UP) * 0.09
			var base := top + Vector3.UP * 0.065
			_triangle(st, base - side, base + side, top + dir * 0.34, GREEN, true)
	if key == "pineapple":
		for i in 9:
			var dir := Vector3.UP.rotated(Vector3.RIGHT, i * TAU / 9)
			var side := dir.cross(Vector3.RIGHT) * 0.105
			var base := top - Vector3.RIGHT * 0.09 + dir * 0.08
			var tip := top + Vector3.RIGHT * (0.42 - 0.09 * (i % 3)) + dir * (0.10 + 0.12 * (i % 3))
			_triangle(st, base - side, base + side, tip, GREEN.darkened(0.13 * (i % 3)), true)
	if key == "dragonfruit":
		for i in 18:
			var phi := lerpf(0.4, 2.6, i / 17.0)
			var dir := Vector3.UP.rotated(Vector3.RIGHT, i * 2.39996)
			var side := dir.cross(Vector3.RIGHT) * 0.115
			var base := Vector3.RIGHT * 0.55 * cos(phi) + dir * 0.42 * sin(phi)
			var tip := Vector3.RIGHT * 0.68 * cos(phi - 0.34) + dir * 0.54 * sin(phi - 0.34)
			_triangle(st, base - side, base + side, tip, Color(0.65, 0.85, 0.14), true)

## The shelf print is only a few pixels wide. Keep its position, size and
## two main colors with a single fan instead of the detailed cart outline.
func _badge(st: SurfaceTool, arrays: Array):
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var box := AABB(vertices[0], Vector3.ZERO)
	for p in vertices:
		box = box.expand(p)
	var center := box.get_center()
	var normal := Vector3.ZERO
	for n in arrays[Mesh.ARRAY_NORMAL]:
		normal += n
	normal = normal.normalized()
	var radius := box.get_longest_axis_size() * 0.5
	var u := normal.cross(Vector3.UP).normalized() * radius
	center += normal * 0.008
	for i in 8:
		var a := u.rotated(normal, -TAU * i / 8)
		var b := u.rotated(normal, -TAU * (i + 1) / 8)
		_triangle(st, center, center + a, center + b, Color("ffda38") if i == 1 or i == 2 else Color("064b37"))
