extends RefCounted
const PRINT_ANCHOR := Vector2(1.20, 0.92)
const RINGS := 25
const SEGMENTS := 40
const HALF_HEIGHT := 0.47
const CREASE_DEPTH := 0.105
const CREASE_WIDTH := 0.39
const CHEEK := 0.025
const STEM_ANGLE := 0.3
const STEM_DEPTH := 0.06
const TIP := 0.075
const LEAF_LENGTH := 0.44
const LEAF_WIDTH := 0.115

const GOLD := Color(0.98, 0.72, 0.34)
const GOLD_PALE := Color(0.99, 0.82, 0.50)
const BLUSH := Color(0.88, 0.30, 0.22)
const BLUSH_DEEP := Color(0.68, 0.13, 0.16)
const STEM_COLOR := Color(0.40, 0.28, 0.16)
const LEAF_COLOR := Color(0.105, 0.60, 0.035)

const BLUSH_DIR := Vector3(0.6, 0.35, 0.72)

var _noise := FastNoiseLite.new()

var uv := {}
var contrast := 1.0
func build(amount := 1.0) -> ArrayMesh:
	contrast = amount
	var mesh := body(_body_point, RINGS, SEGMENTS)
	_add_stem_and_leaf(mesh)
	return mesh

func body(point: Callable, rings: int, segments: int) -> ArrayMesh:
	var mat := preload("res://fruit/models/peach.tres").surface_get_material(0)
	var normal_map: Texture2D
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
			st.set_uv(Vector2(float(i) / segments, float(j) / rings))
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

func _from_crease(theta: float) -> float:
	return wrapf(theta, -PI, PI)

func _body_point(phi: float, theta: float) -> Vector3:
	var radius := 0.5 * sin(phi)
	var y := HALF_HEIGHT * cos(phi)
	var d := _from_crease(theta)
	var along := sin(phi)
	radius *= 1.0 - CREASE_DEPTH / 0.5 * exp(-pow(d / (CREASE_WIDTH * 0.5), 2.0)) * along
	# Cheeks: each half bulges at its own center, so the groove sits between them.
	radius *= 1.0 + CHEEK / 0.5 * pow(sin(d), 2.0) * along
	if phi < STEM_ANGLE:
		y -= STEM_DEPTH * smoothstep(0.0, 1.0, 1.0 - phi / STEM_ANGLE)
	y -= TIP * exp(-pow((PI - phi) / 0.38, 1.42))
	radius *= 1.0 + 0.012 * sin(3.0 * theta + 2.0 * phi + 1.0) + 0.008 * sin(5.0 * theta - phi)
	return Vector3(radius * cos(theta), y, radius * sin(theta))

func _body_color(phi: float, theta: float) -> Color:
	var dir := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
	var sun := dir.dot(BLUSH_DIR.normalized())
	# Sampled in 3D so the blush's edge has no seam or pattern around the stem.
	var mottle := 0.35 * _noise.get_noise_3dv(dir * 2.5) + 0.12 * _noise.get_noise_3dv(dir * 7.0 + Vector3(9, 0, 0))
	var blush := smoothstep(-0.05, 0.6, sun + mottle)
	var color := GOLD.lerp(BLUSH, blush)
	color = color.lerp(BLUSH_DEEP, smoothstep(0.6, 1.05, sun + mottle * 0.7) * 0.7)
	return color.lerp(GOLD_PALE, 0.45 * smoothstep(0.0, 1.0, 1.0 - phi / (STEM_ANGLE * 1.6)))

## Godot's front faces are clockwise from outside.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3):
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var swap := b
		b = c
		c = swap
	for point in [a,b,c]:
		st.set_uv(uv.get(point,Vector2(0.5,0.95)))
		st.add_vertex(point)

func _surface_y(r: float, theta: float) -> float:
	var lo := 0.0
	var hi := PI * 0.5
	for i in 24:
		var mid := (lo + hi) * 0.5
		var p := _body_point(mid, theta)
		if Vector2(p.x, p.z).length() < r:
			lo = mid
		else:
			hi = mid
	return _body_point(lo, theta).y

