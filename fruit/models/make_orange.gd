extends SceneTree
## Run headless with -s res://fruit/models/make_orange.gd, then --import.
const Baker = preload("res://fruit/models/skin_baker.gd")
const OUT := "res://fruit/models/orange.tres"

const PRINT_ANCHOR := Vector2(1.04, 1.75)
const RINGS := 21
const SEGMENTS := 29
const HALF_HEIGHT := 0.475
const STEM_ANGLE := 0.22
const STEM_DEPTH := 0.025
const NAVEL_ANGLE := 0.27
const NAVEL_DEPTH := 0.043

const PEEL := Color(1.0, 0.46, 0.015)
const PEEL_DEEP := Color(0.88, 0.27, 0.01)
const PEEL_LIGHT := Color(1.0, 0.76, 0.18)
const NAVEL_COLOR := Color(0.62, 0.22, 0.03)
const BUTTON_COLOR := Color(0.38, 0.50, 0.16)
const STEM_COLOR := Color(0.45, 0.42, 0.20)

func _init():
	var image := Baker.texture("orange", _body_color, _body_point, PRINT_ANCHOR, 512)
	var mesh := Baker.body("orange", image, _body_point, RINGS, SEGMENTS, 0.52)
	if mesh == null:
		quit(1)
		return
	_add_button(mesh)
	var err := ResourceSaver.save(mesh, OUT)
	print(OUT, ": ", error_string(err))
	quit(err)

func _body_point(phi: float, theta: float) -> Vector3:
	var radius := 0.5 * sin(phi)
	var y := HALF_HEIGHT * cos(phi)
	if phi < STEM_ANGLE:
		y -= STEM_DEPTH * smoothstep(0.0, 1.0, 1.0 - phi / STEM_ANGLE)
	var from_bottom := PI - phi
	if from_bottom < NAVEL_ANGLE:
		y += NAVEL_DEPTH * smoothstep(0.0, 1.0, 1.0 - from_bottom / NAVEL_ANGLE)
	# Very gentle lumps: oranges are rounder than most fruit, but not perfect.
	radius *= 1.0 + 0.012 * sin(3.0 * theta + 2.0 * phi) + 0.008 * sin(5.0 * theta - 3.0 * phi)
	return Vector3(radius * cos(theta), y, radius * sin(theta))

func _body_color(phi: float, theta: float) -> Color:
	var blotch := 0.5 + 0.5 * sin(2.0 * theta + 3.0 * phi) * sin(3.0 * theta - phi + 1.0)
	var color := PEEL.lerp(PEEL_DEEP, 0.50 * blotch)
	var dir := Vector3(sin(phi) * cos(theta), cos(phi), sin(phi) * sin(theta))
	var patch := dir.dot(Vector3(-0.48, 0.32, -0.82).normalized()) + 0.18 * (blotch - 0.5)
	color = color.lerp(PEEL_LIGHT, 0.69 * smoothstep(0.51, 0.98, patch))
	var ends := maxf(1.0 - phi / 0.6, 1.0 - (PI - phi) / 0.5)
	color = color.lerp(PEEL_LIGHT, 0.45 * smoothstep(0.0, 1.0, ends))
	if PI - phi < NAVEL_ANGLE * 0.6:
		color = NAVEL_COLOR
	return color

## Godot's front faces are clockwise from outside.
func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, outward: Vector3):
	if (b - a).cross(c - a).dot(outward) > 0.0:
		var swap := b
		b = c
		c = swap
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)

func _add_button(mesh: ArrayMesh):
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top_y := _body_point(0.0, 0.0).y
	var points := 5
	var outer := 0.1
	var inner := 0.052
	var center := Vector3(0, top_y + 0.012, 0)
	st.set_color(BUTTON_COLOR)
	for k in points * 2:
		var a0 := TAU * k / (points * 2)
		var a1 := TAU * (k + 1) / (points * 2)
		var r0 := outer if k % 2 == 0 else inner
		var r1 := outer if (k + 1) % 2 == 0 else inner
		# Rim sits just above the peel's dip so it hugs the surface.
		var p0 := Vector3(r0 * cos(a0), 0, r0 * sin(a0))
		var p1 := Vector3(r1 * cos(a1), 0, r1 * sin(a1))
		p0.y = _surface_y(r0) + 0.004
		p1.y = _surface_y(r1) + 0.004
		_tri(st, center, p0, p1, Vector3.UP)
	st.set_color(STEM_COLOR)
	var segs := 8
	var radius := 0.022
	var height := 0.035
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p0 := Vector3(cos(a0), 0, sin(a0)) * radius
		var p1 := Vector3(cos(a1), 0, sin(a1)) * radius
		var lo := center - Vector3(0, 0.005, 0)
		var hi := center + Vector3(0.004, height, 0)
		var out := (p0 + p1).normalized()
		_tri(st, lo + p0, hi + p0 * 0.85, lo + p1, out)
		_tri(st, lo + p1, hi + p0 * 0.85, hi + p1 * 0.85, out)
		_tri(st, hi, hi + p0 * 0.85, hi + p1 * 0.85, Vector3.UP)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.75
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(mat)
	st.commit(mesh)

func _surface_y(r: float) -> float:
	# Search the profile for the angle at that radius (the top is monotonic).
	var lo := 0.0
	var hi := PI * 0.5
	for i in 24:
		var mid := (lo + hi) * 0.5
		if 0.5 * sin(mid) < r:
			lo = mid
		else:
			hi = mid
	return _body_point(lo, 0.0).y
