@tool
extends RefCounted
## Bake the fixture faces into one opaque mesh. Each shelf gets a small strip
## of the atlas for its product footprints. All bays share the back and side maps.
const WIDTH := 128
const STRIP := 32
const PANELS := 128

var mesh := SurfaceTool.new()
var atlas: Image
var box := BoxMesh.new().get_mesh_arrays()
var unit: Vector3
var board: float
var levels: Array
var strip := PANELS

func _init(size: Vector3, thickness: float, heights: Array, bays: int):
	unit = size
	unit.x -= thickness
	board = thickness
	levels = heights
	mesh.begin(Mesh.PRIMITIVE_TRIANGLES)
	atlas = Image.create(WIDTH, PANELS + bays * levels.size() * STRIP, false, Image.FORMAT_RGB8)
	atlas.fill(Color.WHITE)
	# Split the panel area between the rear wall and the inner divider faces.
	for y in PANELS:
		var height := unit.y * y / (PANELS - 1)
		var shade := 0.0
		for level: float in levels:
			var above := height - level
			if above >= 0.0:
				shade += 0.28 * _falloff(above, 0.16)
			elif above <= -board:
				shade += 0.40 * _falloff(-above - board, 0.38)
		for x in WIDTH:
			var side := x >= 96
			var u := (x - 96) / 31.0 if side else x / 95.0
			var edge := maxf(0.0, u * unit.z - board) if side else minf(u, 1.0 - u) * unit.x
			var amount := shade + 0.27 * _falloff(edge, 0.16)
			if side:
				amount *= 1.0 - smoothstep(0.55, 1.0, u)
			atlas.set_pixel(x, y, Color.WHITE.darkened(minf(amount, 0.55)))

func _falloff(distance: float, reach: float) -> float:
	return pow(1.0 - clampf(distance / reach, 0.0, 1.0), 2.0)

func panel(frame: Transform3D, center: Vector3, size: Vector3, color: Color):
	_box(frame, center, size, color, false)

func shelf(frame: Transform3D, center: Vector3, size: Vector3, color: Color):
	_box(frame, center, size, color, true)
	for y in STRIP:
		var depth := y * unit.z / (STRIP - 1)
		var rear := _falloff(depth - board, 0.34)
		for x in WIDTH:
			var edge := minf(x, WIDTH - 1 - x) * unit.x / (WIDTH - 1)
			var shade := 0.36 * rear + 0.25 * _falloff(edge - board, 0.17)
			atlas.set_pixel(x, strip + y, Color.WHITE.darkened(shade))
	strip += STRIP

## Called while placing the stock on the most recently added shelf.
func contact(base: Vector3, size: Vector3):
	var scale := Vector2((WIDTH - 1) / unit.x, (STRIP - 1) / unit.z)
	var center := Vector2(base.x + unit.x * 0.5, base.z + unit.z * 0.5 - 0.016) * scale
	var radius := (Vector2(size.x, size.z) * 0.65 + Vector2.ONE * 0.025) * scale
	var bounds := Rect2i((center - radius).floor(), (radius * 2).ceil() + Vector2.ONE)
	bounds = bounds.intersection(Rect2i(0, 0, WIDTH, STRIP))
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var d := ((Vector2(x,y) - center) / radius).length_squared()
			var shade := 0.58 * pow(maxf(0.0, 1.0 - d), 2.0)
			var row := strip - STRIP + y
			atlas.set_pixel(x, row, atlas.get_pixel(x, row).darkened(shade))

func _box(frame: Transform3D, center: Vector3, size: Vector3, color: Color, horizontal: bool):
	for index in box[Mesh.ARRAY_INDEX]:
		var n: Vector3 = box[Mesh.ARRAY_NORMAL][index]
		var p: Vector3 = box[Mesh.ARRAY_VERTEX][index]
		var pixel := Vector2(127, 127) # unshaded outside faces
		var tint := color
		if horizontal:
			if n.y > 0:
				pixel = Vector2((p.x + 0.5) * (WIDTH - 1), strip + (p.z + 0.5) * (STRIP - 1))
			elif n.y < 0:
				tint = color.darkened(0.27)
		elif center.x == 0 and n.z > 0:
			pixel = Vector2((p.x + 0.5) * 95, (p.y + 0.5) * (PANELS - 1))
		elif center.x * n.x < 0:
			pixel = Vector2(96 + (p.z + 0.5) * 31, (p.y + 0.5) * (PANELS - 1))
		mesh.set_uv((pixel + Vector2.ONE * 0.5) / Vector2(atlas.get_size()))
		mesh.set_normal(frame.basis * n)
		mesh.set_color(tint)
		mesh.add_vertex(frame * (center + size * p))

func finish() -> ArrayMesh:
	mesh.index()
	return mesh.commit()

## A sparse grid concentrates floor vertices near the four shelf footprints.
## The tile shader interpolates the baked attenuation over the reflections.
static func floor_mesh(half_size: float, inner: float, length: float, depth: float) -> ArrayMesh:
	var axis: Array[float] = [0.0, half_size]
	# Only subdivide outside the footprint. The long flat regions need no cuts.
	for edge in [length * 0.5, inner, inner + depth]:
		for offset in [0.0, 0.09, 0.22, 0.42]:
			var v: float = edge - offset if edge == inner else edge + offset
			if v > 0 and v < half_size and not axis.has(v):
				axis.append(v)
	for v in axis.duplicate():
		if v > 0:
			axis.append(-v)
	axis.sort()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stride := axis.size()
	for z in axis:
		for x in axis:
			var p := Vector2(absf(x), absf(z))
			var center := Vector2(0, inner + depth * 0.5)
			var extent := Vector2(length, depth) * 0.5
			var a := ((p - center).abs() - extent).max(Vector2.ZERO)
			var b := ((Vector2(p.y,p.x) - center).abs() - extent).max(Vector2.ZERO)
			var shade := 0.42 * pow(1.0 - minf(1.0, minf(a.length(), b.length()) / 0.42), 2.0)
			st.set_color(Color.WHITE.darkened(shade))
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(x, 0, z))
	for y in stride - 1:
		for x in stride - 1:
			var k := y * stride + x
			for i in [k, k + 1, k + stride, k + 1, k + stride + 1, k + stride]:
				st.add_index(i)
	return st.commit()