func _add_stem_and_leaf(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(STEM_COLOR)
	var base_y := _surface_y(0.0, 0.0) - 0.005
	var segs := 8
	var radius := 0.028
	var height := 0.07
	var lean := Vector3(-0.012, 0, 0.008)
	var hi := Vector3(0, base_y + height, 0) + lean
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p0 := Vector3(cos(a0), 0, sin(a0)) * radius
		var p1 := Vector3(cos(a1), 0, sin(a1)) * radius
		var lo := Vector3(0, base_y, 0)
		var out := (p0 + p1).normalized()
		_tri(st, lo + p0, hi + p0 * 0.8, lo + p1, out)
		_tri(st, lo + p1, hi + p0 * 0.8, hi + p1 * 0.8, out)
		_tri(st, hi, hi + p0 * 0.8, hi + p1 * 0.8, Vector3.UP)

	for small in [false,true]:
		st.set_color(Color.WHITE)
		var theta := 4.48 if small else 2.4
		var dir := Vector3(cos(theta), 0, sin(theta))
		var side := Vector3(-sin(theta), 0, cos(theta))
		var steps := 5 if small else 7
		var rows := []
		for s in steps + 1:
			var t := float(s) / steps
			var r := 0.03 + (0.255 if small else LEAF_LENGTH) * t
			var skin := _surface_y(r, theta) + 0.015
			var y := lerpf(hi.y - 0.02, skin, smoothstep(0.0, 0.35, t)) + (0.042 if small else 0.135) * pow(t, 3.0) + (0.038 if small else 0.028) * sin(PI * t)
			var center := dir * r + side * 0.03 * sin(PI * t) + Vector3(0, y, 0)
			var half_width := (0.077 if small else LEAF_WIDTH) * sin(PI * pow(t, 0.7)) * (1.0 - 0.2 * t)
			if s == 0 or s == steps:
				rows.append([center,center,center])
				continue
			rows.append([center - side * half_width + Vector3(0, 0.012, 0), center,
				center + side * half_width + Vector3(0, 0.012, 0)])
		for j in steps+1:
			var t := float(j)/steps
			var w := sin(PI*pow(t,0.7))*(1.0-0.2*t)
			for k in 3:
				uv[rows[j][k]] = Vector2(0.5+0.46*(k-1)*w,0.025+0.4*t+(0.45 if small else 0.0))
		for s in steps:
			var a: Array = rows[s]
			var b: Array = rows[s + 1]
			for edge in [[0, 1], [1, 2]]:
				if s > 0:
					_tri(st, a[edge[0]], b[edge[0]], a[edge[1]], Vector3.UP)
				if s < steps - 1:
					_tri(st, a[edge[1]], b[edge[0]], b[edge[1]], Vector3.UP)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = leaf_texture()
	mat.roughness = 0.7
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # Thin leaf: visible from both sides.
	st.set_material(mat)
	st.commit(mesh)





func leaf_texture():
	var img := Image.create(128,512,false,Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	var noise := FastNoiseLite.new()
	noise.frequency = 0.12
	for y in 460:
		var small := y >= 230
		var t := clampf(((y+0.5)/512.0-0.025-(0.45 if small else 0.0))/0.4,0,1)
		for x in 128:
			var u := absf(x-63.5)/59.0
			var speck := noise.get_noise_2d(x,y)
			var vein := 1.0-smoothstep(0.012,0.066-0.03*t,u)
			var spacing := 0.34 if small else 0.245
			var branch := (t-u*(0.21+0.08*u)+(0.025 if x<64 else 0.0)-0.18)/spacing
			var d := absf(branch-clampf(roundf(branch),0,1 if small else 2))*spacing
			var ribs := (1.0-smoothstep(0.004,0.029,d))*(1-u)*smoothstep(0.03,0.1,u)
			var c := Color(0.23,0.69,0.04) if small else LEAF_COLOR
			c = c.lerp(Color("91ce26"),contrast*(0.36*t+0.10*speck))
			c = c.darkened(contrast*(0.21*u+0.045*sin(TAU*branch)))
			c = c.lerp(Color("d5ea62"),clampf(contrast*(0.65*vein+0.41*ribs)*(1.0-t*0.4),0,1))
			img.set_pixel(x,y,c)
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

